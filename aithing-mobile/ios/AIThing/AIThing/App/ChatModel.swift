import AIThingCore
import AIThingRuntime
import Foundation
import Observation

/// One open conversation. Conversations with models on this iPhone search the user's
/// sources. Those with a server start empty and hold only what the user sends.
@MainActor @Observable
final class ChatModel {
    enum Activity: Equatable {
        case thinking
        case running(String)
        case searching(Set<SourceKind>)
        case writing
    }

    private(set) var conversation: Conversation
    private(set) var activity: Activity?
    /// What the user thinks of answers. Not saved.
    private(set) var ratings: [ChatMessage.ID: Bool] = [:]
    /// How each answer went, in numbers, for a report about it. Not saved.
    private var facts: [ChatMessage.ID: String] = [:]
    /// Accounts that couldn't be read for an answer, if there are several. Not saved.
    private(set) var missingAccounts: [ChatMessage.ID: [String]] = [:]
    /// Items the user chose to include. They stay with the conversation until removed,
    /// so follow-up questions can use them.
    var attachments: [ContextItem] = []
    /// What the iPhone knows about attached photos. Never sent anywhere.
    private var photos: [ContextItem.ID: AttachedPhoto] = [:]
    /// Whether a photo is being read.
    private(set) var isAttaching = false
    /// What the user agreed to send, and to whom.
    private var consent: DisclosureConsent?
    var usesWebSearch = false
    /// What is being typed. It stays while the user looks at something else.
    var text = ""
    /// Set when a server needs the user's agreement to the attached items.
    var review: DisclosureRequest?
    /// Set when a Thing asked for by name uses a model elsewhere.
    var thingRun: Services.RemoteRun?
    private(set) var isPreparingThing = false

    private let services: Services
    private var task: Task<Void, Never>?

    init(_ conversation: Conversation, services: Services) {
        self.conversation = conversation
        self.services = services
    }

    var messages: [ChatMessage] { conversation.messages }
    var isEmpty: Bool { messages.isEmpty }

    func load() async {
        guard conversation.messages.isEmpty else { return }
        conversation.messages = (try? await services.library.messages(in: conversation.id)) ?? []
    }

    // MARK: Model

    var remote: Services.RemoteChoice? { conversation.model.flatMap(services.remote) }
    /// The conversation was with a server that has since been removed or turned off.
    var isModelMissing: Bool {
        guard let id = conversation.model else { return false }
        return remote == nil && services.models.language(id) == nil
    }

    var local: LocalLanguageModel? {
        conversation.model.flatMap { services.models.language($0) } ?? (remote == nil ? services.localModel(.chat) : nil)
    }

    var environment: ExecutionEnvironment { remote?.provider.environment ?? .onDevice }
    var modelName: String { remote?.model.name ?? local?.descriptor.name ?? "Search only" }

    /// Whether earlier messages may be seen by this model. If not, a new
    /// conversation is needed, so nothing carries over by accident (UX-10).
    func canSwitch(to id: ModelID?) -> Bool {
        isEmpty || id.flatMap(services.remote)?.provider.id == remote?.provider.id
    }

    func switchModel(to id: ModelID?) {
        conversation.model = id
        if id.flatMap(services.remote)?.model.capabilities.contains(.webSearch) != true { usesWebSearch = false }
        guard !isEmpty else { return }
        let conversation = conversation
        Task { try? await services.library.save(conversation) }
    }

    // MARK: Photos

    static let maximumPhotos = 4

    var hasPhotos: Bool { attachments.contains { $0.image != nil } }
    /// A server's model that takes only text can't be asked about a photo at all. On the
    /// iPhone, its text and similar photos still help.
    var cannotSendPhotos: Bool { hasPhotos && remote.map { !$0.model.capabilities.contains(.vision) } ?? false }

    func attach(photo data: Data, identifier: String? = nil) async {
        guard attachments.filter({ $0.image != nil }).count < Self.maximumPhotos else { return }
        isAttaching = true
        defer { isAttaching = false }
        do {
            let (item, photo) = try await PhotoAttachment.make(data, identifier: identifier)
            photos[item.id] = photo
            attachments.append(item)
        } catch { services.app.fail("That photo couldn’t be attached.", error) }
    }

    /// The model for this question. "Automatic" uses one that can look at a photo.
    private func localModel(for included: [ContextItem]) -> LocalLanguageModel? {
        guard conversation.model == nil, included.contains(where: { $0.image != nil }),
              local?.descriptor.capabilities.contains(.vision) != true else { return local }
        return services.localModel(.vision) ?? local
    }

    // MARK: Counting

    /// What answers here, without the name of a server or of a model the user brought.
    private var usageModel: UsageWord {
        if let remote { return remote.provider.kind == .chatGPT ? "chatgpt" : "server" }
        return UsageWord(local?.descriptor.id)
    }

    func rate(_ id: ChatMessage.ID, isGood: Bool, reason: UsageWord? = nil) {
        ratings[id] = isGood
        Usage.log(.answerRated(isGood: isGood, reason: reason, model: usageModel))
        if isGood { services.app.wentWell() }
    }

    /// What a report about an answer says. Never the question or the answer.
    func report(_ id: ChatMessage.ID) -> String { facts[id] ?? "An answer from an earlier chat." }

    private func count(_ reply: ChatMessage, _ start: Date, wasStopped: Bool) {
        let sources = reply.evidence.count == 1 ? "1 source" : "\(reply.evidence.count) sources"
        let model = local == nil && remote == nil ? "Answer without a model" : "Answer from \(usageModel.text)"
        facts[reply.id] = "\(model), \(Int(Date.now.timeIntervalSince(start))) seconds, \(sources)."
        let isEmpty = reply.evidence.isEmpty && remote == nil && (local == nil || reply.text.isEmpty)
        Usage.log(.answerFinished(
            wasStopped ? "stopped" : reply.failure != nil ? "failed" : isEmpty ? "nothing_found" : "answered", model: usageModel,
            seconds: Int(Date.now.timeIntervalSince(start)), sources: reply.evidence.count, changes: reply.changes?.count ?? 0))
    }

    // MARK: Sending

    func approve(_ items: [ContextItem], of review: DisclosureRequest) {
        attachments = items
        consent = DisclosureConsent(items: Set(items), destination: review.provider.destination)
        send(review.question)
        text = ""
    }

    /// Sends what was typed. It stays in the field while something waits for approval.
    func submit() {
        send(text)
        if review == nil, !isPreparingThing { text = "" }
    }

    func send(_ text: String, isExample: Bool = false) {
        let question = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !question.isEmpty, activity == nil, !cannotSendPhotos else { return }
        if let command = ThingCommand(question, things: services.customThings), run(command, question) { return }
        if let remote, case .needsConsent = DisclosurePolicy.evaluate(
            attachments, to: remote.provider.destination, consent: consent) {
            review = DisclosureRequest(
                question: question, items: attachments, provider: remote.provider, model: remote.model.name, usesWebSearch: usesWebSearch,
                earlier: messages.count)
            return
        }
        let history = messages.filter { $0.failure == nil && !$0.text.isEmpty }
        let included = attachments
        let consent = consent
        activity = .thinking
        let start = Date.now
        Usage.log(.questionAsked(
            model: usageModel, place: environment == .onDevice ? "iphone" : "elsewhere", attachments: included.count, isFollowUp: !history.isEmpty, isExample: isExample,
            usesWeb: usesWebSearch))
        task = Task {
            var wasStopped = false
            var reply = ChatMessage(role: .assistant, text: "")
            do {
                var message = ChatMessage(role: .user, text: question)
                let count = included.count { $0.image != nil }
                if count > 0 { message.photos = count }
                try await store(message)
                reply = ChatMessage(
                    role: .assistant, text: "", model: remote?.model.name ?? localModel(for: included)?.descriptor.name ?? modelName, environment: environment,
                    provider: remote?.provider.id,
                    missing: remote == nil ? services.app.unreadableSources : [])
                conversation.messages.append(reply)
                if let remote {
                    try await askRemote(question, history, included, consent, remote, &reply)
                } else {
                    try await askLocal(question, history, included, &reply)
                }
            } catch is CancellationError {
                wasStopped = true
                if reply.text.isEmpty { reply.failure = "Stopped." }
            } catch {
                reply.failure = error.localizedDescription
                Usage.log(.problem("answer", UsageWord(error)))
            }
            count(reply, start, wasStopped: wasStopped)
            finish(reply)
        }
    }

    func stop() { task?.cancel() }

    // MARK: Things by name

    /// Returns false if the message is better treated as a question.
    private func run(_ command: ThingCommand, _ question: String) -> Bool {
        switch command {
        case .unknown(let name):
            // A server may well know what is meant.
            guard remote == nil else { return false }
            let names = services.customThings.map(\.name)
            reply(to: question, ChatMessage(
                role: .assistant, text: "", failure: "You don’t have a Thing called “\(name)”."
                    + (names.isEmpty ? " You can make one from the menu." : " You have \(names.formatted(.list(type: .and))).")))
        case .run(let id):
            guard let thing = services.customThings.first(where: { $0.id == id }) else { return false }
            // Its results would end up in a conversation that a server continues.
            guard remote == nil else {
                reply(to: question, ChatMessage(
                    role: .assistant, text: "", failure: "Start a conversation with a model on this iPhone to run “\(thing.name)”, or run it on its own page."))
                return true
            }
            guard thing.isEnabled else {
                reply(to: question, ChatMessage(role: .assistant, text: "", failure: "“\(thing.name)” is turned off. You can turn it on on its page."))
                return true
            }
            activity = .running(thing.name)
            isPreparingThing = thing.environment != .onDevice
            task = Task {
                if thing.environment == .onDevice {
                    let run = await services.run(thing)
                    finish(thing, run, question, model: thing.model.flatMap { services.models.language($0) }?.descriptor.name ?? services.localModel(.workflow)?.descriptor.name)
                } else {
                    do { thingRun = try await services.prepare(thing) } catch is CancellationError {
                    } catch { reply(to: question, ChatMessage(role: .assistant, text: "", failure: error.localizedDescription)) }
                    activity = nil
                    isPreparingThing = false
                }
            }
        }
        return true
    }

    func approve(_ items: [ContextItem], of run: Services.RemoteRun) {
        guard activity == nil else { return }
        text = ""
        activity = .running(run.thing.name)
        task = Task {
            let result = await services.run(run, sending: items)
            finish(run.thing, result, "Run \(run.thing.name)", model: run.request.model, provider: run.request.provider)
        }
    }

    private func finish(_ thing: CustomThing, _ run: CustomThing.Run?, _ question: String, model: String?, provider: Provider? = nil) {
        activity = nil
        var message = ChatMessage(
            role: .assistant, text: run?.text ?? "", evidence: Array((run?.evidence ?? []).prefix(12)), model: model,
            environment: provider?.environment ?? .onDevice, provider: provider?.id,
            failure: run == nil ? "“\(thing.name)” is already running." : run?.failure)
        message.thing = thing.id
        reply(to: question, message)
    }

    private func reply(to question: String, _ message: ChatMessage) {
        Task {
            do {
                try await store(ChatMessage(role: .user, text: question))
                conversation.messages.append(message)
                try await services.library.save(message, in: conversation.id)
            } catch { services.app.fail("The conversation couldn’t be saved.", error) }
        }
    }

    private func finish(_ reply: ChatMessage) {
        show(reply)
        let id = conversation.id
        Task {
            try? await services.library.save(reply, in: id)
            activity = nil
            task = nil
        }
    }

    /// The change was made, so the chat doesn't offer it again.
    func settle(_ change: CustomThing.Change, in id: ChatMessage.ID) {
        guard var message = messages.first(where: { $0.id == id }) else { return }
        message.changes?.removeAll { $0.id == change.id }
        show(message)
        let conversation = conversation.id
        Task { try? await services.library.save(message, in: conversation) }
    }

    private func show(_ reply: ChatMessage) {
        if let index = conversation.messages.lastIndex(where: { $0.id == reply.id }) {
            conversation.messages[index] = reply
        } else {
            conversation.messages.append(reply)
        }
    }

    private func store(_ message: ChatMessage) async throws {
        if conversation.title.isEmpty { conversation.title = String(message.text.prefix(80)) }
        conversation.updated = .now
        conversation.messages.append(message)
        try await services.library.save(conversation)
        try await services.library.save(message, in: conversation.id)
    }

    private func askLocal(
        _ question: String, _ history: [ChatMessage], _ included: [ContextItem], _ reply: inout ChatMessage
    ) async throws {
        let model = localModel(for: included)
        let photos = included.compactMap { photos[$0.id] }
        let attached = included.filter { $0.image == nil }.map(\.text).joined(separator: "\n\n")
        let events = services.engine.ask(
            question, attachments: String(attached.prefix(6_000)), photos: photos, history: history, scope: services.app.scope, model: model, embedder: services.models.embedder(),
            usesMemory: services.app.settings.usesPersonalization, albums: services.albumContents())
        for try await event in events {
            switch event {
            case .searching(let sources):
                activity = .searching(sources)
                reply.searched = SourceKind.allCases.filter(sources.contains)
                for account in services.googleAccounts {
                    for source in sources { services.note(nil, for: .init(source, account.email)) }
                }
            case .evidence(let hits):
                services.remember(hits.map(\.resource))
                reply.evidence = hits.map(\.id)
                activity = .writing
            case .photo(let basis):
                reply.basis = basis
                activity = .writing
            case .unavailable(let failure):
                if !reply.missing.contains(failure.source) { reply.missing.append(failure.source) }
                if failure.isOneOfSeveral { missingAccounts[reply.id, default: []].append(failure.account) }
                services.note(failure.reason, for: .init(failure.source, failure.account))
            case .changes(let changes): reply.changes = changes
            case .text(let part):
                reply.text += part
                activity = .writing
            }
            show(reply)
        }
        try Task.checkCancellation()
        if model == nil {
            let written = photos.map(\.text).filter { !$0.isEmpty }.joined(separator: "\n\n")
            if !written.isEmpty {
                reply.text = "Text in the photo:\n\(written.prefix(2_000))"
                return
            }
            reply.text = reply.evidence.isEmpty
                ? "Nothing matched. Try other words." : "These items match. Install a language model to get written answers."
        }
    }

    private func askRemote(
        _ question: String, _ history: [ChatMessage], _ included: [ContextItem], _ consent: DisclosureConsent?,
        _ remote: Services.RemoteChoice, _ reply: inout ChatMessage
    ) async throws {
        let stream = try await services.engine.askRemote(
            question, history: history, context: included, consent: consent,
            model: services.languageModel(remote), destination: remote.provider.destination, usesWebSearch: usesWebSearch)
        activity = .writing
        for try await part in stream {
            reply.text += part
            show(reply)
        }
        try Task.checkCancellation()
    }
}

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
        case searching(Set<SourceKind>)
        case writing
    }

    private(set) var conversation: Conversation
    private(set) var activity: Activity?
    /// Items the user chose to include. They stay with the conversation until removed,
    /// so follow-up questions can use them.
    var attachments: [ContextItem] = []
    /// What the user agreed to send, and to whom.
    private var consent: DisclosureConsent?
    var usesWebSearch = false
    /// Set when a server needs the user's agreement to the attached items.
    var review: Review?

    struct Review: Identifiable {
        let id = UUID()
        let question: String
        let items: [ContextItem]
        let provider: Provider
        let model: String
    }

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
        conversation.model.flatMap(services.models.language) ?? (remote == nil ? services.localModel(.chat) : nil)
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

    // MARK: Sending

    func approve(_ items: [ContextItem], of review: Review) {
        attachments = items
        consent = DisclosureConsent(items: Set(items), destination: review.provider.destination)
        send(review.question)
    }

    func send(_ text: String) {
        let question = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !question.isEmpty, activity == nil else { return }
        if let remote, case .needsConsent = DisclosurePolicy.evaluate(
            attachments, to: remote.provider.destination, consent: consent) {
            review = Review(question: question, items: attachments, provider: remote.provider, model: remote.model.name)
            return
        }
        let history = messages.filter { $0.failure == nil && !$0.text.isEmpty }
        let included = attachments
        let consent = consent
        activity = .thinking
        task = Task {
            var reply = ChatMessage(role: .assistant, text: "")
            do {
                try await store(ChatMessage(role: .user, text: question))
                reply = ChatMessage(
                    role: .assistant, text: "", model: modelName, environment: environment,
                    provider: remote?.provider.id,
                    missing: remote == nil ? services.app.unreadableSources : [])
                conversation.messages.append(reply)
                if let remote {
                    try await askRemote(question, history, included, consent, remote, &reply)
                } else {
                    try await askLocal(question, history, included, &reply)
                }
            } catch is CancellationError {
                if reply.text.isEmpty { reply.failure = "Stopped." }
            } catch {
                reply.failure = error.localizedDescription
            }
            finish(reply)
        }
    }

    func stop() { task?.cancel() }

    private func finish(_ reply: ChatMessage) {
        show(reply)
        let id = conversation.id
        Task {
            try? await services.library.save(reply, in: id)
            activity = nil
            task = nil
        }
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
        let model = local
        let attached = included.map(\.text).joined(separator: "\n\n")
        let events = services.engine.ask(
            question, attachments: String(attached.prefix(6_000)), history: history, scope: services.app.scope, model: model, embedder: services.models.embedder(),
            usesMemory: services.app.settings.usesPersonalization)
        for try await event in events {
            switch event {
            case .searching(let sources):
                activity = .searching(sources)
                for source in sources { services.note(nil, for: source) }
            case .evidence(let hits):
                services.remember(hits.map(\.resource))
                reply.evidence = hits.map(\.id)
                activity = .writing
            case .unavailable(let source, let reason):
                if !reply.missing.contains(source) { reply.missing.append(source) }
                services.note(reason, for: source)
            case .text(let part):
                reply.text += part
                activity = .writing
            }
            show(reply)
        }
        try Task.checkCancellation()
        if model == nil {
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

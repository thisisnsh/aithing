import AIThingCore
import AIThingRuntime
import Foundation
import Observation

/// Everything that needs the library to be open.
@MainActor @Observable
final class Services {
    let library: Library
    let engine: Engine
    let models: ModelStore
    let indexer: Indexer
    let actions: ActionRunner
    let chatGPT: ChatGPTSession
    private let signIn = ChatGPTSignIn()
    private(set) var chatGPTAccount: ChatGPT.Credentials?
    private let google: GoogleAccounts
    private let googleSignIn = GoogleSignIn()
    /// Connected Google accounts, in the order they were added.
    private(set) var googleAccounts: [Google.Account] = []
    /// Why a service of an account last failed. Cleared when it works again.
    private(set) var googleProblems: [Google.Service: String] = [:]

    private(set) var suggestions: [Suggestion] = []
    /// The lines on Home, best first. Several suggestions can be one line.
    private(set) var offers: [Offer] = []
    /// Groups waiting in the review of recent photos.
    private(set) var recentPhotoGroups = 0
    /// Shown for a moment with a way to undo it.
    private(set) var lastDismissed: Suggestion?
    /// What the last look through the mail found. In memory only.
    private(set) var mailFindings: [MailFinding]?
    private(set) var mailProgress: (done: Int, total: Int)?
    private(set) var briefing: Briefing?
    private(set) var customThings: [CustomThing] = []
    private(set) var runningThings: Set<CustomThing.ID> = []

    @ObservationIgnored unowned let app: AppModel
    /// Items from live sources seen since launch. In memory only.
    @ObservationIgnored private var liveItems: [ResourceReference: Resource] = [:]
    @ObservationIgnored private var liveToday: (events: [Resource], read: Date)?
    /// Suggestions are looked for once per launch and after something changed.
    @ObservationIgnored private var needsInsights = true
    @ObservationIgnored private var mailTask: Task<Void, any Error>?
    @ObservationIgnored private var phraseVectors: (space: EmbeddingSpace, phrases: [String: String], vectors: [String: [Float]])?

    init(app: AppModel, directory: URL) throws {
        self.app = app
        library = try Library(url: directory.appending(path: "library.sqlite"))
        models = ModelStore(directory: directory.appending(path: "Models"), runtime: ModelRuntime())
        indexer = Indexer(library: library, models: models, connectors: app.connectors)
        actions = ActionRunner(library: library, connectors: app.connectors, tools: Things.registry.tools)
        let saved = Keychain.read(ChatGPT.providerID).flatMap {
            try? JSONDecoder().decode(ChatGPT.Credentials.self, from: $0)
        }
        chatGPTAccount = saved
        chatGPT = ChatGPTSession(credentials: saved) {
            try Keychain.write(try $0.map { try JSONEncoder().encode($0) }, ChatGPT.providerID)
        }
        let changed = GoogleChange()
        google = GoogleAccounts(saved: Keychain.read("google"), save: { try Keychain.write($0, "google") }) {
            Task { @MainActor in await changed.action?() }
        }
        engine = Engine(library: library, things: Things.registry, live: google)
        googleAccounts = google.accounts
        changed.action = { [weak self] in await self?.googleChanged() }
        indexer.onFinished = { [weak self] didChange, reason in await self?.finishedAnalysis(didChange, reason) }
        models.onInstalled = { [weak self] in self?.analyze(.automatic) }
        Task {
            try? await library.pruneHistory(olderThan: app.settings.historyDays)
            try? await library.forgetAnswers(
                from: Set(SourceKind.google), before: .now.addingTimeInterval(-Google.longestRetention))
            customThings = (try? await library.customThings()) ?? []
            await refreshHome()
        }
    }

    // MARK: Analysis

    /// `startedByUser` for something the user just did, such as turning on a Thing.
    func analyze(_ reason: Indexer.Reason, startedByUser: Bool = false) {
        guard !app.scope.readableSources.isEmpty else { return }
        indexer.start(reason, startedByUser: startedByUser || reason == .requested) { [unowned app] in app.scope.readableSources }
    }

    /// What may be read or suggested has changed.
    func scopeChanged() { needsInsights = true }

    private func finishedAnalysis(_ didChange: Bool, _ reason: Indexer.Reason) async {
        needsInsights = needsInsights || didChange
        if reason == .brief, !Task.isCancelled {
            // Working out everything takes longer than iOS gives here, so the rest waits.
            if didChange { await refreshSuggestions(isBrief: true) }
            return await refreshHome()
        }
        // A stopped pass is picked up again later, and suggestions wait until then.
        guard !Task.isCancelled else { return await refreshHome() }
        if needsInsights {
            needsInsights = false
            await refreshSuggestions()
        }
        await runDueThings(didChange: didChange)
        await refreshHome()
    }

    /// Asks every Thing that is on. One that fails doesn't take the others with it.
    private func refreshSuggestions(isBrief: Bool = false) async {
        let context = SuggestionContext(
            library: library, scope: app.scope, space: models.embedder()?.space,
            albums: { await Task.detached { PhotoSource.contentsOfAlbums() }.value },
            embed: { [weak self] in await self?.vectors(for: $0) ?? [:] })
        for thing in app.scope.activeThings {
            guard let module = Things.registry.module(thing.id) else { continue }
            do {
                if isBrief {
                    guard !module.urgentKinds.isEmpty else { continue }
                    try await library.replacePending(try await module.urgentSuggestions(from: context), of: module.urgentKinds)
                } else {
                    try await library.replacePending(try await module.suggestions(from: context), of: module.kinds)
                }
            } catch is CancellationError { return } catch {
                app.alert = "Suggestions for \(thing.name) couldn’t be updated. \(error.localizedDescription)"
            }
        }
        guard !isBrief, app.settings.usesPersonalization else { return }
        try? await library.inferPreferences(things: Things.registry)
        try? await library.inferPeople(scope: app.scope)
    }

    /// Made once per launch, and only while the app is open, because it needs the GPU.
    private func vectors(for phrases: [String: String]) async -> [String: [Float]] {
        guard app.isActive, let embedder = models.embedder(.background) else { return [:] }
        if let phraseVectors, phraseVectors.space == embedder.space, phraseVectors.phrases == phrases { return phraseVectors.vectors }
        var vectors: [String: [Float]] = [:]
        for (name, query) in phrases {
            guard let vector = try? await embedder.embed(query: query) else { return [:] }
            vectors[name] = vector
        }
        phraseVectors = (embedder.space, phrases, vectors)
        return vectors
    }

    func refreshHome() async {
        let scope = app.scope
        suggestions = (try? await library.pendingSuggestions(scope: scope, usesFeedback: app.settings.usesPersonalization)) ?? []
        let items = (try? await library.resources(Array(Set(suggestions.flatMap(\.evidence))))) ?? []
        offers = Things.registry.offers(
            from: suggestions, in: OfferContext(items: Dictionary(items.map { ($0.reference, $0) }, uniquingKeysWith: { $1 })))
        recentPhotoGroups = (try? await photoReview(.recent).groups.count) ?? 0
        // Today's events show at once. Google's follow when it replies, and related items
        // when the model has loaded.
        briefing = try? await engine.briefing(scope: scope, embedder: nil, liveEvents: liveToday?.events ?? [])
        guard app.isActive else { return }
        let today = await googleEventsToday()
        briefing = (try? await engine.briefing(scope: app.scope, embedder: models.embedder(), liveEvents: today)) ?? briefing
    }

    /// A change to start from for an event that the user wants to move. Nil if it's gone.
    func moveDraft(for reference: ResourceReference) -> ActionDraft? {
        guard reference.source == .nativeCalendar, let event = app.calendar.event(reference.identifier), event.calendar.allowsContentModifications,
              !event.isAllDay else { return nil }
        return .moveEvent(reference, start: event.startDate, end: event.endDate, span: event.hasRecurrenceRules ? .this : nil)
    }

    func dismiss(_ suggestion: Suggestion) async {
        try? await library.decide(suggestion.id, .dismissed)
        lastDismissed = suggestion
        Task {
            try? await Task.sleep(for: .seconds(6))
            if lastDismissed?.id == suggestion.id { lastDismissed = nil }
        }
        await refreshHome()
    }

    /// Brings back a suggestion the user turned down.
    func restore(_ suggestion: Suggestion) async {
        try? await library.decide(suggestion.id, .pending)
        if lastDismissed?.id == suggestion.id { lastDismissed = nil }
        await refreshHome()
    }

    func dismissedSuggestions() async -> [Suggestion] {
        (try? await library.dismissedSuggestions(scope: app.scope)) ?? []
    }

    // MARK: Photo reviews

    /// Built from all open groups, including kinds that Home has stopped offering.
    func photoReview(_ scope: PhotoReview.Scope) async throws -> PhotoReview {
        let open = try await library.pendingSuggestions(scope: app.scope, usesFeedback: false)
        let hasGroups = open.contains { $0.kind == .duplicatePhotos || $0.kind == .similarPhotos }
        let photos = Dictionary(
            (hasGroups ? try await library.resources(SearchFilter(sources: [.photos])) : []).map { ($0.reference, $0) }, uniquingKeysWith: { $1 })
        return .make(scope, from: open, photos: photos, lastReview: try await library.state(Date.self, for: "photos.reviewed"))
    }

    /// Photos that were added but not read yet still count as new next time.
    func finishRecentPhotoReview(startedAt start: Date) async {
        try? await library.setState(min(start, indexer.lastFinished ?? start), for: "photos.reviewed")
        await refreshHome()
    }

    func settle(_ groups: [Suggestion.ID], as status: Suggestion.Status) async {
        for id in groups { try? await library.decide(id, status) }
        await refreshHome()
    }

    // MARK: Mail

    /// Runs only from the button, while the app is open.
    func checkMail() async throws {
        guard mailTask == nil else { return }
        mailProgress = (0, 0)
        let task = Task {
            let found = try await engine.checkMail(scope: app.scope, model: localModel(.chat)) { done, total in
                await MainActor.run { self.mailProgress = (done, total) }
            }
            for account in googleAccounts where account.sources.contains(.gmail) {
                note(found.failures.first { $0.account == account.email }?.reason, for: .init(.gmail, account.email))
            }
            let findings = found.findings.filter { isConnected($0.resource.reference) }
            remember(findings.map(\.resource))
            mailFindings = findings
        }
        mailTask = task
        defer {
            mailTask = nil
            mailProgress = nil
        }
        do {
            try await task.value
        } catch is CancellationError {}
    }

    func stopCheckingMail() { mailTask?.cancel() }

    /// Added to the calendar, so it isn't offered again.
    func settle(_ finding: MailFinding) { mailFindings?.removeAll { $0.id == finding.id } }

    // MARK: Preparing

    func prepare(_ preparation: Briefing.Preparation) async throws -> AsyncThrowingStream<String, any Error>? {
        guard let model = localModel(.chat) else { return nil }
        return try await engine.prepare(preparation.event, related: preparation.related, model: model)
    }

    func accept(_ suggestion: Suggestion) async {
        try? await library.decide(suggestion.id, .accepted)
        await refreshHome()
    }

    /// Photos that look like this one, best first. Needs the search model.
    func photos(similarTo photo: ResourceReference) async -> [Resource] {
        guard let embedder = models.embedder(),
              let vector = try? await library.vectors(source: .photos, space: embedder.space)[photo] else { return [] }
        let hits = try? await library.search(
            text: "", vector: vector, space: embedder.space, filter: SearchFilter(sources: [.photos]),
            scope: app.scope, limit: 13, minimumSimilarity: [.photos: 0.8])
        return (hits ?? []).map(\.resource).filter { $0.reference != photo }
    }

    // MARK: Models

    /// The model for work with personal data. Always on this iPhone.
    func localModel(_ role: ModelRole) -> LocalLanguageModel? {
        let descriptors = models.languages.map(\.descriptor)
        let assigned = app.settings.assignments[role].flatMap { id in descriptors.contains { $0.id == id } ? id : nil }
        let policy = RoutingPolicy(assignments: assigned.map { [role: $0] } ?? [:])
        // The biggest installed model is the best default.
        let router = ModelRouter(models: models.languages.sorted { $0.size > $1.size }.map(\.descriptor))
        guard ModelRuntime.isSupported, let route = try? router.route(
            ModelRequest(role: role, capabilities: role == .vision ? [.textGeneration, .vision] : [.textGeneration], usesPersonalData: true), policy: policy) else { return nil }
        return models.language(route.model.id)
    }

    struct RemoteChoice {
        let provider: Provider
        let model: Provider.RemoteModel
    }

    func remote(_ id: ModelID) -> RemoteChoice? {
        for provider in app.settings.providers where provider.isEnabled {
            if let model = provider.models.first(where: { provider.modelID($0) == id }) {
                return RemoteChoice(provider: provider, model: model)
            }
        }
        return nil
    }

    func languageModel(_ choice: RemoteChoice) -> any LanguageModel {
        if choice.provider.kind == .chatGPT {
            return ChatGPTModel(session: chatGPT, provider: choice.provider, model: choice.model)
        }
        return CompatibleModel(client: client(choice.provider), model: choice.model)
    }

    func client(_ provider: Provider, key: String? = nil) -> CompatibleClient {
        let saved = Keychain.read("key.\(provider.id)").map { String(decoding: $0, as: UTF8.self) }
        return CompatibleClient(provider: provider, key: key ?? saved)
    }

    // MARK: ChatGPT

    func connectChatGPT() async throws {
        try await signIn.run(session: chatGPT, hostID: app.settings.installationID)
        chatGPTAccount = await chatGPT.credentials
        let models = try await chatGPT.models()
        app.saveProvider(Provider(
            id: ChatGPT.providerID, kind: .chatGPT, name: "ChatGPT", baseURL: URL(string: "https://api.openai.com/v1")!,
            environment: .cloud, isEnabled: true, models: models))
    }

    /// Returns false if OpenAI couldn't confirm that the session ended.
    func disconnectChatGPT() async throws -> Bool {
        let isConfirmed = try await chatGPT.disconnect()
        chatGPTAccount = nil
        app.removeProvider(ChatGPT.providerID)
        return isConfirmed
    }

    func refreshChatGPTAccount() async { chatGPTAccount = await chatGPT.credentials }

    // MARK: Google

    /// Connects these services of an account, next to the ones that already are, or of a new
    /// account if there's none given. Returns those that Google didn't allow or that didn't
    /// answer, and why.
    func connectGoogle(_ sources: Set<SourceKind>, account: String?, client: Google.ClientID) async throws -> [SourceKind: String] {
        let connected = try await googleSignIn.run(accounts: google, client: client, sources: sources, account: account)
        var problems: [SourceKind: String] = [:]
        for source in sources.subtracting(connected.sources) { problems[source] = "It wasn’t allowed on Google’s page." }
        // Finds out now, not at the first question, if Google won't accept this client.
        let checks = connected.sources.compactMap { source in
            google.accounts(for: source).first { $0.account == connected.email }.map { found in
                (source, Task { try await found.source.check() })
            }
        }
        var failures: [(SourceKind, any Error)] = []
        for (source, check) in checks {
            do { try await check.value } catch { failures.append((source, error)) }
        }
        for (source, error) in failures {
            _ = try? await google.disconnect(.init(source, connected.email))
            problems[source] = error.localizedDescription
        }
        await googleChanged()
        guard let now = googleAccounts.first(where: { $0.email == connected.email }) else {
            throw failures.contains { $0.1 as? ProviderError == .unauthorized }
                ? Google.SignInError.clientNotAccepted : failures.first?.1 ?? Google.SignInError.accessNotGranted
        }
        for source in now.sources { googleProblems[.init(source, now.email)] = nil }
        app.update { $0.enableThings(for: now.sources, things: Things.registry) }
        app.googleChanged()
        return problems
    }

    /// Returns false if Google couldn't confirm that access ended.
    func disconnectGoogle(_ service: Google.Service) async throws -> Bool { try await google.disconnect(service) }

    func disconnectGoogle(_ account: String) async throws -> Bool { try await google.disconnect(account) }

    /// Whether the account that an item came from still allows reading it.
    private func isConnected(_ item: ResourceReference) -> Bool {
        googleAccounts.contains { $0.email == item.account && $0.sources.contains(item.source) }
    }

    /// Google's terms allow nothing to be kept once access ends, whoever ended it. What came
    /// from another account stays.
    private func googleChanged() async {
        let before = googleAccounts, now = google.accounts
        guard now != before else { return }
        googleAccounts = now
        var hasEnded = false
        for account in before {
            let ended = account.sources.subtracting(now.first { $0.email == account.email }?.sources ?? [])
            guard !ended.isEmpty else { continue }
            hasEnded = true
            liveItems = liveItems.filter { $0.key.account != account.email || !ended.contains($0.key.source) }
            liveToday = nil
            if ended.contains(.gmail) {
                stopCheckingMail()
                mailFindings?.removeAll { $0.id.account == account.email }
                if !now.contains(where: { $0.sources.contains(.gmail) }) { mailFindings = nil }
            }
            for source in ended { googleProblems[.init(source, account.email)] = nil }
            do { try await library.forgetAnswers(from: ended, account: account.email) } catch {
                app.alert = "Some answers based on Google couldn’t be deleted. \(error.localizedDescription)"
            }
        }
        if hasEnded { customThings = (try? await library.customThings()) ?? customThings }
        app.googleChanged()
    }

    func note(_ problem: String?, for service: Google.Service) {
        if googleAccounts.contains(where: { $0.email == service.account && $0.sources.contains(service.source) }) {
            googleProblems[service] = problem
        }
    }

    /// An account to name next to an item. Nil if there's only one, or the item isn't from Google.
    func accountName(of item: ResourceReference) -> String? {
        item.source.isLive && googleAccounts.count > 1 ? item.account : nil
    }

    /// Today's events for Home. Read only while the app is open, at most every five minutes.
    private func googleEventsToday() async -> [Resource] {
        guard app.isActive, app.scope.readableSources.contains(.googleCalendar) else { return [] }
        let start = Calendar.current.startOfDay(for: .now)
        if let liveToday, liveToday.read > max(start, .now.addingTimeInterval(-300)) { return liveToday.events }
        let end = Calendar.current.date(byAdding: .day, value: 1, to: start)!
        let reads = google.accounts(for: .googleCalendar).compactMap { account in
            (account.source as? GoogleCalendarSource).map { source in
                (Google.Service(.googleCalendar, account.account), Task { try await source.events(from: start, to: end) })
            }
        }
        var events: [Resource] = []
        for (service, read) in reads {
            do {
                events += try await read.value.filter { isConnected($0.reference) }
                note(nil, for: service)
            } catch {
                note(error.localizedDescription, for: service)
                events += liveToday?.events.filter { $0.reference.account == service.account } ?? []
            }
        }
        remember(events)
        liveToday = (events, .now)
        return events
    }

    func remember(_ items: [Resource]) {
        for item in items where item.reference.source.isLive && isConnected(item.reference) {
            liveItems[item.reference] = item
        }
    }

    /// Items an answer cites, in the same order. Ones that are gone are left out.
    func resources(_ references: [ResourceReference]) async -> [Resource] {
        var found = liveItems
        for resource in (try? await library.resources(references)) ?? [] { found[resource.reference] = resource }
        let readable = app.scope.readableSources
        // Asked for again after a relaunch, because nothing from Google is stored.
        for reference in references where found[reference] == nil && reference.source.isLive && readable.contains(reference.source) {
            guard !Task.isCancelled else { break }
            guard let account = google.accounts(for: reference.source).first(where: { $0.account == reference.account }),
                  let item = try? await account.source.resource(reference) else { continue }
            remember([item])
            found[reference] = item
        }
        return references.compactMap { found[$0] }
    }

    // MARK: Custom Things

    func save(_ thing: CustomThing) async throws {
        try thing.validate(things: Things.registry)
        try await library.save(thing)
        customThings = try await library.customThings()
    }

    func delete(_ thing: CustomThing) async throws {
        try await library.deleteCustomThing(thing.id)
        customThings = try await library.customThings()
    }

    enum ThingProblem: Error, LocalizedError {
        case modelMissing

        var errorDescription: String? {
            "The model this Thing uses isn’t available. Install or connect it again, or edit the Thing to use another."
        }
    }

    /// Runs with a model on this iPhone. Returns nil if it is running already.
    @discardableResult
    func run(_ thing: CustomThing) async -> CustomThing.Run? {
        guard runningThings.insert(thing.id).inserted else { return nil }
        defer { runningThings.remove(thing.id) }
        var updated = thing
        do {
            var model: LocalLanguageModel?
            if app.isActive {
                // Another model never takes over from one the user picked.
                if let picked = thing.model {
                    model = models.language(picked)
                    if model == nil, thing.environment == .onDevice { throw ThingProblem.modelMissing }
                } else { model = localModel(.workflow) }
            }
            updated.lastRun = try await engine.run(
                thing, scope: app.scope, model: model, embedder: app.isActive ? models.embedder() : nil, albums: await albums(for: thing))
            if thing.notifies, updated.lastRun?.evidence.isEmpty == false, updated.lastRun?.evidence != thing.lastRun?.evidence {
                if app.settings.notifies { await Notifications.add(Notice(title: thing.name, body: "There’s something new to look at.", target: .thing(thing.id))) }
            }
        } catch {
            updated.lastRun = CustomThing.Run(text: "", evidence: [], failure: error.localizedDescription)
        }
        // Without a model, as in the background, unchanged results keep their written answer.
        let latest = customThings.first { $0.id == thing.id }?.lastRun
        if !app.isActive, updated.lastRun?.failure == nil, updated.lastRun?.evidence == latest?.evidence { return latest }
        await keep(updated.lastRun, of: thing.id)
        return updated.lastRun
    }

    /// The user may have edited or deleted the Thing while it ran.
    private func keep(_ run: CustomThing.Run?, of id: CustomThing.ID) async {
        guard var latest = customThings.first(where: { $0.id == id }) else { return }
        latest.lastRun = run
        try? await library.save(latest)
        customThings = (try? await library.customThings()) ?? customThings
    }

    private func albums(for thing: CustomThing) async -> [PhotoAlbum] {
        guard thing.proposals.contains(.addToAlbum), app.scope.readableSources.contains(.photos) else { return [] }
        return await Task.detached { PhotoSource.contentsOfAlbums() }.value
    }

    /// A run that waits for the user to look at what it sends.
    struct RemoteRun: Identifiable {
        let thing: CustomThing
        let prepared: RemoteThingRun
        let request: DisclosureRequest
        var id: UUID { request.id }
    }

    /// Searches here and collects what would be sent. Sends nothing.
    func prepare(_ thing: CustomThing) async throws -> RemoteRun {
        guard let choice = thing.model.flatMap(remote), choice.provider.environment == thing.environment else { throw ThingProblem.modelMissing }
        let prepared = try await engine.prepareRemote(thing, scope: app.scope, embedder: models.embedder())
        return RemoteRun(thing: thing, prepared: prepared, request: DisclosureRequest(
            question: prepared.question, items: prepared.context, provider: choice.provider, model: choice.model.name,
            usesWebSearch: thing.usesWebSearch && choice.model.capabilities.contains(.webSearch)))
    }

    /// Call only after the user pressed Send on the review of this run.
    @discardableResult
    func run(_ run: RemoteRun, sending items: [ContextItem]) async -> CustomThing.Run? {
        guard runningThings.insert(run.thing.id).inserted else { return nil }
        defer { runningThings.remove(run.thing.id) }
        let result: CustomThing.Run
        do {
            guard let choice = run.thing.model.flatMap(remote), choice.provider.destination == run.request.provider.destination else {
                throw ThingProblem.modelMissing
            }
            result = try await engine.runRemote(
                run.thing, run.prepared, sending: items,
                consent: DisclosureConsent(items: Set(items), destination: run.request.provider.destination),
                model: languageModel(choice), destination: choice.provider.destination, localModel: localModel(.workflow),
                albums: await albums(for: run.thing))
        } catch {
            result = CustomThing.Run(text: "", evidence: [], failure: "\(run.request.provider.name): \(error.localizedDescription)")
        }
        await keep(result, of: run.thing.id)
        return result
    }

    /// Approved or turned down, a proposed change leaves the list.
    func settle(_ change: CustomThing.Change, of id: CustomThing.ID) async {
        guard var run = customThings.first(where: { $0.id == id })?.lastRun else { return }
        run.changes?.removeAll { $0.id == change.id }
        await keep(run, of: id)
    }

    func draftThing(from description: String) async throws -> CustomThing? {
        guard let model = localModel(.chat) else { return nil }
        return try await engine.draftThing(from: description, scope: app.scope, model: model)
    }

    private func runDueThings(didChange: Bool) async {
        for thing in customThings where thing.isEnabled {
            let isDue = switch thing.trigger {
            case .manual: false
            case .sourceChange: didChange
            case .daily: (thing.lastRun?.date ?? .distantPast) < .now.addingTimeInterval(-20 * 3_600)
            }
            if isDue { await run(thing) }
        }
    }

    // MARK: Notifications

    /// Call when the user has just looked at the app, so what is on Home isn't news.
    func userLeft() async {
        guard app.settings.notifies else { return }
        var history = await noticeHistory()
        history.sawAll(suggestions)
        try? await library.setState(history, for: "notices")
        await planNotifications()
    }

    /// Plans again from scratch, because what was planned may no longer be true.
    func planNotifications() async {
        await Notifications.removePlanned()
        guard app.settings.notifies else { return }
        for reminder in Notices.reminders(briefing?.preparations ?? []) { await Notifications.add(reminder, isPlanned: true) }
        var history = await noticeHistory()
        let new = history.new(suggestions)
        guard let notice = Notices.digest(new, things: Things.registry, last: history.lastSent()) else { return }
        await Notifications.add(notice, isPlanned: notice.date != nil)
        history.planned(new, at: notice.date ?? .now)
        try? await library.setState(history, for: "notices")
    }

    private func noticeHistory() async -> NoticeHistory {
        (try? await library.state(NoticeHistory.self, for: "notices")) ?? NoticeHistory()
    }

    // MARK: Erasing

    func eraseAll() async throws {
        indexer.stop()
        stopCheckingMail()
        await indexer.waitUntilStopped()
        actions.revokeAll()
        try await library.eraseAll()
        await models.removeAll()
        _ = try? await chatGPT.disconnect()
        googleAccounts = []
        googleProblems = [:]
        liveItems = [:]
        liveToday = nil
        _ = try? await google.disconnectAll()
        Keychain.eraseAll()
        chatGPTAccount = nil
        customThings = []
        suggestions = []
        lastDismissed = nil
        mailFindings = nil
        briefing = nil
        await indexer.refreshCounts()
    }
}

/// Lets the session report a change before `Services` exists to hear it.
@MainActor
private final class GoogleChange {
    var action: (() async -> Void)?
}

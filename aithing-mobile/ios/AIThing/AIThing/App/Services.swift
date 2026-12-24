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
    let calendar = CalendarSource()
    let chatGPT: ChatGPTSession
    private let signIn = ChatGPTSignIn()
    private(set) var chatGPTAccount: ChatGPT.Credentials?
    private let google: GoogleSession
    private let live: [SourceKind: any LiveSource]
    private let googleSignIn = GoogleSignIn()
    /// The account behind each connected Google source.
    private(set) var googleAccounts: [SourceKind: String] = [:]
    /// Why a Google source last failed. Cleared when it works again.
    private(set) var googleProblems: [SourceKind: String] = [:]

    private(set) var suggestions: [Suggestion] = []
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
    @ObservationIgnored private var albumLabels: (space: EmbeddingSpace, vectors: [String: [Float]])?

    init(app: AppModel, directory: URL) throws {
        self.app = app
        library = try Library(url: directory.appending(path: "library.sqlite"))
        models = ModelStore(directory: directory.appending(path: "Models"), runtime: ModelRuntime())
        indexer = Indexer(library: library, models: models, calendar: calendar)
        actions = ActionRunner(library: library, calendar: calendar) { [unowned app] in app.folders.map(\.folder) }
        let saved = Keychain.read(ChatGPT.providerID).flatMap {
            try? JSONDecoder().decode(ChatGPT.Credentials.self, from: $0)
        }
        chatGPTAccount = saved
        chatGPT = ChatGPTSession(credentials: saved) {
            try Keychain.write(try $0.map { try JSONEncoder().encode($0) }, ChatGPT.providerID)
        }
        let changed = GoogleChange()
        let account = Keychain.read("google").flatMap { try? JSONDecoder().decode(Google.Credentials.self, from: $0) }
        google = GoogleSession(credentials: account) { credentials in
            try Keychain.write(try credentials.map { try JSONEncoder().encode($0) }, "google")
            Task { @MainActor in await changed.action?() }
        }
        live = [
            .gmail: GmailSource(session: google), .googleCalendar: GoogleCalendarSource(session: google),
            .googleDrive: GoogleDriveSource(session: google), .googleTasks: GoogleTasksSource(session: google),
            .googleContacts: GoogleContactsSource(session: google),
        ]
        engine = Engine(library: library, live: live)
        googleAccounts = Self.accounts(account)
        changed.action = { [weak self] in await self?.googleSessionChanged() }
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
        indexer.start(reason, startedByUser: startedByUser || reason == .requested) { [unowned app] in
            Indexer.Input(
                sources: app.scope.readableSources, folders: app.folders.filter(\.isReachable).map(\.folder),
                hiddenCalendars: app.settings.hiddenCalendars, scope: app.scope)
        }
    }

    private func finishedAnalysis(_ didChange: Bool, _ reason: Indexer.Reason) async {
        needsInsights = needsInsights || didChange
        if reason == .brief, !Task.isCancelled {
            // Working out everything takes longer than iOS gives here, so the rest waits.
            if didChange { await refreshConflicts() }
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

    private func refreshConflicts() async {
        guard app.scope.readableSources.contains(.nativeCalendar),
              let events = try? await library.resources(SearchFilter(sources: [.nativeCalendar], after: .now)) else { return }
        try? await library.replacePending(Schedule.conflictSuggestions(events), of: [.conflict])
    }

    private func refreshSuggestions() async {
        do {
            let sources = app.scope.readableSources
            let photos = sources.contains(.photos) ? try await library.resources(SearchFilter(sources: [.photos])) : []
            let files = sources.contains(.files) ? try await library.resources(SearchFilter(sources: [.files])) : []
            let events = sources.contains(.nativeCalendar) ? try await library.resources(SearchFilter(sources: [.nativeCalendar])) : []
            let vectors = if let space = models.embedder()?.space, !photos.isEmpty {
                try await library.vectors(source: .photos, space: space)
            } else { [ResourceReference: [Float]]() }

            // Dates in old items are mostly in the past, so only recent ones are read.
            let recent = Date.now.addingTimeInterval(-120 * 86_400)
            let readable = (files + photos.filter { $0.kind == .screenshot }).filter { ($0.modified ?? $0.created ?? .distantPast) > recent }
            var texts: [(Resource, String)] = []
            for resource in readable.prefix(400) {
                texts.append((resource, try await library.text(of: resource.reference, limit: 8_000)))
            }
            for file in files where Organizer.fileName(for: file, text: "Example text") != nil && !texts.contains(where: { $0.0.id == file.id }) {
                texts.append((file, try await library.text(of: file.reference, limit: 1_000)))
            }
            let canAddEvents = sources.contains(.nativeCalendar)
            let shots = photos.isEmpty ? [] : try await library.texts(of: .screenshot)
            let labels = vectors.isEmpty ? [:] : await albumLabelVectors()
            let fileVectors = if let space = models.embedder()?.space, !files.isEmpty {
                try await library.vectors(source: .files, space: space)
            } else { [ResourceReference: [Float]]() }
            let found = await Task.detached { [texts] in
                let albums = photos.isEmpty ? [] : PhotoSource.contentsOfAlbums()
                let trips = Organizer.trips(photos, events: events, albums: albums)
                // A photo from a trip isn't offered for a second album as well.
                let onTrips = Set(trips.flatMap(\.evidence))
                let atHome = photos.filter { !onTrips.contains($0.reference) }
                return Organizer.duplicatePhotos(photos) + Organizer.similarPhotos(photos, vectors: vectors)
                    + Organizer.blurryPhotos(photos) + trips
                    + Organizer.eventAlbums(atHome, events: events, albums: albums)
                    + Organizer.lookAlikeAlbums(atHome, vectors: vectors, labels: labels, albums: albums)
                    + Organizer.albumAdditions(photos, albums: albums, vectors: vectors)
                    + Organizer.screenshots(shots.map { ($0.resource, ScreenshotCategory(text: $0.text)) }, albums: albums)
                    + Organizer.duplicateFiles(files) + Organizer.fileGroups(files, vectors: fileVectors)
                    + texts.filter { $0.0.kind == .document }.compactMap { Organizer.fileName(for: $0.0, text: $0.1) }
                    + (canAddEvents ? texts.flatMap { Organizer.events(in: $0.0, text: $0.1, existing: events) } : [])
                    + Schedule.conflictSuggestions(events.filter { ($0.ends ?? .distantPast) > .now })
            }.value
            try await library.replacePending(found, of: Set(SuggestionKind.allCases).subtracting([.custom, .preparation]))
            if app.settings.usesPersonalization {
                try await library.inferPreferences()
                try await library.inferPeople(scope: app.scope)
            }
        } catch {
            app.alert = "Suggestions couldn’t be updated. \(error.localizedDescription)"
        }
    }

    /// Made once per launch, and only while the app is open, because it needs the GPU.
    private func albumLabelVectors() async -> [String: [Float]] {
        guard app.isActive, let embedder = models.embedder(.background) else { return [:] }
        if let albumLabels, albumLabels.space == embedder.space { return albumLabels.vectors }
        var vectors: [String: [Float]] = [:]
        for (name, query) in AlbumLabel.queries {
            guard let vector = try? await embedder.embed(query: query) else { return [:] }
            vectors[name] = vector
        }
        albumLabels = (embedder.space, vectors)
        return vectors
    }

    func refreshHome() async {
        let scope = app.scope
        suggestions = (try? await library.pendingSuggestions(scope: scope, usesFeedback: app.settings.usesPersonalization)) ?? []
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
        guard reference.source == .nativeCalendar, let event = calendar.event(reference.identifier), event.calendar.allowsContentModifications,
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
            guard googleAccounts[.gmail] != nil else { return }
            remember(found.map(\.resource))
            mailFindings = found
        }
        mailTask = task
        defer {
            mailTask = nil
            mailProgress = nil
        }
        do {
            try await task.value
            note(nil, for: .gmail)
        } catch is CancellationError {
        } catch {
            note(error.localizedDescription, for: .gmail)
            throw error
        }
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

    /// Connects these services, next to the ones that already are. Returns those that
    /// Google didn't allow or that didn't answer, and why.
    func connectGoogle(_ sources: Set<SourceKind>, client: Google.ClientID) async throws -> [SourceKind: String] {
        let wanted = sources.union(googleAccounts.keys)
        try await googleSignIn.run(session: google, client: client, sources: wanted)
        let allowed = await google.credentials?.sources ?? []
        var problems: [SourceKind: String] = [:]
        for source in wanted.subtracting(allowed) { problems[source] = "It wasn’t allowed on Google’s page." }
        // Finds out now, not at the first question, if Google won't accept this client.
        let checks = allowed.map { source in
            let live = live[source]
            return (source, Task { try await live?.check() })
        }
        var failures: [(SourceKind, any Error)] = []
        for (source, check) in checks {
            do { try await check.value } catch { failures.append((source, error)) }
        }
        for (source, error) in failures {
            _ = try? await google.disconnect(source)
            problems[source] = error.localizedDescription
        }
        await googleSessionChanged()
        if googleAccounts.isEmpty {
            throw failures.contains { $0.1 as? ProviderError == .unauthorized }
                ? Google.SignInError.clientNotAccepted : failures.first?.1 ?? Google.SignInError.accessNotGranted
        }
        for source in googleAccounts.keys { googleProblems[source] = nil }
        app.update { $0.enableThings(for: Set(googleAccounts.keys)) }
        app.googleChanged()
        return problems
    }

    /// Returns false if Google couldn't confirm that access ended.
    func disconnectGoogle(_ source: SourceKind) async throws -> Bool { try await google.disconnect(source) }

    func disconnectGoogle() async throws -> Bool { try await google.disconnect() }

    private static func accounts(_ credentials: Google.Credentials?) -> [SourceKind: String] {
        guard let credentials else { return [:] }
        return Dictionary(uniqueKeysWithValues: credentials.sources.map { ($0, credentials.email) })
    }

    /// Google's terms allow nothing to be kept once access ends, whoever ended it.
    private func googleSessionChanged() async {
        let accounts = Self.accounts(await google.credentials)
        guard accounts != googleAccounts else { return }
        let ended = Set(googleAccounts.filter { accounts[$0.key] != $0.value }.keys)
        googleAccounts = accounts
        if !ended.isEmpty {
            liveItems = liveItems.filter { !ended.contains($0.key.source) }
            if ended.contains(.googleCalendar) { liveToday = nil }
            if ended.contains(.gmail) {
                stopCheckingMail()
                mailFindings = nil
            }
            for source in ended { googleProblems[source] = nil }
            do { try await library.forgetAnswers(from: ended) } catch {
                app.alert = "Some answers based on Google couldn’t be deleted. \(error.localizedDescription)"
            }
            customThings = (try? await library.customThings()) ?? customThings
        }
        app.googleChanged()
    }

    func note(_ problem: String?, for source: SourceKind) {
        if source.isLive, googleAccounts[source] != nil { googleProblems[source] = problem }
    }

    /// Today's events for Home. Read only while the app is open, at most every five minutes.
    private func googleEventsToday() async -> [Resource] {
        guard app.isActive, app.scope.readableSources.contains(.googleCalendar),
              let calendar = live[.googleCalendar] as? GoogleCalendarSource else { return [] }
        let start = Calendar.current.startOfDay(for: .now)
        if let liveToday, liveToday.read > max(start, .now.addingTimeInterval(-300)) { return liveToday.events }
        do {
            let events = try await calendar.events(from: start, to: Calendar.current.date(byAdding: .day, value: 1, to: start)!)
            guard googleAccounts[.googleCalendar] != nil else { return [] }
            remember(events)
            liveToday = (events, .now)
            note(nil, for: .googleCalendar)
            return events
        } catch {
            note(error.localizedDescription, for: .googleCalendar)
            return liveToday?.events ?? []
        }
    }

    func remember(_ items: [Resource]) {
        for item in items where item.reference.source.isLive && googleAccounts[item.reference.source] != nil {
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
            guard let item = try? await live[reference.source]?.resource(reference) else { continue }
            remember([item])
            found[reference] = item
        }
        return references.compactMap { found[$0] }
    }

    // MARK: Custom Things

    func save(_ thing: CustomThing) async throws {
        try thing.validate()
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
        guard let notice = Notices.digest(new, last: history.lastSent()) else { return }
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
        googleAccounts = [:]
        googleProblems = [:]
        liveItems = [:]
        liveToday = nil
        _ = try? await google.disconnect()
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

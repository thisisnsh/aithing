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
    let links: Links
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
    /// The saved suggestions as lines. Several can be one line.
    private var saved: [Offer] = []
    /// Lines without a saved suggestion that the user put away until the next launch.
    private var hiddenOffers: Set<String> = []
    private(set) var customThings: [CustomThing] = []
    private(set) var runningThings: Set<CustomThing.ID> = []

    @ObservationIgnored unowned let app: AppModel
    /// Items from live sources seen since launch. In memory only.
    @ObservationIgnored private var liveItems: [ResourceReference: Resource] = [:]
    /// Suggestions are looked for once per launch and after something changed.
    @ObservationIgnored private var needsInsights = true
    @ObservationIgnored private var further: Task<Void, Never>?
    /// Some depend on the day, such as birthdays.
    @ObservationIgnored private var insightsDay: Date?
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
        links = Links(library: library, engine: engine) { [unowned app] in app.scope }
        googleAccounts = google.accounts
        changed.action = { [weak self] in await self?.googleChanged() }
        indexer.onFinished = { [weak self] didChange, reason in await self?.finishedAnalysis(didChange, reason) }
        models.onInstalled = { [weak self] in self?.analyze(.automatic) }
        Task {
            try? await library.pruneHistory(olderThan: app.settings.historyDays)
            try? await library.forgetAnswers(
                from: Set(SourceKind.google), before: .now.addingTimeInterval(-Google.longestRetention))
            customThings = (try? await library.customThings()) ?? []
            // Access can end while the app isn't running, or while something is being noted.
            try? await library.keepClues(only: googleAccounts.flatMap { account in account.sources.map { (source: $0, account: account.email) } })
            await cluesChanged()
            await refreshHome()
        }
    }

    // MARK: Analysis

    /// `startedByUser` for something the user just did, such as turning on a Thing.
    func analyze(_ reason: Indexer.Reason, startedByUser: Bool = false) {
        guard !app.scope.readableSources.isEmpty else { return }
        indexer.start(reason, startedByUser: startedByUser || reason == .requested) { [unowned app] in app.scope.readableSources }
    }

    /// While the app is open: a quiet look at everything, every so often and when a source
    /// says that something changed.
    func refresh() {
        analyze(.refresh)
        lookFurther()
    }

    /// The user pulled down.
    func refreshNow() {
        Usage.log(.refreshed)
        analyze(.requested)
        lookFurther()
    }

    /// Reads accounts that the user lets it watch, and lets the model think about links. Both
    /// can take a while, so nothing waits for them. The model does what the user asks first.
    func lookFurther() {
        guard further == nil, app.isActive, app.settings.hasCompletedOnboarding else { return }
        further = Task {
            defer { further = nil }
            var didChange = await watchAccounts()
            if didChange { await cluesChanged() }
            if !Task.isCancelled, let model = localModel(.workflow, .background) { didChange = await links.think(model) || didChange }
            if didChange, !Task.isCancelled { await refreshHome() }
        }
    }

    func stopLookingFurther() { further?.cancel() }

    private func watchAccounts() async -> Bool {
        guard !app.settings.watchedSources.isEmpty else { return false }
        var didChange = false
        for (interface, data) in activeInterfaces where !Task.isCancelled { didChange = await interface.watch(data) || didChange }
        return didChange
    }

    /// Turns reading an account on its own on or off. Off deletes what it had noted.
    func setWatched(_ source: SourceKind, _ isOn: Bool) async {
        app.update { if isOn { $0.watchedSources.insert(source) } else { $0.watchedSources.remove(source) } }
        if isOn { return lookFurther() }
        stopLookingFurther()
        await further?.value
        do { try await library.forgetClues(from: source) } catch { app.fail("Some notes from \(source.name) couldn’t be deleted.", error) }
        await cluesChanged()
        await refreshHome()
    }

    /// What may be read or suggested has changed.
    func scopeChanged() { needsInsights = true }

    private func finishedAnalysis(_ didChange: Bool, _ reason: Indexer.Reason) async {
        let today = Calendar.current.startOfDay(for: .now)
        needsInsights = needsInsights || didChange || insightsDay != today
        if reason == .brief, !Task.isCancelled {
            // Working out everything takes longer than iOS gives here, so the rest waits.
            if didChange { await refreshSuggestions(isBrief: true) }
            // By rules only, because no model may run here.
            if await watchAccounts() { await cluesChanged() }
            return await refreshHome()
        }
        // A stopped pass is picked up again later, and suggestions wait until then.
        guard !Task.isCancelled else { return await refreshHome() }
        let isNews = needsInsights
        if needsInsights {
            needsInsights = false
            insightsDay = today
            await refreshSuggestions()
        }
        if reason == .background, await watchAccounts() { await cluesChanged() }
        await runDueThings(didChange: didChange)
        // Most quiet looks find nothing, and then only times move on.
        if reason == .refresh, !isNews { await refreshOffers() } else { await refreshHome() }
    }

    /// Asks every Thing that is on. One that fails doesn't take the others with it.
    /// Links, and what Things make of clues that aren't theirs.
    private func cluesChanged() async {
        await links.update()
        let context = suggestionContext()
        for thing in app.scope.activeThings where thing.sources.isEmpty {
            guard let module = Things.registry.module(thing.id), let found = try? await module.suggestions(from: context) else { continue }
            try? await library.replacePending(found, of: module.kinds)
        }
    }

    private func refreshSuggestions(isBrief: Bool = false) async {
        let context = suggestionContext()
        // First, because some Things work with what the others noticed.
        if !isBrief { await links.read(context) }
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
                app.fail("Suggestions for \(thing.name) couldn’t be updated.", error)
            }
        }
        guard !isBrief else { return }
        await links.update()
        guard app.settings.usesPersonalization else { return }
        try? await library.inferPreferences(things: Things.registry)
        try? await library.inferPeople(scope: app.scope)
    }

    /// The user put something away, or brought it back.
    func decided() async {
        await cluesChanged()
        await refreshHome()
    }

    func suggestionContext() -> SuggestionContext {
        SuggestionContext(
            library: library, scope: app.scope, space: models.embedder()?.space,
            albums: { await Task.detached { PhotoSource.contentsOfAlbums() }.value },
            embed: { [weak self] in await self?.vectors(for: $0) ?? [:] })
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
        await refreshOffers()
        for (interface, data) in activeInterfaces { await interface.refresh(data) }
    }

    private func refreshOffers() async {
        suggestions = (try? await library.pendingSuggestions(scope: app.scope, usesFeedback: app.settings.usesPersonalization)) ?? []
        saved = await offers(from: suggestions)
    }

    private func offers(from suggestions: [Suggestion]) async -> [Offer] {
        let items = (try? await library.resources(Array(Set(suggestions.flatMap(\.evidence))))) ?? []
        return Things.registry.offers(
            from: suggestions, in: OfferContext(items: Dictionary(items.map { ($0.reference, $0) }, uniquingKeysWith: { $1 })))
    }

    private var activeInterfaces: [(any ThingInterface, ThingData)] {
        app.scope.activeThings.compactMap { thing in Things.interface(thing.id).map { ($0, ThingData(self, thing: thing.id)) } }
    }

    /// For Home. What belongs to a linked group is one line there, and the rest is on its page.
    var offers: [Offer] { allOffers.withoutJoined(links.groups, in: Things.registry).withoutRepeats() }

    /// Everything worth a look, best first, across all Things that are on.
    var allOffers: [Offer] {
        let others = activeInterfaces.flatMap { $0.offers($1) }
        return ThingRegistry.rank(saved, with: others).filter { !hiddenOffers.contains($0.id) }
    }

    /// What is there today, and what is turned on.
    func countDay() {
        Usage.shared.update(UsageProfile(
            settings: app.settings, things: Things.registry, hasModel: !models.languages.isEmpty, hasGoogle: !googleAccounts.isEmpty,
            hasChatGPT: chatGPTAccount != nil, memory: ProcessInfo.processInfo.physicalMemory))
        Usage.shared.day {
            .day(
                things: app.settings.enabledThings.count, ownThings: customThings.count, items: indexer.counts.values.reduce(0) { $0 + $1.items }, offers: allOffers.count,
                links: links.groups.count, models: models.installed.count, accounts: googleAccounts.count)
        }
    }

    func dismiss(_ offer: Offer) async {
        Usage.log(.offer(.dismissed, offer, in: Things.registry))
        if offer.suggestions.isEmpty { hiddenOffers.insert(offer.id) }
        await decide(Dictionary(uniqueKeysWithValues: offer.suggestions.map { ($0.id, .dismissed) }))
    }

    /// Brings back what the user turned down.
    func restore(_ offer: Offer) async {
        Usage.log(.offer(.broughtBack, offer, in: Things.registry))
        hiddenOffers.remove(offer.id)
        await decide(Dictionary(uniqueKeysWithValues: offer.suggestions.map { ($0.id, .pending) }))
    }

    /// What an approved change means for the suggestions behind it.
    func settle(_ offer: Offer, by draft: ActionDraft) async {
        await decide(offer.thing.flatMap(Things.registry.module)?.settled(offer, by: draft)
            ?? Dictionary(uniqueKeysWithValues: offer.suggestions.map { ($0.id, .accepted) }))
    }

    func decide(_ decisions: [Suggestion.ID: Suggestion.Status]) async {
        guard !decisions.isEmpty else { return }
        do { try await library.decide(decisions) } catch { app.fail("Your choice couldn’t be saved.", error) }
        await refreshOffers()
    }

    func dismissedOffers() async -> [Offer] {
        await offers(from: (try? await library.dismissedSuggestions(scope: app.scope)) ?? [])
    }

    /// Pressing Undo is the approval for exactly this reversal.
    func undo(_ draft: ActionDraft) async -> Toast {
        do {
            let proposal = try await actions.proposal(for: draft)
            let outcome = try await actions.approve(proposal, draft: draft, autonomy: app.settings.autonomy, scope: app.scope, isUndo: true)
            Usage.log(.changeMade(UsageWord(draft.call.tool, in: Things.registry), outcome: outcome.outcome.usage, items: draft.targets.count, isEdited: false, origin: .undo))
            try? await library.settleUndo(draft)
            analyze(.automatic)
            return Toast(text: outcome.message, symbol: outcome.outcome == .succeeded ? "checkmark" : "exclamationmark.triangle")
        } catch {
            Usage.log(.problem("undo", UsageWord(error)))
            return Toast(text: "Couldn’t undo. \(error.localizedDescription)", symbol: "exclamationmark.triangle")
        }
    }

    /// A change to start from for an event that the user wants to move. Nil if it's gone.
    func moveDraft(for reference: ResourceReference) -> ActionDraft? {
        guard reference.source == .nativeCalendar, let event = app.calendar.event(reference.identifier), event.calendar.allowsContentModifications,
              !event.isAllDay else { return nil }
        return .moveEvent(reference, start: event.startDate, end: event.endDate, span: event.hasRecurrenceRules ? .this : nil)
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
    func localModel(_ role: ModelRole, _ priority: ModelRuntime.Priority = .interactive) -> LocalLanguageModel? {
        let descriptors = models.languages.map(\.descriptor)
        let assigned = app.settings.assignments[role].flatMap { id in descriptors.contains { $0.id == id } ? id : nil }
        let policy = RoutingPolicy(assignments: assigned.map { [role: $0] } ?? [:])
        // The biggest installed model is the best default.
        let router = ModelRouter(models: models.languages.sorted { $0.size > $1.size }.map(\.descriptor))
        guard ModelRuntime.isSupported, let route = try? router.route(
            ModelRequest(role: role, capabilities: role == .vision ? [.textGeneration, .vision] : [.textGeneration], usesPersonalData: true), policy: policy) else { return nil }
        return models.language(route.model.id, priority)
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
        Usage.log(.connected("chatgpt", isOn: true))
    }

    /// Returns false if OpenAI couldn't confirm that the session ended.
    func disconnectChatGPT() async throws -> Bool {
        let isConfirmed = try await chatGPT.disconnect()
        chatGPTAccount = nil
        app.removeProvider(ChatGPT.providerID)
        Usage.log(.connected("chatgpt", isOn: false))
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
    func isConnected(_ item: ResourceReference) -> Bool {
        googleAccounts.contains { $0.email == item.account && $0.sources.contains(item.source) }
    }

    /// Google's terms allow nothing to be kept once access ends, whoever ended it. What came
    /// from another account stays.
    private func googleChanged() async {
        let before = googleAccounts, now = google.accounts
        guard now != before else { return }
        googleAccounts = now
        for account in now { for source in account.sources.subtracting(before.first { $0.email == account.email }?.sources ?? []) { Usage.log(.connected(UsageWord(source), isOn: true)) } }
        var hasEnded = false
        for account in before {
            let ended = account.sources.subtracting(now.first { $0.email == account.email }?.sources ?? [])
            guard !ended.isEmpty else { continue }
            for source in ended { Usage.log(.connected(UsageWord(source), isOn: false)) }
            // What is being read from it right now must not be noted afterward.
            if !hasEnded {
                stopLookingFurther()
                await further?.value
            }
            hasEnded = true
            liveItems = liveItems.filter { $0.key.account != account.email || !ended.contains($0.key.source) }
            for interface in Things.interfaces { interface.accessEnded(ended, account: account.email) }
            for source in ended { googleProblems[.init(source, account.email)] = nil }
            do {
                try await library.forgetAnswers(from: ended, account: account.email)
                try await library.forgetClues(from: ended, account: account.email)
            } catch { app.fail("Some answers based on Google couldn’t be deleted.", error) }
        }
        if hasEnded { await cluesChanged() }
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

    /// The connected accounts of a source that is searched live, if a Thing that is on uses it.
    func liveAccounts(_ source: SourceKind) -> [LiveAccount] {
        app.scope.readableSources.contains(source) ? google.accounts(for: source) : []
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
        let trigger: UsageWord = switch thing.trigger {
        case .manual: "manual"
        case .sourceChange: "source_change"
        case .daily: "daily"
        }
        Usage.log(.ownThingSaved(
            isNew: !customThings.contains { $0.id == thing.id }, features: thing.features.count, trigger: trigger, place: thing.environment == .onDevice ? "iphone" : "elsewhere"))
        customThings = try await library.customThings()
    }

    func delete(_ thing: CustomThing) async throws {
        try await library.deleteCustomThing(thing.id)
        Usage.log(.dataDeleted("own_thing"))
        customThings = try await library.customThings()
    }

    /// What a feature finds right now, for the editor. Nil if only Google could tell.
    func preview(_ feature: CustomThing.Feature) async throws -> [ResourceReference]? {
        try await engine.preview(feature, scope: app.scope, embedder: models.embedder())
    }

    enum ThingProblem: Error, LocalizedError {
        case modelMissing

        var errorDescription: String? {
            "The model this Thing uses isn’t available. Install or connect it again, or edit the Thing to use another."
        }
    }

    /// Runs with a model on this iPhone. Returns nil if it is running already.
    @discardableResult
    func run(_ thing: CustomThing, byHand: Bool = true) async -> CustomThing.Run? {
        guard runningThings.insert(thing.id).inserted else { return nil }
        let start = Date.now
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
        count(updated.lastRun, byHand, start)
        // Without a model, as in the background, unchanged results keep their written answer.
        let latest = customThings.first { $0.id == thing.id }?.lastRun
        if !app.isActive, updated.lastRun?.failure == nil, updated.lastRun?.evidence == latest?.evidence { return latest }
        await keep(updated.lastRun, of: thing.id)
        return updated.lastRun
    }

    private func count(_ run: CustomThing.Run?, _ byHand: Bool, _ start: Date) {
        Usage.log(.ownThingRun(byHand: byHand, isFine: run?.failure == nil, results: run?.evidence.count ?? 0, seconds: Int(Date.now.timeIntervalSince(start))))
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
        return await albumContents()()
    }

    /// Every album with what is in it, read when it's asked for.
    func albumContents() -> @Sendable () async -> [PhotoAlbum] {
        guard app.scope.readableSources.contains(.photos) else { return { [] } }
        return { await Task.detached { PhotoSource.contentsOfAlbums() }.value }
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
        let prepared = try await engine.prepareRemote(thing, scope: app.scope, embedder: models.embedder(), localModel: localModel(.workflow))
        return RemoteRun(thing: thing, prepared: prepared, request: DisclosureRequest(
            question: prepared.question, items: prepared.context, provider: choice.provider, model: choice.model.name,
            usesWebSearch: thing.usesWebSearch && choice.model.capabilities.contains(.webSearch), isFound: true))
    }

    /// Call only after the user pressed Send on the review of this run.
    @discardableResult
    func run(_ run: RemoteRun, sending items: [ContextItem]) async -> CustomThing.Run? {
        guard runningThings.insert(run.thing.id).inserted else { return nil }
        defer { runningThings.remove(run.thing.id) }
        let result: CustomThing.Run, start = Date.now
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
        count(result, true, start)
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
            if isDue { await run(thing, byHand: false) }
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
        for reminder in activeInterfaces.flatMap({ interface, _ in interface.reminders }) { await Notifications.add(reminder, isPlanned: true) }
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
        stopLookingFurther()
        await further?.value
        for interface in Things.interfaces { interface.forget() }
        links.forget()
        await indexer.waitUntilStopped()
        actions.revokeAll()
        try await library.eraseAll()
        await models.removeAll()
        _ = try? await chatGPT.disconnect()
        googleAccounts = []
        googleProblems = [:]
        liveItems = [:]
        _ = try? await google.disconnectAll()
        Keychain.eraseAll()
        chatGPTAccount = nil
        customThings = []
        suggestions = []
        saved = []
        hiddenOffers = []
        await indexer.refreshCounts()
    }
}

/// Lets the session report a change before `Services` exists to hear it.
@MainActor
private final class GoogleChange {
    var action: (() async -> Void)?
}

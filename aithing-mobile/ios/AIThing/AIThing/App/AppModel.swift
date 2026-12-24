import AIThingCore
import AIThingRuntime
import Foundation
import Observation
import UserNotifications

/// Settings, permissions and folders. Policy lives in AIThingCore; this type connects
/// it to storage and to the platform's permission APIs.
@MainActor @Observable
final class AppModel {
    /// Nil if saved data exists but can't be read. Nothing is written in that state.
    private(set) var services: Services?
    private(set) var settings = AppSettings()
    private(set) var folders: [FolderAccess.Entry] = []
    private(set) var authorizations: [SourceKind: SourceAuthorization] = [:]
    private(set) var isActive = false
    /// A failure to tell the user about. Cleared when they dismiss it.
    var alert: String?
    /// Set when it's a good moment to ask for a rating. Cleared once iOS was asked.
    var asksForRating = false
    /// Set while a sheet shows failures itself.
    var isReviewing = false
    /// Where a notification leads. Cleared once it's open.
    var destination: Notice.Target?

    @ObservationIgnored private var refreshing: Task<Void, Never>?
    @ObservationIgnored private var waiting: Task<Void, Never>?
    /// Tells when a source on this iPhone changes.
    @ObservationIgnored private var observers: [SourceKind: AnyObject] = [:]
    private let directory: URL
    private let settingsStore: ProtectedStore<AppSettings>
    private let folderStore: ProtectedStore<[AuthorizedFolder]>
    @ObservationIgnored let calendar = CalendarSource()
    @ObservationIgnored let notes: NoteStore
    /// Everything on this iPhone that data comes from, in the order it is read.
    @ObservationIgnored private(set) lazy var connectors: [any Connector] = [
        CalendarsConnector(calendar: calendar) { [unowned self] in settings.hiddenCalendars },
        RemindersConnector(calendar: calendar) { [unowned self] in settings.hiddenCalendars },
        ContactsConnector(),
        PhotosConnector(),
        FoldersConnector { [unowned self] in folders },
        NotesConnector(store: notes),
        MusicConnector(),
    ]

    private static let place = URL.applicationSupportDirectory.appending(path: "AIThing")
    static let shared = AppModel(directory: place)
    /// Previews have a model of their own, which must not count anything.
    private var isPreview: Bool { directory != Self.place }

    init(directory: URL) {
        self.directory = directory
        notes = NoteStore(directory: directory.appending(path: "Notes"))
        settingsStore = ProtectedStore(directory: directory, name: "settings")
        folderStore = ProtectedStore(directory: directory, name: "folders")
        load()
    }

    // MARK: Loading

    func load() {
        do {
            if let saved = try settingsStore.load() {
                settings = saved
            } else {
                // Keeps the installation ID the same from the first launch on.
                try settingsStore.save(settings)
            }
            resolveFolders(try folderStore.load() ?? [])
            services = try services ?? Services(app: self, directory: directory)
            update { $0.moveGoogleServices(connected: (services?.googleAccounts ?? []).reduce(into: []) { $0.formUnion($1.sources) }, things: Things.registry) }
            refreshAuthorizations()
            if !isPreview { Usage.shared.follow(settings) }
        } catch {
            services = nil
        }
    }

    /// Permissions can change outside the app, so this runs on every return to it.
    func becameActive() {
        isActive = true
        if services == nil {
            load()
        } else {
            resolveFolders(folders.map(\.folder))
            refreshAuthorizations()
        }
        services?.indexer.isEmbeddingPaused = false
        Usage.shared.appOpened()
        keepRefreshing()
        Task {
            await Notifications.removePlanned()
            await services?.models.runtime.resume()
            await services?.refreshChatGPTAccount()
            services?.analyze(.automatic)
            services?.lookFurther()
            await services?.refreshHome()
            services?.countDay()
        }
    }

    /// Something went well, which is when a rating is welcome.
    func wentWell() {
        var asks = false
        update { asks = $0.rating.wentWell() }
        guard asks else { return }
        asksForRating = true
        Usage.log(.ratingAsked(moments: settings.rating.moments))
    }

    /// Between two looks for something new while the app is open.
    private static let pause = Duration.seconds(45)

    private func keepRefreshing() {
        refreshing?.cancel()
        refreshing = Task {
            while true {
                do { try await Task.sleep(for: Self.pause) } catch { return }
                // Saving power is worth more than being a minute ahead.
                if settings.hasCompletedOnboarding, !ProcessInfo.processInfo.isLowPowerModeEnabled { services?.refresh() }
            }
        }
    }

    /// Several changes in a row, such as a burst of photos, are one look.
    private func sourceChanged() {
        guard isActive, settings.hasCompletedOnboarding else { return }
        waiting?.cancel()
        waiting = Task {
            do { try await Task.sleep(for: .seconds(2)) } catch { return }
            services?.refresh()
        }
    }

    /// Before the app reaches the background, so that no GPU work is left there. iOS ends
    /// apps that use the GPU in the background, unless it agreed to that.
    func becameInactive() {
        refreshing?.cancel()
        services?.stopLookingFurther()
        guard let indexer = services?.indexer else { return }
        if !indexer.continued.isGoingOn {
            indexer.stop()
        } else if !indexer.continued.usesGPU {
            indexer.isEmbeddingPaused = true
        }
    }

    func leftForeground() {
        isActive = false
        Usage.shared.appLeft()
        becameInactive()
        for interface in Things.interfaces { interface.leftForeground() }
        Task {
            if services?.indexer.continued.usesGPU != true { await services?.models.runtime.suspend() }
            BackgroundWork.schedule(isAllowed: settings.analyzesInBackground)
            await services?.userLeft()
        }
    }

    /// The shortcut brought notes, or some were deleted.
    func notesChanged() {
        refreshAuthorizations()
        if isActive { services?.refresh() }
    }

    /// Deletes copies of notes. Nil deletes all of them.
    func deleteNotes(_ identifiers: [String]?) {
        Usage.log(.dataDeleted(identifiers == nil ? "all_notes" : "note"))
        do {
            if let identifiers { for id in identifiers { try notes.remove(id) } } else {
                try notes.removeAll()
                Inbox.removeAll()
            }
        } catch { fail("The copy couldn’t be deleted.", error) }
        Task {
            if let library = services?.library {
                let left = Set(notes.identifiers())
                let gone = ((try? await library.references(source: .notes)) ?? []).filter { !left.contains($0.identifier) }
                do { try await library.remove(gone) } catch { fail("The copy couldn’t be removed from search.", error) }
            }
            notesChanged()
            await services?.decided()
        }
    }

    private func resolveFolders(_ saved: [AuthorizedFolder]) {
        folders = FolderAccess.resolve(saved)
        let current = folders.map(\.folder)
        // Resolving can renew a bookmark. If saving it fails, the old one still
        // works for now and is renewed again next time.
        if current != saved { try? folderStore.save(current) }
    }

    private func refreshAuthorizations() {
        var states: [SourceKind: SourceAuthorization] = [:]
        for source in SourceKind.allCases {
            if source.isLive {
                states[source] = services?.googleAccounts.contains { $0.sources.contains(source) } == true ? .granted : .notRequested
            } else {
                let state = connector(source)?.authorization() ?? .notRequested
                states[source] = settings.pausedSources.contains(source) && state.canRead ? .notRequested : state
            }
        }
        authorizations = states
        Inbox.setOpen(scope.activeThings.contains { $0.sources.contains(.notes) })
        for connector in connectors where connector.authorization().canRead && observers[connector.source] == nil {
            observers[connector.source] = connector.observe { [weak self] in Task { @MainActor in self?.sourceChanged() } }
        }
        // What was learned from a source goes when its permission does (PI-10).
        for (source, state) in states where state == .denied || state == .restricted || state == .insufficient {
            Task { try? await services?.library.remove(source: source) }
        }
    }

    func connector(_ source: SourceKind) -> (any Connector)? { connectors.first { $0.source == source } }

    // MARK: Things

    var scope: AccessScope {
        AccessScope(things: Things.registry, enabledThings: settings.enabledThings, authorizations: authorizations)
    }

    /// Sources that are on but can't be read, so answers can say what they missed.
    var unreadableSources: [SourceKind] {
        scope.unreadableSources
    }

    func status(of thing: ThingContract) -> ThingStatus {
        .derive(for: thing, isEnabled: isEnabled(thing), authorizations: authorizations)
    }

    func isEnabled(_ thing: ThingContract) -> Bool {
        settings.enabledThings.contains(thing.id)
    }

    func setEnabled(_ enabled: Bool, for thing: ThingContract) {
        update {
            if enabled {
                $0.enabledThings.insert(thing.id)
            } else {
                $0.enabledThings.remove(thing.id)
            }
        }
        scopeChanged()
    }

    func advanceOnboarding() {
        update { $0.advanceOnboarding() }
        guard settings.hasCompletedOnboarding else { return }
        Usage.log(.welcomeFinished(things: settings.enabledThings.count, models: services?.models.installed.count ?? 0))
        services?.analyze(.automatic, startedByUser: true)
        Task { await services?.refreshHome() }
    }

    func requestAccess(to source: SourceKind) async {
        guard let connector = connector(source) else { return }
        update { $0.pausedSources.remove(source) }
        let answer = await connector.request()
        authorizations[source] = answer
        Usage.log(.accessAnswered(UsageWord(source), UsageWord(answer)))
        scopeChanged()
    }

    /// A Google source was connected or disconnected, here or at Google.
    func googleChanged() {
        refreshAuthorizations()
        scopeChanged()
    }

    private func scopeChanged() {
        services?.actions.revokeAll()
        services?.scopeChanged()
        guard settings.hasCompletedOnboarding else { return }
        services?.analyze(.automatic, startedByUser: isActive)
        Task { await services?.refreshHome() }
    }

    /// Applies a change only once it is saved, so the screen never shows a setting
    /// that would be lost.
    func update(_ change: (inout AppSettings) -> Void) {
        guard services != nil else { return }
        var updated = settings
        change(&updated)
        guard updated != settings else { return }
        do {
            try settingsStore.save(updated)
            let old = settings
            settings = updated
            if !isPreview {
                Usage.shared.follow(updated)
                for event in UsageEvent.changes(from: old, to: updated) { Usage.log(event) }
            }
        } catch {
            fail("Your change couldn’t be saved.", error)
        }
    }

    func setNotifications(_ isOn: Bool) async {
        guard isOn else {
            update { $0.notifies = false }
            return
        }
        let isAllowed = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
        update { $0.notifies = isAllowed }
        if !isAllowed { alert = "Allow notifications for AI Thing in Settings to turn this on." }
    }

    func setHidden(_ isHidden: Bool, calendar: String) {
        update {
            if isHidden { $0.hiddenCalendars.insert(calendar) } else { $0.hiddenCalendars.remove(calendar) }
        }
        services?.analyze(.automatic)
    }

    /// Tells the user what went wrong, and counts the kind of error.
    func fail(_ text: String, _ error: any Error, in file: StaticString = #fileID) {
        alert = "\(text) \(error.localizedDescription)"
        Usage.log(.problem(UsageWord(stringLiteral: file), UsageWord(error)))
    }

    func fail(_ error: any Error, in file: StaticString = #fileID) {
        alert = error.localizedDescription
        Usage.log(.problem(UsageWord(stringLiteral: file), UsageWord(error)))
    }

    // MARK: Providers

    func saveProvider(_ provider: Provider) {
        update {
            if let index = $0.providers.firstIndex(where: { $0.id == provider.id }) {
                $0.providers[index] = provider
            } else {
                $0.providers.append(provider)
            }
        }
    }

    func removeProvider(_ id: String) {
        try? Keychain.write(nil, "key.\(id)")
        update { settings in
            settings.providers.removeAll { $0.id == id }
            settings.assignments = settings.assignments.filter { !$0.value.rawValue.hasPrefix("\(id)/") }
        }
    }

    // MARK: Folders

    func addFolder(_ result: Result<URL, any Error>) {
        do {
            let folder = try FolderAccess.authorize(try result.get())
            let entry = FolderAccess.resolve([folder])
            // Picking a folder again replaces its entry, including one that broke.
            let replaced = folders.filter {
                $0.isReachable ? $0.url == entry.first?.url : $0.folder.name == folder.name
            }
            try saveFolders(folders.filter { folder in !replaced.contains { $0.id == folder.id } } + entry)
            for old in replaced { forget(old.id) }
            update { $0.pausedSources.remove(.files) }
            Usage.log(.connected("folder", isOn: true))
            refreshAuthorizations()
            scopeChanged()
        } catch CocoaError.userCancelled {
        } catch {
            fail("That folder couldn’t be added.", error)
        }
    }

    func removeFolder(_ id: AuthorizedFolder.ID) {
        do {
            try saveFolders(folders.filter { $0.id != id })
            forget(id)
            Usage.log(.connected("folder", isOn: false))
            scopeChanged()
        } catch {
            fail("That folder couldn’t be removed.", error)
        }
    }

    private func forget(_ id: AuthorizedFolder.ID) {
        Task {
            try? await services?.library.remove(source: .files, account: id.uuidString)
            await services?.indexer.refreshCounts()
        }
    }

    private func saveFolders(_ entries: [FolderAccess.Entry]) throws {
        try folderStore.save(entries.map(\.folder))
        folders = entries
        refreshAuthorizations()
    }

    // MARK: Erasing

    /// Removes everything AI Thing has stored, including models and keys. System
    /// permissions stay as they are, because only the user can change those.
    func eraseAll() async {
        Usage.log(.dataDeleted("everything"))
        Usage.shared.forget()
        // Someone who said no to statistics doesn't say yes by erasing.
        let sharesUsage = settings.sharesUsage
        do {
            try notes.removeAll()
            Inbox.removeAll()
            try await services?.eraseAll()
            try folderStore.erase()
            folders = []
            try settingsStore.erase()
            settings = AppSettings()
            settings.sharesUsage = sharesUsage
            try settingsStore.save(settings)
            if !isPreview { Usage.shared.follow(settings) }
        } catch {
            fail("Some data couldn’t be erased.", error)
        }
        refreshAuthorizations()
    }
}

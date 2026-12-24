import AIThingCore
import Foundation
import Observation

/// App state shared by every screen. Policy lives in AIThingCore; this type only
/// connects it to storage and to the platform's permission APIs.
@MainActor @Observable
final class AppModel {
    enum LoadState: Equatable {
        case loaded
        /// Saved data exists but can't be read. Nothing is written in this state.
        case failed
    }

    private(set) var loadState = LoadState.loaded
    private(set) var settings = AppSettings()
    private(set) var folders: [FolderAccess.Entry] = []
    private(set) var authorizations: [SourceKind: SourceAuthorization] = [:]
    /// A failure to tell the user about. Cleared when they dismiss it.
    var alert: String?

    private let settingsStore: ProtectedStore<AppSettings>
    private let folderStore: ProtectedStore<[AuthorizedFolder]>
    private let authorizers: [SourceKind: any SourceAuthorizing]

    init(directory: URL, authorizers: [SourceKind: any SourceAuthorizing]) {
        settingsStore = ProtectedStore(directory: directory, name: "settings")
        folderStore = ProtectedStore(directory: directory, name: "folders")
        self.authorizers = authorizers
        load()
    }

    static func launch() -> AppModel {
        AppModel(
            directory: URL.applicationSupportDirectory.appending(path: "AIThing"),
            authorizers: [.photos: PhotosAuthorizer(), .nativeCalendar: CalendarAuthorizer()])
    }

    // MARK: Loading

    func load() {
        do {
            settings = try settingsStore.load() ?? AppSettings()
            resolveFolders(try folderStore.load() ?? [])
            loadState = .loaded
        } catch {
            loadState = .failed
        }
        refreshAuthorizations()
    }

    /// Permissions can change outside the app, so this runs on every return to it.
    func becameActive() {
        if loadState == .failed {
            load()
        } else {
            resolveFolders(folders.map(\.folder))
            refreshAuthorizations()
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
            if let gate = source.gate {
                states[source] = .gated(gate)
            } else if source == .files {
                states[source] = .folders(
                    reachable: folders.count(where: \.isReachable), total: folders.count)
            } else {
                states[source] = authorizers[source]?.current() ?? .notRequested
            }
        }
        authorizations = states
    }

    // MARK: Things

    func status(of thing: ThingContract) -> ThingStatus {
        .derive(for: thing, isEnabled: isEnabled(thing), authorizations: authorizations)
    }

    func isEnabled(_ thing: ThingContract) -> Bool {
        settings.enabledThings.contains(thing.id)
    }

    func setEnabled(_ enabled: Bool, for thing: ThingContract) {
        updateSettings {
            if enabled {
                $0.enabledThings.insert(thing.id)
            } else {
                $0.enabledThings.remove(thing.id)
            }
        }
    }

    func completeOnboarding() {
        updateSettings { $0.hasCompletedOnboarding = true }
    }

    func requestAccess(to source: SourceKind) async {
        guard source.gate == nil, let authorizer = authorizers[source] else { return }
        authorizations[source] = await authorizer.request()
    }

    /// Applies a change only once it is saved, so the screen never shows a setting
    /// that would be lost.
    private func updateSettings(_ change: (inout AppSettings) -> Void) {
        guard loadState == .loaded else { return }
        var updated = settings
        change(&updated)
        do {
            try settingsStore.save(updated)
            settings = updated
        } catch {
            alert = "Your change couldn’t be saved. \(error.localizedDescription)"
        }
    }

    // MARK: Folders

    func addFolder(_ result: Result<URL, any Error>) {
        do {
            let folder = try FolderAccess.authorize(try result.get())
            let entry = FolderAccess.resolve([folder])
            // Picking a folder again replaces its entry, including one that broke.
            let others = folders.filter {
                $0.isReachable ? $0.url != entry.first?.url : $0.folder.name != folder.name
            }
            try saveFolders(others + entry)
        } catch {
            alert = "That folder couldn’t be added. \(error.localizedDescription)"
        }
    }

    func removeFolder(_ id: AuthorizedFolder.ID) {
        do {
            try saveFolders(folders.filter { $0.id != id })
        } catch {
            alert = "That folder couldn’t be removed. \(error.localizedDescription)"
        }
    }

    private func saveFolders(_ entries: [FolderAccess.Entry]) throws {
        try folderStore.save(entries.map(\.folder))
        folders = entries
        refreshAuthorizations()
    }

    // MARK: Erasing

    /// Removes everything AI Thing has stored. System permissions stay as they are,
    /// because only the user can change those in Settings.
    func eraseAll() {
        do {
            try folderStore.erase()
            folders = []
            try settingsStore.erase()
            settings = AppSettings()
        } catch {
            alert = "Some data couldn’t be erased. \(error.localizedDescription)"
        }
        refreshAuthorizations()
    }
}

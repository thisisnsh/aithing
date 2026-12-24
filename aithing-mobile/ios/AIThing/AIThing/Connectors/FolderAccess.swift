import AIThingCore
import Foundation

/// Security-scoped access to folders picked in the system file picker.
enum FolderAccess {
    struct Entry: Identifiable, Equatable {
        let folder: AuthorizedFolder
        /// Nil when the folder was moved, deleted, or its access was withdrawn.
        let url: URL?

        var id: AuthorizedFolder.ID { folder.id }
        var isReachable: Bool { url != nil }
    }

    static func authorize(_ url: URL) throws -> AuthorizedFolder {
        let isScoped = url.startAccessingSecurityScopedResource()
        defer { if isScoped { url.stopAccessingSecurityScopedResource() } }
        return AuthorizedFolder(name: url.lastPathComponent, bookmark: try url.bookmarkData())
    }

    static func resolve(_ folders: [AuthorizedFolder]) -> [Entry] {
        folders.map { folder in
            var isStale = false
            guard let url = try? URL(
                resolvingBookmarkData: folder.bookmark, bookmarkDataIsStale: &isStale)
            else { return Entry(folder: folder, url: nil) }

            let isScoped = url.startAccessingSecurityScopedResource()
            defer { if isScoped { url.stopAccessingSecurityScopedResource() } }
            guard (try? url.checkResourceIsReachable()) == true else {
                return Entry(folder: folder, url: nil)
            }
            var current = folder
            if isStale, let renewed = try? url.bookmarkData() {
                current.bookmark = renewed
            }
            return Entry(folder: current, url: url)
        }
    }
}

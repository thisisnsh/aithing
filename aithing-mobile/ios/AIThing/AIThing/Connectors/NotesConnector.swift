import AIThingCore
import SwiftUI

/// Copies of notes. iOS lets no app read Notes, so a shortcut or the share sheet hands them over.
struct NotesConnector: Connector {
    let source = SourceKind.notes
    let isPicked = true
    let store: NoteStore

    /// There is no permission. Handing notes over is the permission.
    func authorization() -> SourceAuthorization { store.isEmpty && Inbox.isEmpty ? .notRequested : .granted }
    func request() async -> SourceAuthorization { authorization() }

    func read(_ pass: ReadingPass) async throws -> Bool {
        let store = store
        let current = try await Task.detached {
            try Inbox.empty(into: store)
            return Dictionary(store.all().map { ($0.id, $0.revision) }, uniquingKeysWith: { first, _ in first })
        }.value
        return try await IndexPass.run(pass.library, source: .notes, current: current, checkpoint: pass.checkpoint, progress: pass.progress) { id in
            store.note(id).map(NotesThing.resource)
        }
    }

    func existing(_ items: [ResourceReference]) -> [ResourceReference] { items.filter { store.note($0.identifier) != nil } }

    func original(_ item: Resource, close: @escaping () -> Void) -> AnyView? {
        store.note(item.reference.identifier).map { NotePage(note: $0, close: close).erased }
    }

    var options: AnyView? { store.isEmpty ? nil : NotesOptions(count: store.identifiers().count).erased }
    var setup: ConnectorSetup? {
        ConnectorSetup(detail: "Apple lets no app read Notes directly. A shortcut hands copies over instead, and you set it up once.", button: "Set Up") { NotesSetup().erased }
    }
}

/// What the share sheet left for the app, in a folder that both can reach.
enum Inbox {
    static let group = "group.com.thisisnsh.aithing"

    private static var folder: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)?.appending(path: "SharedNotes")
    }

    private static var files: [URL] {
        folder.flatMap { try? FileManager.default.contentsOfDirectory(at: $0, includingPropertiesForKeys: [.creationDateKey]) }?.filter { $0.pathExtension == "txt" } ?? []
    }

    static var isEmpty: Bool { files.isEmpty }

    static func empty(into store: NoteStore) throws {
        for file in files {
            if let text = try? String(contentsOf: file, encoding: .utf8), !text.isEmpty {
                let date = (try? file.resourceValues(forKeys: [.creationDateKey]))?.creationDate ?? .now
                try store.save(NoteCopy(id: file.deletingPathExtension().lastPathComponent, text: String(text.prefix(NoteStore.largest)), origin: .shared, created: date, modified: date))
            }
            try FileManager.default.removeItem(at: file)
        }
    }

    static func removeAll() { for file in files { try? FileManager.default.removeItem(at: file) } }

    /// The share sheet takes notes only while the app wants them.
    static func setOpen(_ isOpen: Bool) { UserDefaults(suiteName: group)?.set(isOpen, forKey: "takesNotes") }
}

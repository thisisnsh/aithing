import Foundation

/// Brings the index of one source up to date, an item at a time. Each item is saved before
/// the next one is read, so a pass that is stopped, or ended by iOS, continues where it was.
public enum IndexPass {
    /// `current` holds the revision of every item there is now. `checkpoint` throws to stop.
    /// Returns whether anything changed.
    nonisolated(nonsending) public static func run(
        _ library: Library, source: SourceKind, account: String? = nil, current: [String: String],
        order: ([String]) async -> [String] = { $0 },
        checkpoint: () throws -> Void,
        progress: (_ done: Int, _ total: Int) async -> Void = { _, _ in },
        read: (String) async throws -> (Resource, [IndexedChunk])?
    ) async throws -> Bool {
        let gone = try await library.references(source: source, account: account).filter { current[$0.identifier] == nil }
        try await library.remove(gone)
        let known = try await library.revisions(source: source, account: account)
        let changed = await order(current.filter { known[$0.key] != $0.value }.map(\.key))
        await progress(0, changed.count)
        for (index, identifier) in changed.enumerated() {
            try checkpoint()
            if let (resource, chunks) = try await read(identifier) {
                // Reading takes time, and what was read may be stale once a stop was asked for.
                try checkpoint()
                try await library.index(resource, chunks: chunks, space: nil)
            }
            await progress(index + 1, changed.count)
        }
        return !gone.isEmpty || !changed.isEmpty
    }
}

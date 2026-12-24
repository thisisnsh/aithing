import AIThingCore
import AIThingRuntime
import Foundation
import Observation
import Photos

/// Keeps the index up to date. Every item is saved as soon as it is done, so work can
/// stop at any point and continue later (PR-07).
@MainActor @Observable
final class Indexer {
    enum Reason {
        /// The user pressed Analyze Now, which overrides Low Power Mode.
        case requested
        case automatic
        /// In the background, where iOS doesn't allow GPU work.
        case background
    }

    struct Progress: Equatable {
        var source: SourceKind
        var isEmbedding = false
        var done = 0
        var total = 0
    }

    struct Failure: Hashable {
        let source: SourceKind
        let message: String
    }

    private(set) var progress: Progress?
    private(set) var counts: [SourceKind: Library.Counts] = [:]
    private(set) var awaitingEmbedding = 0
    private(set) var unreadable = 0
    private(set) var failures: [Failure] = []
    private(set) var lastFinished: Date?
    private(set) var pauseReason: String?
    var isRunning: Bool { task != nil }

    /// Called after a pass that changed something.
    var onFinished: (@MainActor (Bool) async -> Void)?

    private let library: Library
    private let models: ModelStore
    private let calendar: CalendarSource
    private var task: Task<Void, Never>?
    /// Asked for while a pass was running or stopping.
    private var next: (reason: Reason, input: @MainActor () -> Input)?

    struct Input {
        let sources: Set<SourceKind>
        let folders: [AuthorizedFolder]
        let hiddenCalendars: Set<String>
        let scope: AccessScope
    }

    init(library: Library, models: ModelStore, calendar: CalendarSource) {
        self.library = library
        self.models = models
        self.calendar = calendar
        Task {
            lastFinished = try? await library.state(Date.self, for: "analysis.finished")
            await refreshCounts()
        }
    }

    func start(_ reason: Reason, input: @escaping @MainActor () -> Input) {
        guard task == nil else {
            next = (reason, input)
            return
        }
        task = Task {
            await run(reason, input())
            progress = nil
            task = nil
            if let next {
                self.next = nil
                start(next.reason, input: next.input)
            }
        }
    }

    func stop() {
        next = nil
        task?.cancel()
    }

    func waitUntilStopped() async { await task?.value }

    // MARK: One pass

    private func run(_ reason: Reason, _ input: Input) async {
        failures = []
        pauseReason = nil
        var didChange = false
        do {
            if input.sources.contains(.nativeCalendar) { didChange = try await calendars(input) || didChange }
            if input.sources.contains(.photos) { didChange = try await photos(reason) || didChange }
            if input.sources.contains(.files) { didChange = try await files(reason, input.folders) || didChange }
            if reason != .background { didChange = try await embed(reason, input.sources) || didChange }
            if input.sources.contains(.photos) { try await findIdenticalPhotos(reason) }
            lastFinished = .now
            try await library.setState(lastFinished, for: "analysis.finished")
        } catch is CancellationError {
        } catch RuntimeError.stopped {
        } catch let pause as Pause {
            pauseReason = pause.message
        } catch {
            failures.append(Failure(source: progress?.source ?? .files, message: error.localizedDescription))
        }
        await refreshCounts()
        await onFinished?(didChange)
    }

    private struct Pause: Error { let message: String }

    /// Between items: stop if asked, if the iPhone is hot, or to save power (PR-08).
    private func checkpoint(_ reason: Reason) throws {
        try Task.checkCancellation()
        let process = ProcessInfo.processInfo
        if process.thermalState.rawValue >= ProcessInfo.ThermalState.serious.rawValue {
            throw Pause(message: "Paused because your iPhone is warm.")
        }
        if process.isLowPowerModeEnabled, reason != .requested {
            throw Pause(message: "Paused while Low Power Mode is on.")
        }
    }

    private func calendars(_ input: Input) async throws -> Bool {
        progress = Progress(source: .nativeCalendar)
        let calendar = calendar, hidden = input.hiddenCalendars
        let events = await Task.detached { calendar.events(hiding: hidden) }.value
        let known = try await library.revisions(source: .nativeCalendar)
        let current = Set(events.map(\.0.reference.identifier))
        let gone = try await library.resources(SearchFilter(sources: [.nativeCalendar]))
            .map(\.reference).filter { !current.contains($0.identifier) }
        try await library.remove(gone)
        let changed = events.filter { known[$0.0.reference.identifier] != $0.0.revision }
        progress?.total = changed.count
        for (event, chunks) in changed {
            try Task.checkCancellation()
            try await library.index(event, chunks: chunks, space: nil)
            progress?.done += 1
        }
        return !gone.isEmpty || !changed.isEmpty
    }

    private func photos(_ reason: Reason) async throws -> Bool {
        progress = Progress(source: .photos)
        let current = await Task.detached { PhotoSource.allRevisions() }.value
        let known = try await library.revisions(source: .photos)
        let gone = known.keys.filter { current[$0] == nil }
        try await library.remove(gone.map(PhotoSource.reference))
        let changed = current.filter { known[$0.key] != $0.value }.map(\.key)
        progress?.total = changed.count
        // Newest first, so partial results are the useful ones (UX-22).
        let assets = await Task.detached {
            PhotoSource.assets(changed).sorted { ($0.creationDate ?? .distantPast) > ($1.creationDate ?? .distantPast) }
        }.value
        for asset in assets {
            try checkpoint(reason)
            let (resource, chunks) = await PhotoSource.analyze(asset)
            try await library.index(resource, chunks: chunks, space: nil)
            progress?.done += 1
            if progress!.done.isMultiple(of: 50) { await refreshCounts() }
        }
        return !gone.isEmpty || !changed.isEmpty
    }

    private func files(_ reason: Reason, _ folders: [AuthorizedFolder]) async throws -> Bool {
        var didChange = false
        progress = Progress(source: .files)
        for folder in folders {
            do {
                try await FileSource.withAccess(folder) { root in
                    let current = await Task.detached { FileSource.revisions(in: root) }.value
                    let account = folder.id.uuidString
                    let known = try await library.revisions(source: .files, account: account)
                    let gone = known.keys.filter { current[$0] == nil }
                    try await library.remove(gone.map { ResourceReference(source: .files, account: account, identifier: $0) })
                    let changed = current.filter { known[$0.key] != $0.value }.sorted { $0.value > $1.value }
                    didChange = didChange || !gone.isEmpty || !changed.isEmpty
                    progress?.total += changed.count
                    for (path, revision) in changed {
                        try checkpoint(reason)
                        let (resource, chunks) = await FileSource.analyze(path, revision: revision, folder: folder, root: root)
                        try Task.checkCancellation()
                        try await library.index(resource, chunks: chunks, space: nil)
                        progress?.done += 1
                    }
                }
            } catch let problem as FileSource.Problem {
                // One missing folder shouldn't stop the others. What was learned from it
                // stays out of reach until it is back, or is removed with the folder.
                failures.append(Failure(source: .files, message: "“\(folder.name)”: \(problem.localizedDescription)"))
            }
        }
        return didChange
    }

    // MARK: Embedding

    private func embed(_ reason: Reason, _ sources: Set<SourceKind>) async throws -> Bool {
        guard let embedder = models.embedder(.background) else { return false }
        var didChange = false
        for source in [SourceKind.nativeCalendar, .photos, .files] where sources.contains(source) {
            progress = Progress(
                source: source, isEmbedding: true,
                total: try await library.pendingEmbeddingCount(source: source, space: embedder.space))
            while true {
                let batch = try await library.pendingEmbedding(source: source, space: embedder.space, limit: source == .photos ? 8 : 16)
                if batch.isEmpty { break }
                for resource in batch {
                    try checkpoint(reason)
                    try await embed(resource, embedder)
                    didChange = true
                    progress?.done += 1
                }
            }
        }
        return didChange
    }

    private func embed(_ resource: Resource, _ embedder: LocalEmbedder) async throws {
        let vectors: [[Float]]
        if resource.reference.source == .photos {
            guard let asset = PhotoSource.assets([resource.reference.identifier]).first,
                  let image = await PhotoSource.image(asset, side: 512), let data = ImageAnalysis.jpeg(image) else {
                try await library.setBlocked(resource.reference)
                return
            }
            vectors = try await embedder.embed(images: [data])
        } else {
            let texts = try await library.chunkTexts(of: resource.reference)
            var all: [[Float]] = []
            for start in stride(from: 0, to: texts.count, by: 16) {
                try Task.checkCancellation()
                all += try await embedder.embed(
                    documents: texts[start..<min(start + 16, texts.count)].map { (resource.title, $0) })
            }
            vectors = all
        }
        try await library.setVectors(vectors, for: resource.reference, revision: resource.revision, space: embedder.space)
    }

    // MARK: Identical photos

    /// Hashing reads whole originals, so it is done only for photos that could match:
    /// the same size, and the same capture time, edge measurement or nearly the same picture.
    private func findIdenticalPhotos(_ reason: Reason) async throws {
        let photos = try await library.resources(SearchFilter(sources: [.photos]))
        let vectors = if let space = models.embedder()?.space {
            try await library.vectors(source: .photos, space: space)
        } else { [ResourceReference: [Float]]() }
        let candidates = await Task.detached { Self.possibleCopies(photos, vectors: vectors) }.value
        for photo in candidates where photo.contentHash == nil {
            try checkpoint(reason)
            guard let asset = PhotoSource.assets([photo.reference.identifier]).first,
                  let hash = await PhotoSource.contentHash(asset) else { continue }
            try await library.setContentHash(hash, for: photo.reference)
        }
    }

    nonisolated private static func possibleCopies(
        _ photos: [Resource], vectors: [ResourceReference: [Float]]
    ) -> [Resource] {
        var found: [ResourceReference: Resource] = [:]
        let bySize = Dictionary(grouping: photos) { "\($0.details["width"] ?? "")x\($0.details["height"] ?? "")" }
        for group in bySize.values where group.count > 1 {
            for same in Dictionary(grouping: group, by: { $0.created }).values where same.count > 1 {
                for photo in same { found[photo.reference] = photo }
            }
            // Identical pixels measure exactly the same.
            for same in Dictionary(grouping: group.filter { $0.blur != nil }, by: \.blur).values where same.count > 1 {
                for photo in same { found[photo.reference] = photo }
            }
            // Comparing every pair gets slow, so very common sizes rely on capture time.
            guard group.count <= 1_500 else { continue }
            let known = group.compactMap { photo in vectors[photo.reference].map { (photo, $0) } }
            for i in known.indices {
                for j in known.index(after: i)..<known.endIndex where zip(known[i].1, known[j].1).reduce(0, { $0 + $1.0 * $1.1 }) > 0.995 {
                    found[known[i].0.reference] = known[i].0
                    found[known[j].0.reference] = known[j].0
                }
            }
        }
        return Array(found.values)
    }

    func refreshCounts() async {
        counts = (try? await library.counts()) ?? counts
        guard let space = models.embedder()?.space else {
            awaitingEmbedding = 0
            return
        }
        var waiting = 0
        for source in counts.keys { waiting += (try? await library.pendingEmbeddingCount(source: source, space: space)) ?? 0 }
        awaitingEmbedding = waiting
        unreadable = ((try? await library.resources(SearchFilter(sources: [.files]))) ?? [])
            .count { $0.details["problem"] != nil }
    }
}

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
        /// In the background with only seconds to spend.
        case brief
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

    private(set) var progress: Progress? {
        didSet { continued.show(progress) }
    }
    private(set) var counts: [SourceKind: Library.Counts] = [:]
    private(set) var awaitingEmbedding = 0
    private(set) var unreadable = 0
    private(set) var failures: [Failure] = []
    private(set) var lastFinished: Date?
    private(set) var pauseReason: String?
    var isRunning: Bool { task != nil }

    /// Called after a pass that changed something.
    var onFinished: (@MainActor (Bool, Reason) async -> Void)?

    /// Set while the GPU may not be used. What needs it waits for the next pass.
    @ObservationIgnored var isEmbeddingPaused = false
    @ObservationIgnored private var deadline: Date?
    @ObservationIgnored private(set) lazy var continued = ContinuedWork { [weak self] in self?.stop() }

    private let library: Library
    private let models: ModelStore
    private let calendar: CalendarSource
    private var task: Task<Void, Never>?
    /// Asked for while a pass was running or stopping.
    private var next: (reason: Reason, startedByUser: Bool, input: @MainActor () -> Input)?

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

    /// `startedByUser` lets it go on after the user leaves the app.
    func start(_ reason: Reason, startedByUser: Bool, input: @escaping @MainActor () -> Input) {
        guard task == nil else {
            next = (reason, startedByUser || next?.startedByUser == true, input)
            return
        }
        // Several short checks have to fit in what iOS gives, with time left to act on them.
        deadline = reason == .brief ? .now.addingTimeInterval(12) : nil
        continued.begin(startedByUser: startedByUser)
        task = Task {
            await run(reason, input())
            continued.end(finished: !Task.isCancelled)
            progress = nil
            task = nil
            if let next {
                self.next = nil
                start(next.reason, startedByUser: next.startedByUser, input: next.input)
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
            if reason == .requested || reason == .automatic { didChange = try await embed(reason, input.sources) || didChange }
            if input.sources.contains(.photos), reason != .brief { try await findIdenticalPhotos(reason) }
            lastFinished = .now
            try await library.setState(lastFinished, for: "analysis.finished")
        } catch is CancellationError {
        } catch is OutOfTime {
            // The rest waits for the next pass. What was read already counts.
        } catch let pause as Pause {
            pauseReason = pause.message
        } catch {
            failures.append(Failure(source: progress?.source ?? .files, message: error.localizedDescription))
        }
        await refreshCounts()
        await onFinished?(didChange, reason)
    }

    private struct Pause: Error { let message: String }
    private struct OutOfTime: Error {}

    /// Between items: stop if asked, if the iPhone is hot, or to save power (PR-08).
    private func checkpoint(_ reason: Reason) throws {
        try Task.checkCancellation()
        if let deadline, deadline < .now { throw OutOfTime() }
        let process = ProcessInfo.processInfo
        if process.thermalState.rawValue >= ProcessInfo.ThermalState.serious.rawValue {
            throw Pause(message: "Paused because your iPhone is warm.")
        }
        if process.isLowPowerModeEnabled, reason != .requested {
            throw Pause(message: "Paused while Low Power Mode is on.")
        }
    }

    private func show(_ done: Int, _ total: Int) async {
        progress?.done = done
        progress?.total = total
        if done > 0, done.isMultiple(of: 50) { await refreshCounts() }
    }

    private func calendars(_ input: Input) async throws -> Bool {
        progress = Progress(source: .nativeCalendar)
        let calendar = calendar, hidden = input.hiddenCalendars
        let events = await Task.detached { calendar.events(hiding: hidden) }.value
        let byID = Dictionary(events.map { ($0.0.reference.identifier, $0) }, uniquingKeysWith: { first, _ in first })
        return try await IndexPass.run(
            library, source: .nativeCalendar, current: byID.mapValues(\.0.revision),
            checkpoint: { try Task.checkCancellation() }, progress: show, read: { byID[$0] })
    }

    private func photos(_ reason: Reason) async throws -> Bool {
        progress = Progress(source: .photos)
        let current = await Task.detached { PhotoSource.allRevisions() }.value
        var assets: [String: PHAsset] = [:]
        return try await IndexPass.run(
            library, source: .photos, account: PhotoSource.account, current: current,
            // Newest first, so partial results are the useful ones (UX-22).
            order: { changed in
                let sorted = await Task.detached {
                    PhotoSource.assets(changed).sorted { ($0.creationDate ?? .distantPast) > ($1.creationDate ?? .distantPast) }
                }.value
                assets = Dictionary(uniqueKeysWithValues: sorted.map { ($0.localIdentifier, $0) })
                return sorted.map(\.localIdentifier)
            },
            checkpoint: { try checkpoint(reason) }, progress: show,
            read: { identifier in
                guard let asset = assets[identifier] else { return nil }
                return await PhotoSource.analyze(asset)
            })
    }

    private func files(_ reason: Reason, _ folders: [AuthorizedFolder]) async throws -> Bool {
        var didChange = false
        for folder in folders {
            progress = Progress(source: .files)
            do {
                try await FileSource.withAccess(folder) { root in
                    let current = await Task.detached { FileSource.revisions(in: root) }.value
                    let didChangeHere = try await IndexPass.run(
                        library, source: .files, account: folder.id.uuidString, current: current,
                        order: { $0.sorted { current[$0]! > current[$1]! } },
                        checkpoint: { try checkpoint(reason) }, progress: show,
                        read: { path in
                            await FileSource.analyze(path, revision: current[path]!, folder: folder, root: root)
                        })
                    didChange = didChange || didChangeHere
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
                    guard !isEmbeddingPaused else { return didChange }
                    do { try await embed(resource, embedder) } catch RuntimeError.stopped { return didChange }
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

import AIThingCore
import AIThingRuntime
import Foundation
import Observation

/// Keeps the index up to date. Every item is saved as soon as it is done, so work can
/// stop at any point and continue later (PR-07).
@MainActor @Observable
final class Indexer {
    enum Reason {
        /// The user pressed Check Now, which overrides Low Power Mode.
        case requested
        case automatic
        /// While the app is open. Shows nothing unless there is something to read.
        case refresh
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
    private let connectors: [any Connector]
    private var task: Task<Void, Never>?
    /// What is being read, even if nobody has to know.
    @ObservationIgnored private var looking: SourceKind?
    /// Asked for while a pass was running or stopping.
    private var next: (reason: Reason, startedByUser: Bool, sources: @MainActor () -> Set<SourceKind>)?

    /// Failures that were counted since launch.
    private var counted: Set<String> = []

    /// The order of `connectors` is the order of the work.
    init(library: Library, models: ModelStore, connectors: [any Connector]) {
        self.library = library
        self.models = models
        self.connectors = connectors
        Task {
            lastFinished = try? await library.state(Date.self, for: "analysis.finished")
            await refreshCounts()
        }
    }

    /// `startedByUser` lets it go on after the user leaves the app.
    func start(_ reason: Reason, startedByUser: Bool, sources: @escaping @MainActor () -> Set<SourceKind>) {
        guard task == nil else {
            // A quiet look never takes the place of one that does more.
            if reason == .refresh, next != nil { return }
            next = (reason, startedByUser || next?.startedByUser == true, sources)
            return
        }
        // Several short checks have to fit in what iOS gives, with time left to act on them.
        deadline = reason == .brief ? .now.addingTimeInterval(12) : nil
        continued.begin(startedByUser: startedByUser)
        task = Task {
            await run(reason, sources())
            continued.end(finished: !Task.isCancelled)
            progress = nil
            task = nil
            if let next {
                self.next = nil
                start(next.reason, startedByUser: next.startedByUser, sources: next.sources)
            }
        }
    }

    func stop() {
        next = nil
        task?.cancel()
    }

    func waitUntilStopped() async { await task?.value }

    // MARK: One pass

    private func run(_ reason: Reason, _ sources: Set<SourceKind>) async {
        failures = []
        pauseReason = nil
        let start = Date.now
        var didChange = false
        do {
            let used = connectors.filter { sources.contains($0.source) }
            for connector in used {
                looking = connector.source
                if reason != .refresh { progress = Progress(source: connector.source) }
                do { didChange = try await connector.read(pass(reason, connector.source)) || didChange } catch {
                    if error is CancellationError || error is OutOfTime || error is Pause { throw error }
                    // One that can't be read doesn't keep the others from being read.
                    failed(connector.source, error)
                }
            }
            if reason != .background, reason != .brief { didChange = try await embed(reason, used) || didChange }
            if reason != .brief, reason != .refresh || didChange {
                for connector in used { try await connector.finish(pass(reason, connector.source), space: models.embedder()?.space) }
            }
            lastFinished = .now
            try await library.setState(lastFinished, for: "analysis.finished")
        } catch is CancellationError {
        } catch is OutOfTime {
            // The rest waits for the next pass. What was read already counts.
        } catch let pause as Pause {
            pauseReason = pause.message
        } catch {
            failed(progress?.source ?? .files, error)
        }
        await refreshCounts()
        // Quiet looks happen every minute, so they count only if there was something.
        if reason != .refresh || didChange {
            Usage.log(.reading(reason.usage, seconds: Int(Date.now.timeIntervalSince(start)), didChange: didChange, failures: failures.count, isPaused: pauseReason != nil))
        }
        await onFinished?(didChange, reason)
    }

    private func failed(_ source: SourceKind, _ error: any Error) {
        failures.append(Failure(source: source, message: error.localizedDescription))
        // One that lasts would come up every minute.
        if counted.insert("\(source) \(UsageWord(error).text)").inserted { Usage.log(.problem("reading", UsageWord(error))) }
    }

    private func pass(_ reason: Reason, _ source: SourceKind) -> ReadingPass {
        ReadingPass(
            library: library, checkpoint: { [unowned self] in try checkpoint(reason) },
            progress: { [unowned self] in await show($0, $1) },
            problem: { [unowned self] in failures.append(Failure(source: source, message: $0)) })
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
        if progress == nil, total > 0, let looking { progress = Progress(source: looking) }
        progress?.done = done
        progress?.total = total
        if done > 0, done.isMultiple(of: 50) { await refreshCounts() }
    }

    // MARK: Embedding

    private func embed(_ reason: Reason, _ connectors: [any Connector]) async throws -> Bool {
        guard let embedder = models.embedder(.background) else { return false }
        var didChange = false
        for connector in connectors where connector.isEmbedded {
            let source = connector.source
            let total = try await library.pendingEmbeddingCount(source: source, space: embedder.space)
            guard total > 0 else { continue }
            progress = Progress(source: source, isEmbedding: true, total: total)
            while true {
                let batch = try await library.pendingEmbedding(source: source, space: embedder.space, limit: connector.batch)
                if batch.isEmpty { break }
                for resource in batch {
                    try checkpoint(reason)
                    guard !isEmbeddingPaused else { return didChange }
                    do {
                        if let vectors = try await connector.vectors(for: resource, embedder, library) {
                            try await library.setVectors(vectors, for: resource.reference, revision: resource.revision, space: embedder.space)
                        } else { try await library.setBlocked(resource.reference) }
                    } catch RuntimeError.stopped { return didChange }
                    didChange = true
                    progress?.done += 1
                }
            }
        }
        return didChange
    }

    func refreshCounts() async {
        counts = (try? await library.counts()) ?? counts
        guard let space = models.embedder()?.space else {
            awaitingEmbedding = 0
            return
        }
        var waiting = 0
        for source in connectors.filter(\.isEmbedded).map(\.source) { waiting += (try? await library.pendingEmbeddingCount(source: source, space: space)) ?? 0 }
        awaitingEmbedding = waiting
        var problems = 0
        for connector in connectors { problems += (try? await connector.unreadable(library)) ?? 0 }
        unreadable = problems
    }
}

extension Indexer.Reason {
    var usage: UsageWord {
        switch self {
        case .requested: "requested"
        case .automatic: "automatic"
        case .refresh: "refresh"
        case .background: "background"
        case .brief: "brief"
        }
    }
}

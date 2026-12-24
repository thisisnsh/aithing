import AIThingCore
import BackgroundTasks
import UIKit

/// Lets an analysis the user started go on after they leave the app. iOS shows its
/// progress and a way to stop it, and decides how long it may take.
@MainActor
final class ContinuedWork {
    static let id = "com.thisisnsh.aithing.ios.analysis"
    /// Less than this is done before anyone leaves the app.
    static let worthwhile = 60

    /// Some iPhones let an app use the GPU in the background, which embeddings need.
    static var canUseGPU: Bool { BGTaskScheduler.supportedResources.contains(.gpu) && isEntitled }
    private static let isEntitled = Bundle.main.object(forInfoDictionaryKey: "AIThingBackgroundGPU") as? Bool == true

    private var task: BGContinuedProcessingTask?
    private var isAllowed = false
    private var isRequested = false
    private var phase: Indexer.Progress?
    private var phases = 0
    private let onStop: () -> Void

    init(onStop: @escaping () -> Void) { self.onStop = onStop }

    /// Whether iOS has agreed to keep the app running.
    var isGoingOn: Bool { task != nil }
    private(set) var usesGPU = false

    /// `startedByUser` because iOS allows this only for work the user asked for.
    func begin(startedByUser: Bool) {
        isAllowed = startedByUser
        phases = 0
        phase = nil
        // Otherwise the iPhone locks after a moment, and work that needs the GPU stops.
        UIApplication.shared.isIdleTimerDisabled = startedByUser
    }

    func show(_ progress: Indexer.Progress?) {
        guard let progress else { return }
        if phase?.source != progress.source || phase?.isEmbedding != progress.isEmbedding { phases += 1 }
        phase = progress
        if isAllowed, !isRequested, progress.total - progress.done >= Self.worthwhile { request(progress) }
        guard let task else { return }
        // Each part of the work gets a share of what is left, so the bar only moves forward.
        let done = progress.total > 0 ? Double(progress.done) / Double(progress.total) : 0
        let before = 1 - pow(0.5, Double(phases - 1)), share = pow(0.5, Double(phases))
        task.progress.completedUnitCount = max(task.progress.completedUnitCount, Int64(1_000 * (before + share * min(done, 1))))
        task.updateTitle(progress.title, subtitle: progress.total > 0 ? "\(progress.done.formatted()) of \(progress.total.formatted())" : "Looking for changes")
    }

    func end(finished: Bool) {
        UIApplication.shared.isIdleTimerDisabled = false
        isAllowed = false
        isRequested = false
        if finished { task?.progress.completedUnitCount = 1_000 }
        task?.setTaskCompleted(success: finished)
        task = nil
        usesGPU = false
    }

    private func request(_ progress: Indexer.Progress) {
        isRequested = true
        // Each request needs its own name, and iOS ends the app if one is registered twice.
        let id = "\(Self.id).\(UUID().uuidString)"
        BGTaskScheduler.shared.register(forTaskWithIdentifier: id, using: .main) { task in
            nonisolated(unsafe) let task = task
            MainActor.assumeIsolated { [weak self] in
                guard let self, self.isRequested, let task = task as? BGContinuedProcessingTask else { return task.setTaskCompleted(success: true) }
                self.task = task
                task.progress.totalUnitCount = 1_000
                task.expirationHandler = { Task { @MainActor [weak self] in
                    self?.end(finished: false)
                    self?.onStop()
                } }
                self.show(self.phase)
            }
        }
        let request = BGContinuedProcessingTaskRequest(identifier: id, title: progress.title, subtitle: "Starting")
        request.strategy = .fail
        if Self.canUseGPU { request.requiredResources = .gpu }
        do {
            try BGTaskScheduler.shared.submit(request)
            usesGPU = Self.canUseGPU
        } catch {
            // Without it, the analysis stops when the user leaves and goes on when they return.
        }
    }
}

extension Indexer.Progress {
    var title: String { isEmbedding ? "Learning what’s in \(source.name)" : "Reading \(source.name)" }
}

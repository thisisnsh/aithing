import BackgroundTasks
import Foundation
import UIKit

/// Asks iOS for time to look for changes. iOS decides whether and when to give it
/// (PR-06, PR-10). No model runs here, and nothing is sent anywhere (PR-11).
enum BackgroundWork {
    static let id = "com.thisisnsh.aithing.analysis"

    static func register() {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: id, using: .main) { task in
            nonisolated(unsafe) let task = task
            MainActor.assumeIsolated {
                let work = Task {
                    let app = AppModel.shared
                    guard app.settings.analyzesInBackground, let services = app.services, !app.isActive else {
                        task.setTaskCompleted(success: app.isActive)
                        return
                    }
                    schedule(isAllowed: true)
                    services.analyze(.background)
                    await services.indexer.waitUntilStopped()
                    await services.notifyAboutSuggestions()
                    task.setTaskCompleted(success: !Task.isCancelled)
                }
                task.expirationHandler = {
                    Task { @MainActor in
                        AppModel.shared.services?.indexer.stop()
                        work.cancel()
                    }
                }
            }
        }
    }

    static func schedule(isAllowed: Bool) {
        guard isAllowed else {
            BGTaskScheduler.shared.cancelAllTaskRequests()
            return
        }
        let request = BGProcessingTaskRequest(identifier: id)
        request.earliestBeginDate = .now.addingTimeInterval(4 * 3_600)
        request.requiresExternalPower = true
        try? BGTaskScheduler.shared.submit(request)
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        BackgroundWork.register()
        return true
    }

    func application(
        _ application: UIApplication, handleEventsForBackgroundURLSession identifier: String,
        completionHandler: @escaping () -> Void
    ) {
        nonisolated(unsafe) let completion = completionHandler
        ModelTransfers.backgroundCompletion.withLock { $0 = { completion() } }
    }

    func applicationDidReceiveMemoryWarning(_ application: UIApplication) {
        Task { await AppModel.shared.services?.models.runtime.unload() }
    }
}

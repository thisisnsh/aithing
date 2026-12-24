import BackgroundTasks
import Foundation
import UIKit
import UserNotifications

/// Asks iOS for time to look for changes. iOS decides whether and when to give it
/// (PR-06, PR-10). No model runs here, and nothing of the user's is sent
/// anywhere (PR-11). Accounts they let it watch are read, and Apple Weather is asked if they set
/// where they go.
enum BackgroundWork {
    /// Minutes, while charging and not in use.
    static let id = "com.thisisnsh.aithing.analysis"
    /// A few seconds, some times a day. More often for apps that are used often.
    static let refreshID = "com.thisisnsh.aithing.refresh"

    static func register() {
        register(id, .background)
        register(refreshID, .brief)
    }

    private static func register(_ id: String, _ reason: Indexer.Reason) {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: id, using: .main) { task in
            nonisolated(unsafe) let task = task
            MainActor.assumeIsolated {
                let work = Task {
                    let app = AppModel.shared
                    schedule(isAllowed: app.settings.analyzesInBackground)
                    guard app.settings.analyzesInBackground, let services = app.services, !app.isActive else {
                        task.setTaskCompleted(success: app.isActive)
                        return
                    }
                    services.analyze(reason)
                    await services.indexer.waitUntilStopped()
                    await services.planNotifications()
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
        let scheduler = BGTaskScheduler.shared
        guard isAllowed else { return scheduler.cancelAllTaskRequests() }
        let processing = BGProcessingTaskRequest(identifier: id)
        processing.earliestBeginDate = .now.addingTimeInterval(4 * 3_600)
        processing.requiresExternalPower = true
        let refresh = BGAppRefreshTaskRequest(identifier: refreshID)
        refresh.earliestBeginDate = .now.addingTimeInterval(3_600)
        for request in [processing, refresh] { try? scheduler.submit(request) }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(
        _ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        BackgroundWork.register()
        UNUserNotificationCenter.current().delegate = self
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

    /// The user tapped a notification.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let target = Notifications.target(of: response.notification)
        await MainActor.run {
            Usage.log(.notification("opened"))
            AppModel.shared.destination = target
        }
    }
}

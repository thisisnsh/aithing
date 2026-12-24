import AIThingCore
import Foundation
import UserNotifications

/// Hands notices to iOS. When and what is decided in `Notices`.
enum Notifications {
    private static let planned = "planned."

    static func add(_ notice: Notice, isPlanned: Bool = false) async {
        let content = UNMutableNotificationContent()
        content.title = notice.title
        content.body = notice.body
        content.sound = .default
        if let target = try? JSONEncoder().encode(notice.target) { content.userInfo = ["target": target] }
        let trigger = notice.date.map {
            UNCalendarNotificationTrigger(dateMatching: Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: $0), repeats: false)
        }
        await Usage.log(.notification(isPlanned ? "planned" : "sent"))
        try? await UNUserNotificationCenter.current().add(
            UNNotificationRequest(identifier: (isPlanned ? planned : "") + UUID().uuidString, content: content, trigger: trigger))
    }

    /// Ones that were planned but not shown yet, so that they can be planned again.
    static func removePlanned() async {
        let center = UNUserNotificationCenter.current()
        let waiting = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(planned) }
        center.removePendingNotificationRequests(withIdentifiers: waiting)
    }

    static func target(of notification: UNNotification) -> Notice.Target {
        (notification.request.content.userInfo["target"] as? Data)
            .flatMap { try? JSONDecoder().decode(Notice.Target.self, from: $0) } ?? .home
    }
}

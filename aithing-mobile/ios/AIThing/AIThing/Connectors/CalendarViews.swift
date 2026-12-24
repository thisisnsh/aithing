import AIThingCore
import EventKit
import EventKitUI
import SwiftUI

extension CalendarsConnector {
    /// The system's view brings its own bar.
    var hasOwnFrame: Bool { true }
    func original(_ item: Resource, close: @escaping () -> Void) -> AnyView? {
        calendar.event(item.reference.identifier).map { EventOriginal(event: $0, done: close).erased }
    }
    var options: AnyView? { CalendarsGroup(calendars: calendar.calendars()).erased }
}

/// Which calendars or lists are read.
struct CalendarsGroup: View {
    @Environment(AppModel.self) private var model
    var title: LocalizedStringKey = "Calendars"
    var empty: LocalizedStringKey = "There are no calendars on this iPhone."
    var note: LocalizedStringKey = "Calendars you turn off aren’t read."
    let calendars: [CalendarSource.Listed]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            GroupTitle(title)
            if calendars.isEmpty { Text(empty).font(.subheadline).foregroundStyle(.secondaryText) } else {
                CardGroup {
                    ForEach(calendars) { calendar in
                        SwitchRow(title: calendar.name, detail: calendar.account.isEmpty ? nil : calendar.account, isOn: Binding(
                            get: { !model.settings.hiddenCalendars.contains(calendar.id) }, set: { model.setHidden(!$0, calendar: calendar.id) }))
                    }
                }
                Note(note)
            }
        }
    }
}

struct EventOriginal: UIViewControllerRepresentable {
    let event: EKEvent
    let done: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(done: done) }

    func makeUIViewController(context: Context) -> UINavigationController {
        let controller = EKEventViewController()
        controller.event = event
        controller.allowsEditing = true
        controller.delegate = context.coordinator
        return UINavigationController(rootViewController: controller)
    }

    func updateUIViewController(_ controller: UINavigationController, context: Context) {}

    final class Coordinator: NSObject, EKEventViewDelegate {
        let done: () -> Void
        init(done: @escaping () -> Void) { self.done = done }
        func eventViewController(_ controller: EKEventViewController, didCompleteWith action: EKEventViewAction) { done() }
    }
}

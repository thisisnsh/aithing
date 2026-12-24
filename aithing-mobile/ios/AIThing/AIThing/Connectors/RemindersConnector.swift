import AIThingCore
import EventKit
import SwiftUI

/// The open reminders on this iPhone.
struct RemindersConnector: Connector {
    let source = SourceKind.reminders
    let calendar: CalendarSource
    /// Lists the user left out.
    let hidden: @MainActor () -> Set<String>

    func authorization() -> SourceAuthorization {
        switch EKEventStore.authorizationStatus(for: .reminder) {
        case .notDetermined: .notRequested
        case .fullAccess: .granted
        case .writeOnly: .insufficient
        case .restricted: .restricted
        case .denied: .denied
        @unknown default: .denied
        }
    }

    func request() async -> SourceAuthorization {
        await calendar.requestReminders()
        return authorization()
    }

    func observe(_ changed: @escaping @Sendable () -> Void) -> AnyObject? { calendar.observe(changed) }

    func read(_ pass: ReadingPass) async throws -> Bool {
        guard let reminders = await calendar.openReminders(hiding: hidden()) else { throw Problem.unreachable }
        let items = Dictionary(reminders.map { ($0.id, $0.item) }, uniquingKeysWith: { first, _ in first })
        return try await IndexPass.run(
            pass.library, source: .reminders, current: items.mapValues(\.0.revision),
            checkpoint: { try Task.checkCancellation() }, progress: pass.progress, read: { items[$0] })
    }

    func existing(_ items: [ResourceReference]) -> [ResourceReference] { items.filter { calendar.reminder($0.identifier) != nil } }

    func original(_ item: Resource, close: @escaping () -> Void) -> AnyView? {
        calendar.reminder(item.reference.identifier).map { _ in AccountItem(item: item).erased }
    }

    var options: AnyView? { CalendarsGroup(title: "Lists", empty: "There are no lists on this iPhone.", note: "Lists you turn off aren’t read.", calendars: calendar.lists()).erased }

    // MARK: Changing

    func describe(_ draft: ActionDraft) async throws -> ChangeDescription {
        guard draft.call.tool == .checkReminder else { throw ActionRefusal.invalid(.unknownTool(draft.call.tool)) }
        guard let reminder = calendar.reminder(draft.call.arguments.string("reminder")) else { throw Problem.missing }
        guard reminder.calendar.allowsContentModifications else { throw Problem.readOnly }
        let isDone = draft.call.arguments["done"] == .boolean(true), title = reminder.title ?? "Reminder"
        guard reminder.isCompleted != isDone else { throw isDone ? Problem.alreadyDone : Problem.alreadyOpen }
        let effect = !isDone ? "Open “\(title)” again in Reminders."
            : "Check off “\(title)” in Reminders."
                + (reminder.hasRecurrenceRules ? " It repeats, so the next one comes up, and AI Thing can’t undo this." : "")
        return ChangeDescription(
            call: draft.call, targets: draft.targets.map(\.identifier), effect: effect, revision: "\(Int(reminder.lastModifiedDate?.timeIntervalSince1970 ?? 0))")
    }

    func perform(_ proposal: ActionProposal, _ library: Library) async throws -> ActionRunner.Outcome {
        guard proposal.call.tool == .checkReminder else { throw ActionRefusal.invalid(.unknownTool(proposal.call.tool)) }
        let id = proposal.call.arguments.string("reminder"), isDone = proposal.call.arguments["done"] == .boolean(true)
        guard let reminder = calendar.reminder(id) else { throw Problem.missing }
        let title = reminder.title ?? "Reminder", repeats = reminder.hasRecurrenceRules
        try calendar.set(reminder, isDone: isDone)
        // Read back instead of assuming that it worked (XT-06). One that repeats is open again
        // with its next date.
        guard repeats || calendar.reminder(id)?.isCompleted == isDone else { throw Problem.readOnly }
        return .init(
            message: isDone ? "Checked off “\(title)”." : "Opened “\(title)” again.", outcome: .succeeded,
            undo: isDone && !repeats ? .check(ResourceReference(source: .reminders, identifier: id), isDone: false) : nil)
    }

    enum Problem: Error, LocalizedError {
        case unreachable, missing, readOnly, alreadyDone, alreadyOpen
        var errorDescription: String? {
            switch self {
            case .unreachable: "Your reminders can’t be reached right now."
            case .missing: "This reminder isn’t there anymore."
            case .readOnly: "This list can’t be changed."
            case .alreadyDone: "This reminder is already checked off."
            case .alreadyOpen: "This reminder is already open."
            }
        }
    }
}

extension CalendarSource {
    func lists() -> [Listed] { listed(.reminder) }

    /// Nil if they couldn't be read, which isn't the same as having none.
    func openReminders(hiding hidden: Set<String>) async -> [Reminder]? {
        let lists = store.calendars(for: .reminder).filter { !hidden.contains($0.calendarIdentifier) }
        guard !lists.isEmpty else { return [] }
        let predicate = store.predicateForIncompleteReminders(withDueDateStarting: nil, ending: nil, calendars: lists)
        return await withCheckedContinuation { done in
            // Called on another thread, where only plain values may leave.
            store.fetchReminders(matching: predicate) { found in done.resume(returning: found?.map(Self.plain)) }
        }
    }

    private static func plain(_ reminder: EKReminder) -> Reminder {
        let due = reminder.dueDateComponents
        return Reminder(
            id: reminder.calendarItemIdentifier, title: reminder.title ?? "", list: reminder.calendar?.title ?? "", notes: reminder.notes ?? "",
            due: due.flatMap { ($0.calendar ?? .current).date(from: $0) }, hasTime: due?.hour != nil, repeats: reminder.hasRecurrenceRules,
            isReadOnly: reminder.calendar?.allowsContentModifications == false, created: reminder.creationDate, modified: reminder.lastModifiedDate)
    }

    func reminder(_ identifier: String) -> EKReminder? { store.calendarItem(withIdentifier: identifier) as? EKReminder }

    func set(_ reminder: EKReminder, isDone: Bool) throws {
        reminder.isCompleted = isDone
        do { try store.save(reminder, commit: true) } catch {
            store.reset()
            throw error
        }
    }
}

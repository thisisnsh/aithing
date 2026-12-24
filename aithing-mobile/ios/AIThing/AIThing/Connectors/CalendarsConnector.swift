import AIThingCore
import EventKit
import Foundation

/// The calendars on this iPhone.
struct CalendarsConnector: Connector {
    let source = SourceKind.nativeCalendar
    let calendar: CalendarSource
    /// Calendars the user left out.
    let hidden: @MainActor () -> Set<String>

    func authorization() -> SourceAuthorization {
        switch EKEventStore.authorizationStatus(for: .event) {
        case .notDetermined: .notRequested
        case .fullAccess: .granted
        case .writeOnly: .insufficient
        case .restricted: .restricted
        case .denied: .denied
        @unknown default: .denied
        }
    }

    func request() async -> SourceAuthorization {
        // An error and a refusal look the same to the user, and the status read afterwards
        // is accurate for both.
        await calendar.requestAccess()
        return authorization()
    }

    func observe(_ changed: @escaping @Sendable () -> Void) -> AnyObject? { calendar.observe(changed) }

    func read(_ pass: ReadingPass) async throws -> Bool {
        let calendar = calendar, hidden = hidden()
        let events = await Task.detached { calendar.events(hiding: hidden) }.value
        let byID = Dictionary(events.map { ($0.0.reference.identifier, $0) }, uniquingKeysWith: { first, _ in first })
        return try await IndexPass.run(
            pass.library, source: .nativeCalendar, current: byID.mapValues(\.0.revision),
            // Quick, and allowed even while longer work waits.
            checkpoint: { try Task.checkCancellation() }, progress: pass.progress, read: { byID[$0] })
    }

    // MARK: Changing

    func describe(_ draft: ActionDraft) async throws -> ChangeDescription {
        let arguments = draft.call.arguments
        let effect: String, revision: String
        switch draft.call.tool {
        case .createEvent:
            let start = try arguments.date("start"), end = try arguments.date("end")
            guard !calendar.exists(title: arguments.string("title"), start: start) else { throw ActionRunner.Problem.eventExists }
            let when = arguments["allDay"] == .boolean(true)
                ? start.formatted(date: .complete, time: .omitted)
                    + (Calendar.current.isDate(start, inSameDayAs: end) ? "" : " to " + end.formatted(date: .complete, time: .omitted)) + ", all day"
                : start.formatted(date: .complete, time: .shortened)
            effect = "Add “\(arguments.string("title"))” on \(when) to the calendar “\(calendar.defaultCalendarName ?? "Default")”."
            revision = calendar.defaultCalendarName ?? ""
        case .updateEvent:
            guard let event = calendar.event(arguments.string("event")) else { throw ActionRunner.Problem.eventMissing }
            guard event.calendar.allowsContentModifications else { throw ActionRunner.Problem.readOnly }
            let from = event.startDate.formatted(date: .abbreviated, time: .shortened)
            let start = try arguments.date("start"), end = try arguments.date("end")
            let to = start.formatted(date: .abbreviated, time: .shortened)
            guard start != event.startDate || end != event.endDate else { throw ActionRunner.Problem.sameTime }
            let span = EventSpan(rawValue: arguments.string("span")) ?? .this
            guard span == .this || calendar.first(of: event, movingTo: start) != nil else { throw ActionRunner.Problem.seriesDay }
            effect = "Move “\(event.title ?? "Event")” from \(from) to \(to)."
                + (event.hasRecurrenceRules ? " " + span.effect : "")
                + (event.hasAttendees ? " Your calendar may notify the other people invited." : "")
            revision = "\(Int(event.lastModifiedDate?.timeIntervalSince1970 ?? 0))"
        case .removeEvent:
            // Found by its time, and only with the name it was added with.
            guard let event = calendar.event(arguments.string("event")), event.title == arguments.string("title") else { throw ActionRunner.Problem.eventMissing }
            guard event.calendar.allowsContentModifications else { throw ActionRunner.Problem.readOnly }
            effect = "Remove “\(event.title ?? "Event")” from your calendar."
            revision = "\(Int(event.lastModifiedDate?.timeIntervalSince1970 ?? 0))"
        default: throw ActionRefusal.invalid(.unknownTool(draft.call.tool))
        }
        return ChangeDescription(call: draft.call, targets: draft.targets.map(\.identifier), effect: effect, revision: revision)
    }

    func perform(_ proposal: ActionProposal, _ library: Library) async throws -> ActionRunner.Outcome {
        let arguments = proposal.call.arguments
        switch proposal.call.tool {
        case .createEvent:
            let notes = arguments.string("notes")
            let id = try calendar.create(
                title: arguments.string("title"), start: try arguments.date("start"), end: try arguments.date("end"),
                isAllDay: arguments["allDay"] == .boolean(true), notes: notes.isEmpty ? nil : notes)
            guard let event = calendar.event(id) else { throw ActionRunner.Problem.eventMissing }
            return .init(
                message: "Added “\(arguments.string("title"))” to your calendar.", outcome: .succeeded,
                undo: .removeEvent(
                    ResourceReference(source: .nativeCalendar, account: event.calendar.calendarIdentifier, identifier: id), title: arguments.string("title")))
        case .removeEvent:
            guard let event = calendar.event(arguments.string("event")) else { throw ActionRunner.Problem.eventMissing }
            let title = event.title ?? "Event"
            try calendar.remove(event)
            guard calendar.event(arguments.string("event")) == nil else { throw ActionRunner.Problem.readOnly }
            return .init(message: "Removed “\(title)” from your calendar.", outcome: .succeeded)
        case .updateEvent:
            guard let event = calendar.event(arguments.string("event")) else { throw ActionRunner.Problem.eventMissing }
            let (oldStart, oldEnd, title) = (event.startDate!, event.endDate!, event.title ?? "Event")
            let account = event.calendar.calendarIdentifier
            let span = EventSpan(rawValue: arguments.string("span"))
            let newID = try calendar.reschedule(
                event, start: try arguments.date("start"), end: try arguments.date("end"), span: span ?? .this)
            // Read back instead of assuming that it worked (XT-06).
            guard calendar.event(newID) != nil else { throw ActionRunner.Problem.eventMissing }
            return .init(
                message: "Moved “\(title)”.", outcome: .succeeded,
                undo: .moveEvent(
                    ResourceReference(source: .nativeCalendar, account: account, identifier: newID), start: oldStart, end: oldEnd, span: span))
        default: throw ActionRefusal.invalid(.unknownTool(proposal.call.tool))
        }
    }
}

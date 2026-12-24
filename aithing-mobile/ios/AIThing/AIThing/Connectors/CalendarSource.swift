import AIThingCore
import EventKit
import Foundation

/// Reads and changes events on this iPhone's calendars.
final class CalendarSource: @unchecked Sendable {
    // EKEventStore is safe to use from any thread.
    private let store = EKEventStore()

    struct Listed: Identifiable, Hashable, Sendable {
        let id: String
        let name: String
        let account: String
        let isWritable: Bool
    }

    /// Shows the system prompt if it hasn't been answered yet.
    func requestAccess() async { _ = try? await store.requestFullAccessToEvents() }

    func calendars() -> [Listed] {
        store.calendars(for: .event).map {
            Listed(id: $0.calendarIdentifier, name: $0.title, account: $0.source?.title ?? "", isWritable: $0.allowsContentModifications)
        }.sorted { ($0.account, $0.name) < ($1.account, $1.name) }
    }

    /// A year either way. Each occurrence of a recurring event is its own item.
    func events(hiding hidden: Set<String>, now: Date = .now) -> [(Resource, [IndexedChunk])] {
        let calendars = store.calendars(for: .event).filter { !hidden.contains($0.calendarIdentifier) }
        guard !calendars.isEmpty else { return [] }
        let year = 365.0 * 86_400
        let predicate = store.predicateForEvents(withStart: now - year, end: now + year, calendars: calendars)
        return store.events(matching: predicate).compactMap(Self.item)
    }

    private static func item(_ event: EKEvent) -> (Resource, [IndexedChunk])? {
        guard let id = event.eventIdentifier, let start = event.startDate, let end = event.endDate else { return nil }
        var details = ["calendar": event.calendar?.title ?? ""]
        details["location"] = event.location
        details["externalID"] = event.calendarItemExternalIdentifier
        if event.calendar?.allowsContentModifications == false { details["fixed"] = "true" }
        if event.isAllDay { details["allDay"] = "true" }
        if event.availability == .free { details["free"] = "true" }
        if event.status == .canceled { details["canceled"] = "true" }
        if event.hasRecurrenceRules { details["recurring"] = "true" }
        if event.attendees?.contains(where: { $0.isCurrentUser && $0.participantStatus == .declined }) == true {
            details["declined"] = "true"
        }
        let people = event.attendees?.compactMap(\.name).joined(separator: ", ") ?? ""
        let guests = event.attendees?.filter { !$0.isCurrentUser && $0.participantType == .person }.compactMap(\.name) ?? []
        if !guests.isEmpty, guests.count <= Library.mostGuests { details["people"] = guests.joined(separator: "\n") }
        var invited = event.attendees?.filter { !$0.isCurrentUser && $0.participantType == .person } ?? []
        if let organizer = event.organizer, !organizer.isCurrentUser, !invited.contains(where: { $0.url == organizer.url }) { invited.append(organizer) }
        details["guests"] = Guest.encode(invited.map { person in
            // The address is in the link that writes to them. Some calendars leave it out.
            let isMail = person.url.scheme?.lowercased() == "mailto"
            let email = isMail ? String(person.url.absoluteString.dropFirst("mailto:".count)).removingPercentEncoding ?? "" : ""
            return Guest(name: person.name ?? "", email: email, hasDeclined: person.participantStatus == .declined)
        })
        let text = [event.title, event.location, people, event.notes].compactMap(\.self).filter { !$0.isEmpty }
            .joined(separator: "\n")
        let modified = Int(event.lastModifiedDate?.timeIntervalSince1970 ?? 0)
        return (
            Resource(
                reference: ResourceReference(
                    source: .nativeCalendar, account: event.calendar?.calendarIdentifier ?? "",
                    identifier: "\(id)|\(Int(start.timeIntervalSince1970))"),
                // The number changes when more is read from an event, so that all are read again.
                revision: "4-\(modified)-\(Int(end.timeIntervalSince1970))-\(details["declined"] ?? "")\(details["canceled"] ?? "")",
                kind: .event, title: event.title ?? "Event", created: start, modified: event.lastModifiedDate, ends: end,
                details: details),
            [IndexedChunk(text: String(text.prefix(4_000)))])
    }

    func event(_ identifier: String) -> EKEvent? {
        let parts = identifier.split(separator: "|")
        guard parts.count == 2, let time = Double(parts[1]) else { return nil }
        let start = Date(timeIntervalSince1970: time)
        // Looking up a recurring event by ID returns its first occurrence.
        let predicate = store.predicateForEvents(withStart: start - 1, end: start + 86_400, calendars: nil)
        return store.events(matching: predicate).first {
            $0.eventIdentifier == String(parts[0]) && Int($0.startDate.timeIntervalSince1970) == Int(time)
        }
    }

    var defaultCalendarName: String? { store.defaultCalendarForNewEvents?.title }

    func remove(_ event: EKEvent) throws { try store.remove(event, span: .thisEvent, commit: true) }

    func exists(title: String, start: Date) -> Bool {
        let predicate = store.predicateForEvents(withStart: start - 60, end: start + 60, calendars: nil)
        return store.events(matching: predicate).contains {
            $0.title == title && abs($0.startDate.timeIntervalSince(start)) < 60
        }
    }

    func create(title: String, start: Date, end: Date, isAllDay: Bool, notes: String?) throws -> String {
        let event = EKEvent(eventStore: store)
        event.title = title
        event.startDate = start
        event.endDate = end
        event.isAllDay = isAllDay
        event.notes = notes
        event.calendar = store.defaultCalendarForNewEvents
        try store.save(event, span: .thisEvent, commit: true)
        return "\(event.eventIdentifier ?? "")|\(Int(start.timeIntervalSince1970))"
    }

    /// What moving a whole series does to its first occurrence, which stands for all of them.
    /// Nil if the day would change.
    func first(of event: EKEvent, movingTo start: Date) -> (event: EKEvent, start: Date)? {
        guard let first = store.event(withIdentifier: event.eventIdentifier),
              let moved = EventSpan.start(of: first.startDate, moving: event.startDate, to: start, timeZone: event.timeZone) else { return nil }
        return (first, moved)
    }

    /// Returns the identifier of the occurrence that moved.
    func reschedule(_ event: EKEvent, start: Date, end: Date, span: EventSpan) throws -> String {
        let length = end.timeIntervalSince(start)
        var changed = event, moved = start
        if span == .all, let first = first(of: event, movingTo: start) { (changed, moved) = (first.event, first.start) }
        changed.startDate = moved
        changed.endDate = moved.addingTimeInterval(length)
        try store.save(changed, span: span == .this ? .thisEvent : .futureEvents, commit: true)
        return "\(changed.eventIdentifier ?? "")|\(Int(start.timeIntervalSince1970))"
    }

    func isRepeating(_ identifier: String) -> Bool { event(identifier)?.hasRecurrenceRules ?? false }
}

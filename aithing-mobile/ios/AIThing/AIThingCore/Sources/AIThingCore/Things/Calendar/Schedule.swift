import Foundation

/// Calendar reasoning on absolute times, so time zones can't cause false overlaps.
/// Events are indexed resources, one per occurrence of a recurring event.
public enum Schedule {
    public static func isAllDay(_ event: Resource) -> Bool { event.details["allDay"] == "true" }

    /// The same meeting often arrives through two calendars. Only an identical
    /// external ID, or an identical title and time, counts as the same (CA-11).
    public static func deduplicated(_ events: [Resource]) -> [Resource] {
        var seen: Set<String> = []
        return events.filter { event in
            let time = "\(event.created?.timeIntervalSince1970 ?? 0)|\(event.ends?.timeIntervalSince1970 ?? 0)"
            var keys = ["title|\(event.title.lowercased())|\(time)"]
            if let external = event.details["externalID"], !external.isEmpty { keys.append("id|\(external)|\(time)") }
            defer { seen.formUnion(keys) }
            return seen.isDisjoint(with: keys)
        }
    }

    public struct Conflict: Equatable, Sendable {
        public let first: Resource
        public let second: Resource
    }

    /// Overlapping timed events. All-day, declined, canceled and free time don't conflict.
    public static func conflicts(_ events: [Resource]) -> [Conflict] {
        let timed = deduplicated(events)
            .filter { !isAllDay($0) && $0.details["free"] != "true" && $0.details["declined"] != "true"
                && $0.details["canceled"] != "true" && $0.created != nil && $0.ends != nil }
            .sorted { $0.created! < $1.created! }
        var found: [Conflict] = []
        for (index, event) in timed.enumerated() {
            for other in timed[(index + 1)...] {
                guard other.created! < event.ends! else { break }
                found.append(Conflict(first: event, second: other))
            }
        }
        return found
    }

    public static func conflictSuggestions(_ events: [Resource]) -> [Suggestion] {
        conflicts(events).map { conflict in
            let time = conflict.second.created!.formatted(date: .abbreviated, time: .shortened)
            return Suggestion(
                key: "conflict|" + [conflict.first, conflict.second].map(\.reference.identifier).sorted().joined(separator: ","),
                kind: .conflict, title: "“\(conflict.first.title)” overlaps “\(conflict.second.title)”",
                reason: "Both are on your calendar at \(time).", confidence: .certain,
                evidence: [conflict.first.reference, conflict.second.reference], due: conflict.second.created)
        }
    }

    /// Only timed events on calendars of this iPhone that the user may change.
    public static func canMove(_ event: Resource) -> Bool {
        event.reference.source == .nativeCalendar && !isAllDay(event) && event.details["fixed"] != "true" && event.created != nil && event.ends != nil
    }

    /// Minutes that two events have in common.
    static func shared(_ first: Resource, _ second: Resource) -> Int {
        guard let a = first.created, let b = first.ends, let c = second.created, let d = second.ends else { return 0 }
        return max(0, Int(min(b, d).timeIntervalSince(max(a, c)) / 60))
    }

    /// "30 minutes", "2 hours" or "1 hour 15 minutes".
    static func length(_ minutes: Int) -> String {
        let hours = minutes / 60, rest = minutes % 60
        let parts = [hours == 0 ? nil : hours == 1 ? "1 hour" : "\(hours) hours", rest == 0 ? nil : rest == 1 ? "1 minute" : "\(rest) minutes"]
        return parts.compactMap(\.self).joined(separator: " ")
    }

    private static func isBusy(_ event: Resource) -> Bool {
        !isAllDay(event) && !["free", "declined", "canceled"].contains { event.details[$0] == "true" } && event.created != nil && event.ends != nil
    }

    public struct FreeTime: Hashable, Sendable {
        public let start: Date
        public let end: Date
        /// What ends right before it.
        public let after: String?

        /// "3:00 to 4:00 PM" on the day the event is on, "Tuesday at 2:00 PM" on another.
        public func title(for event: Resource, now: Date = .now, calendar: Calendar = .current) -> String {
            if let day = event.created, calendar.isDate(day, inSameDayAs: start) { return Schedule.hours(start, end) }
            let day = OfferContext(now: now).day(start, calendar: calendar)
            return "\(day.prefix(1).uppercased() + day.dropFirst()) at \(start.formatted(date: .omitted, time: .shortened))"
        }
    }

    /// "1:30 to 2:30 PM"
    public static func hours(_ start: Date, _ end: Date) -> String {
        (start..<max(start, end)).formatted(date: .omitted, time: .shortened)
            .replacingOccurrences(of: "\\s*–\\s*", with: " to ", options: .regularExpression)
    }

    /// How far ahead `freeTimes` looks.
    public static let daysAhead = 7

    /// Up to three other times at which an event of the same length fits: the closest one on
    /// its own day, and on the days after. `events` has to hold everything on all calendars
    /// of those days.
    public static func freeTimes(
        for event: Resource, among events: [Resource], now: Date = .now, limit: Int = 3, calendar: Calendar = .current
    ) -> [FreeTime] {
        guard let start = event.created, let end = event.ends, end > start else { return [] }
        let length = end.timeIntervalSince(start)
        let busy = events.filter { isBusy($0) && $0.reference != event.reference }
        var found: [FreeTime] = []
        for offset in 0...daysAhead where found.count < limit {
            guard let wanted = calendar.date(byAdding: .day, value: offset, to: start),
                  // What is during the week stays there.
                  calendar.isDateInWeekend(start) || !calendar.isDateInWeekend(wanted),
                  let opening = calendar.date(bySettingHour: 8, minute: 0, second: 0, of: wanted),
                  let closing = calendar.date(bySettingHour: 20, minute: 0, second: 0, of: wanted) else { continue }
            // Whole and half hours, the same time as now, and right after something else ends.
            var starts = stride(from: 0, to: closing.timeIntervalSince(opening), by: 1_800).map(opening.addingTimeInterval) + [wanted]
            starts += busy.map { $0.ends! }.filter { calendar.component(.minute, from: $0) % 5 == 0 }
            let best = starts.filter { from in
                let to = from.addingTimeInterval(length)
                return from != start && from > now && from >= opening && to <= closing && !busy.contains { $0.created! < to && $0.ends! > from }
            }.min { (abs($0.timeIntervalSince(wanted)), $1) < (abs($1.timeIntervalSince(wanted)), $0) }
            guard let best else { continue }
            found.append(FreeTime(start: best, end: best.addingTimeInterval(length), after: busy.first { $0.ends == best }?.title))
        }
        return found
    }

    /// Whether an event on that day has a word in common with a text.
    static func mentions(_ text: String, on day: Date, in events: [Resource]) -> Bool {
        let words = Set(Library.keywords(text))
        return events.contains { event in
            event.created.map { Calendar.current.isDate($0, inSameDayAs: day) } == true && !words.isDisjoint(with: Library.keywords(event.title))
        }
    }

    /// Multi-day events, or ones that mention travel.
    public static func isTrip(_ event: Resource) -> Bool {
        guard let start = event.created, let end = event.ends else { return false }
        if end.timeIntervalSince(start) >= 2 * 86_400 - 60 { return true }
        let words = Set(event.title.lowercased().components(separatedBy: CharacterSet.alphanumerics.inverted))
        return !words.isDisjoint(with: ["flight", "trip", "travel", "hotel", "vacation", "holiday", "airport"])
    }
}

/// What Home shows about today and the days ahead (CA-08).
public struct Briefing: Sendable {
    public struct Preparation: Identifiable, Sendable {
        public let event: Resource
        public let related: [SearchHit]
        public var id: ResourceReference { event.reference }
    }

    public let today: [Resource]
    public let preparations: [Preparation]
    public let conflicts: Int
    /// Sources that are on but can't be read, so the user knows what's missing.
    public let unavailable: [SourceKind]
}

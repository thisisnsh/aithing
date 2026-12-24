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

import Foundation

/// The days ahead, each with its events, for a page that reads from top to bottom.
public struct Agenda: Equatable, Sendable {
    public struct Day: Identifiable, Equatable, Sendable {
        public let date: Date
        public let events: [Resource]
        public var id: Date { date }
    }

    public static let daysAhead = 14
    public let days: [Day]

    /// Something that is going on already is listed under today. The same event in two
    /// calendars appears once.
    public init(_ events: [Resource], now: Date = .now, calendar: Calendar = .current) {
        let today = calendar.startOfDay(for: now)
        let end = calendar.date(byAdding: .day, value: Self.daysAhead, to: today)!
        let shown = Schedule.deduplicated(events).filter { event in
            guard let start = event.created, start < end, event.details["canceled"] != "true", event.details["declined"] != "true" else { return false }
            return start >= now || (event.ends ?? start) > now
        }
        days = Dictionary(grouping: shown) { max(today, calendar.startOfDay(for: $0.created!)) }.map { date, events in
            Day(date: date, events: events.sorted { ($0.created!, $0.title) < ($1.created!, $1.title) })
        }.sorted { $0.date < $1.date }
    }

    public var references: Set<ResourceReference> { Set(days.flatMap(\.events).map(\.reference)) }
}

/// Blocks next to each other on a timeline, so that none covers another.
public struct Timeline: Equatable, Sendable {
    public struct Block: Identifiable, Equatable, Sendable {
        public let event: Resource
        public let column: Int
        public let columns: Int
        public var id: ResourceReference { event.reference }
    }

    /// Whole hours.
    public let start: Date
    public let end: Date
    public let blocks: [Block]

    public var hours: Int { Int((end.timeIntervalSince(start) / 3_600).rounded()) }

    /// What is around `period`, and longer if something that touches it is. `longest` keeps an event of many hours from filling several screens.
    public init(_ events: [Resource], around period: Range<Date>, longest: Int = 9, calendar: Calendar = .current) {
        func hour(_ date: Date) -> Date { calendar.dateInterval(of: .hour, for: date)?.start ?? date }
        let timed = events.filter { !Schedule.isAllDay($0) && $0.created != nil && ($0.ends ?? .distantPast) > $0.created! }
            .sorted { ($0.created!, $1.ends!) < ($1.created!, $0.ends!) }
        let near = timed.filter { $0.created! < period.upperBound && $0.ends! > period.lowerBound }
        let first = min(period.lowerBound, near.map { $0.created! }.min() ?? period.lowerBound)
        let last = max(period.upperBound, near.map { $0.ends! }.max() ?? period.upperBound)
        let from = max(hour(first.addingTimeInterval(-1_800)), hour(period.lowerBound).addingTimeInterval(-2 * 3_600))
        var to = hour(last.addingTimeInterval(3_599))
        to = min(max(to, from.addingTimeInterval(3 * 3_600)), max(from.addingTimeInterval(Double(longest) * 3_600), hour(period.upperBound.addingTimeInterval(3_599))))
        start = from
        end = to

        // Events that overlap, directly or through another one, share the width.
        var blocks: [Block] = [], cluster: [(event: Resource, column: Int)] = [], ends: [Date] = []
        func close() {
            blocks += cluster.map { Block(event: $0.event, column: $0.column, columns: ends.count) }
            cluster = []
            ends = []
        }
        for event in timed where event.created! < to && event.ends! > from {
            if let latest = ends.max(), latest <= event.created! { close() }
            let column = ends.firstIndex { $0 <= event.created! } ?? ends.count
            if column == ends.count { ends.append(event.ends!) } else { ends[column] = event.ends! }
            cluster.append((event, column))
        }
        close()
        self.blocks = blocks
    }
}

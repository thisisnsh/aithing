import Foundation

/// A notification. It never holds names or contents, because it can show on the Lock Screen.
public struct Notice: Equatable, Sendable {
    public enum Target: Codable, Hashable, Sendable {
        case suggestion(UUID)
        case home
        case thing(UUID)
    }

    public let title: String
    public let body: String
    /// Nil to send it now. iOS delivers one with a date by itself, without running the app.
    public let date: Date?
    public let target: Target

    public init(title: String, body: String, date: Date? = nil, target: Target) {
        self.title = title
        self.body = body
        self.date = date
        self.target = target
    }
}

/// Decides when to disturb the user: rarely, never at night, and only about what they
/// haven't seen (PR-12).
public enum Notices {
    /// No notifications from 9 PM to 8 AM.
    public static let quietFrom = 21, quietUntil = 8
    static let usualGap: TimeInterval = 24 * 3_600, urgentGap: TimeInterval = 4 * 3_600

    /// One notification for everything new. Nil if there's nothing worth it.
    /// `last` is when the previous one went out.
    public static func digest(_ new: [Suggestion], things: ThingRegistry, last: Date?, now: Date = .now, calendar: Calendar = .current) -> Notice? {
        let worth = new.filter { $0.confidence >= .likely }
        let urgent = worth.compactMap { suggestion in suggestion.due.map { (suggestion, $0) } }
            .filter { $0.1 > now && $0.1 < now.addingTimeInterval(36 * 3_600) }.min { $0.1 < $1.1 }
        if let (suggestion, due) = urgent {
            let time = awake(max(now, (last ?? .distantPast).addingTimeInterval(urgentGap)), calendar)
            if time < due {
                // One that ends with the day, such as a birthday, has no time worth naming.
                let isWholeDay = due == calendar.startOfDay(for: due), last = isWholeDay ? due.addingTimeInterval(-1) : due
                let day = calendar.isDate(last, inSameDayAs: time) ? "today" : "tomorrow"
                return Notice(
                    title: things.thing(for: suggestion.kind)?.name ?? "AI Thing",
                    body: isWholeDay ? "There’s something for \(day)." : "Something needs a look before \(due.formatted(date: .omitted, time: .shortened)) \(day).",
                    date: time > now ? time : nil, target: .suggestion(suggestion.id))
            }
        }
        // Something that is over by the time it could be shown isn't worth a word.
        let time = awake(max(now, (last ?? .distantPast).addingTimeInterval(usualGap)), calendar)
        let open = worth.filter { $0.due.map { $0 > time } ?? true }
        guard let first = open.first else { return nil }
        var names: [String] = []
        for name in open.map({ things.thing(for: $0.kind)?.name ?? "your Things" }) where !names.contains(name) { names.append(name) }
        return Notice(
            title: "AI Thing",
            body: "\(open.count == 1 ? "A new suggestion" : "\(open.count) new suggestions") for \(names.formatted(.list(type: .and))).",
            date: time > now ? time : nil, target: open.count == 1 ? .suggestion(first.id) : .home)
    }

    /// The evening before an event that AI Thing found something for, one per day.
    public static func reminders(_ preparations: [Briefing.Preparation], now: Date = .now, calendar: Calendar = .current) -> [Notice] {
        var days: Set<Date> = []
        return preparations.filter { !$0.related.isEmpty && $0.event.created != nil }.sorted { $0.event.created! < $1.event.created! }.compactMap { item in
            let day = calendar.startOfDay(for: item.event.created!)
            guard let before = calendar.date(byAdding: .day, value: -1, to: day),
                  let evening = calendar.date(bySettingHour: 18, minute: 0, second: 0, of: before),
                  evening > now, days.insert(day).inserted else { return nil }
            let count = item.related.count
            return Notice(
                title: "Get ready for tomorrow", body: count == 1 ? "One item may help with an event." : "\(count) items may help with an event.",
                date: evening, target: .home)
        }
    }

    /// The same time, or the next morning if that is at night.
    static func awake(_ date: Date, _ calendar: Calendar) -> Date {
        let hour = calendar.component(.hour, from: date)
        if (quietUntil..<quietFrom).contains(hour) { return date }
        let day = hour >= quietFrom ? calendar.date(byAdding: .day, value: 1, to: date)! : date
        return calendar.date(bySettingHour: quietUntil, minute: 0, second: 0, of: day)!
    }
}

/// What the user was told about or has seen, by suggestion key.
public struct NoticeHistory: Codable, Equatable, Sendable {
    /// When each one was seen, or will be shown.
    public private(set) var told: [String: Date] = [:]
    public private(set) var last: Date?

    public init() {}

    public func new(_ suggestions: [Suggestion], now: Date = .now) -> [Suggestion] {
        suggestions.filter { told[$0.key].map { $0 > now } ?? true }
    }

    /// The user looked at the app, so all of these are known.
    public mutating func sawAll(_ suggestions: [Suggestion], now: Date = .now) {
        settle(now)
        told = Dictionary(suggestions.map { ($0.key, min(told[$0.key] ?? now, now)) }, uniquingKeysWith: { first, _ in first })
        plan = nil
    }

    /// A notification about these goes out at `date`, unless something changes before.
    public mutating func planned(_ suggestions: [Suggestion], at date: Date, now: Date = .now) {
        settle(now)
        for suggestion in suggestions { told[suggestion.key] = date }
        plan = date
    }

    /// When the last notification went out, not counting one that is still to come.
    public func lastSent(now: Date = .now) -> Date? { plan.map { $0 <= now ? $0 : last } ?? last }

    private var plan: Date?
    private mutating func settle(_ now: Date) { last = lastSent(now: now) }
}

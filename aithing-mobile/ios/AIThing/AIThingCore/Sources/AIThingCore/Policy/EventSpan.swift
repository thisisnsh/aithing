import Foundation

/// How much of a repeating event a change covers (CA-12).
public enum EventSpan: String, CaseIterable, Sendable {
    case this, future, all

    /// What the approval says, on top of the times.
    public var effect: String {
        switch self {
        case .this: "Only this occurrence changes."
        case .future: "This and every later occurrence change to that time."
        case .all: "Every occurrence changes to that time, including past ones."
        }
    }

    /// Where another occurrence starts when one moves from `old` to `new`: the same time on
    /// its own day. Nil if the day changes, because "every Tuesday" can't follow that.
    public static func start(of other: Date, moving old: Date, to new: Date, timeZone: TimeZone?) -> Date? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone ?? .current
        guard calendar.isDate(old, inSameDayAs: new) else { return nil }
        let time = calendar.dateComponents([.hour, .minute, .second], from: new)
        // By the clock, so the time holds when summer time starts or ends in between.
        return calendar.date(bySettingHour: time.hour ?? 0, minute: time.minute ?? 0, second: time.second ?? 0, of: other)
    }
}

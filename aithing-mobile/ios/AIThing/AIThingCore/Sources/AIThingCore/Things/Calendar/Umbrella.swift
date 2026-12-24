import Foundation

extension FeatureID {
    public static let umbrella = FeatureID(rawValue: "calendar.umbrella")
}

/// Where someone goes on most days, and when. They type it in, because the app never looks up
/// where they are.
public struct Commute: Codable, Hashable, Sendable {
    public let name: String
    /// Rounded to about a kilometer. That's enough for the weather, and says less.
    public let latitude, longitude: Double
    /// As in `Calendar`: 1 is Sunday.
    public var weekdays: Set<Int> = [2, 3, 4, 5, 6]
    /// Minutes after midnight.
    public var leaves = 8 * 60 + 30
    public var returns = 18 * 60

    public init(name: String, latitude: Double, longitude: Double) {
        self.name = name
        self.latitude = (latitude * 100).rounded() / 100
        self.longitude = (longitude * 100).rounded() / 100
    }

    /// The same days and times for another place.
    public func moved(to other: Commute) -> Commute {
        var moved = other
        (moved.weekdays, moved.leaves, moved.returns) = (weekdays, leaves, returns)
        return moved
    }

    /// The next time they set off, and when they come back from there.
    public func next(after now: Date, calendar: Calendar = .current) -> (leaves: Date, returns: Date)? {
        func time(_ minutes: Int, _ day: Date) -> Date? { calendar.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: day) }
        for offset in 0...7 {
            guard let day = calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: now)),
                  weekdays.contains(calendar.component(.weekday, from: day)), let start = time(leaves, day), start > now else { continue }
            // Someone who works at night comes back the day after.
            guard let backDay = returns > leaves ? day : calendar.date(byAdding: .day, value: 1, to: day), let end = time(returns, backDay) else { return nil }
            return (start, end)
        }
        return nil
    }
}

public struct ForecastHour: Hashable, Sendable {
    public let start: Date
    /// From 0 to 1.
    public let chance: Double
    public let isSnow: Bool

    public init(start: Date, chance: Double, isSnow: Bool = false) {
        self.start = start
        self.chance = chance
        self.isSnow = isSnow
    }
}

/// Rain or snow that is likely on the way there or back.
public struct WetWay: Hashable, Sendable {
    public enum Part: Hashable, Sendable { case there, back, both }

    /// From here on it's worth carrying something.
    public static let likely = 0.5
    /// How long a way takes at most, for this.
    static let length: TimeInterval = 3_600
    /// Forecasts for later change too much.
    static let ahead: TimeInterval = 24 * 3_600

    public let leaves: Date
    public let part: Part
    public let chance: Double
    public let isSnow: Bool

    /// Nil if it stays dry, or if nobody sets off within a day.
    public init?(_ commute: Commute, _ hours: [ForecastHour], now: Date = .now, calendar: Calendar = .current) {
        guard let (leaves, returns) = commute.next(after: now, calendar: calendar), leaves.timeIntervalSince(now) <= Self.ahead else { return nil }
        func wet(_ start: Date) -> [ForecastHour] {
            hours.filter { $0.chance >= Self.likely && $0.start < start + Self.length && $0.start + 3_600 > start }
        }
        let there = wet(leaves), back = wet(returns), all = there + back
        guard let chance = all.map(\.chance).max() else { return nil }
        self.leaves = leaves
        self.chance = chance
        part = back.isEmpty ? .there : there.isEmpty ? .back : .both
        // An umbrella is of use as soon as some of it is rain.
        isSnow = all.allSatisfy(\.isSnow)
    }

    public var title: String { isSnow ? "Dress for snow" : "Take an umbrella" }

    public func reason(to place: String) -> String {
        let way = switch part {
        case .there: "on your way to \(place)"
        case .back: "on your way back from \(place)"
        case .both: "on your way to \(place) and back"
        }
        return "\(percent) chance of \(isSnow ? "snow" : "rain") \(way)."
    }

    private var percent: String { "\(Int((chance * 100).rounded()))%" }

    /// Half an hour before setting off, or the evening before if that is too early in the
    /// morning. Nil if both have passed.
    public func notice(now: Date = .now, calendar: Calendar = .current) -> Notice? {
        let usual = leaves.addingTimeInterval(-1_800)
        var time = usual
        if Notices.awake(usual, calendar) != usual {
            let isLate = calendar.component(.hour, from: usual) >= Notices.quietFrom
            let day = isLate ? usual : calendar.date(byAdding: .day, value: -1, to: usual) ?? usual
            guard let evening = calendar.date(bySettingHour: Notices.quietFrom - 1, minute: 0, second: 0, of: day) else { return nil }
            time = evening
        }
        guard time > now else { return nil }
        let day = calendar.isDate(time, inSameDayAs: leaves) ? "today" : "tomorrow"
        return Notice(title: title, body: "\(isSnow ? "Snow" : "Rain") is likely on your way \(day).", date: time, target: .home)
    }
}

extension CalendarThing {
    /// Too late once they have left.
    public func offer(_ way: WetWay, _ commute: Commute, in context: OfferContext) -> Offer {
        let day = Calendar.current.dateComponents([.year, .month, .day], from: way.leaves)
        return Offer(
            id: "\(FeatureID.umbrella.rawValue)|\(day.year ?? 0)-\(day.month ?? 0)-\(day.day ?? 0)", thing: id, feature: .umbrella, title: "\(way.title) \(context.day(way.leaves))",
            // Apple asks for its name wherever its weather shows.
            detail: "\(contract.name), from Apple Weather", reason: way.reason(to: commute.name), opens: .page, due: way.leaves)
    }
}

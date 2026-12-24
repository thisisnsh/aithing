import Foundation

/// Bills, subscriptions and receipts, put together from what other Things noticed. Every sum
/// and date is worked out here, never by a model.
public struct Ledger: Sendable {
    public struct Payment: Identifiable, Hashable, Sendable {
        public enum Kind: Int, Sendable { case bill, renewal, sendBack, receipt }

        /// Stays the same while the same clue is there.
        public let id: Clue.ID
        public let kind: Kind
        public let name: String
        public let amount: Clue.Money?
        /// When it is due, or when it was paid.
        public let date: Date
        public let items: [ResourceReference]
        public let clues: [Clue.ID]
    }

    public struct Subscription: Identifiable, Hashable, Sendable {
        public enum Interval: String, Sendable { case month, year }

        public let name: String
        public let amount: Clue.Money?
        /// Nil if nothing says how often.
        public let interval: Interval?
        public let next: Date?
        /// What it cost the time before, if that was something else.
        public let before: Clue.Money?
        public let items: [ResourceReference]
        public var id: String { Ledger.key(name) }

        public var perMonth: Clue.Money? {
            guard let amount, let interval else { return nil }
            return interval == .month ? amount : Clue.Money(amount.value / 12, amount.currency)
        }
    }

    public struct Month: Identifiable, Hashable, Sendable {
        /// The first moment of it.
        public let start: Date
        public let receipts: [Payment]
        public var id: Date { start }
        public var total: [Clue.Money] { Ledger.total(receipts.map(\.amount)) }
    }

    /// Bills that nothing says were paid, renewals and last days to return something.
    public let ahead: [Payment]
    public let subscriptions: [Subscription]
    /// The latest month first.
    public let months: [Month]

    public var isEmpty: Bool { ahead.isEmpty && subscriptions.isEmpty && months.isEmpty }
    public var receipts: [Payment] { months.flatMap(\.receipts) }
    public var perMonth: [Clue.Money] { Self.total(subscriptions.map(\.perMonth)) }

    /// What has to be paid until then.
    public func due(until end: Date) -> [Payment] { ahead.filter { $0.kind != .sendBack && $0.date < end } }

    /// `putAway` is what the user is done with. It counts for sums of the past, but isn't ahead.
    public init(_ clues: [Clue], putAway: Set<Clue.ID> = [], now: Date = .now, calendar: Calendar = .current) {
        let today = calendar.startOfDay(for: now)
        let entries = Self.merged(clues.compactMap(Entry.init), calendar)
        let receipts = entries.filter { $0.kind == .receipt }.sorted { $0.date > $1.date }
        ahead = entries.filter { entry in
            guard entry.kind != .receipt, entry.date >= today, putAway.isDisjoint(with: entry.clues.map(\.id)) else { return false }
            return entry.kind != .bill || !receipts.contains { $0.pays(entry) }
        }
        .map(\.payment).sorted { ($0.date, $0.name) < ($1.date, $1.name) }
        months = Dictionary(grouping: receipts) { calendar.dateInterval(of: .month, for: $0.date)?.start ?? $0.date }
            .map { Month(start: $0, receipts: $1.map(\.payment)) }.sorted { $0.start > $1.start }
        subscriptions = Dictionary(grouping: entries.filter { $0.kind != .sendBack }, by: \.key).values
            .compactMap { Self.subscription($0, now: now, calendar) }.sorted { ($0.next ?? .distantFuture, $0.name) < ($1.next ?? .distantFuture, $1.name) }
    }

    // MARK: Sums

    /// One for each currency, the largest first. Amounts are never converted.
    public static func total(_ amounts: [Clue.Money?]) -> [Clue.Money] {
        amounts.compactMap(\.self).reduce(into: [String: Decimal]()) { $0[$1.currency, default: 0] += $1.value }
            .map { Clue.Money($1, $0) }.sorted { ($1.value, $0.currency) < ($0.value, $1.currency) }
    }

    // MARK: Putting together

    static func key(_ name: String) -> String {
        name.lowercased().components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty && !["inc", "llc", "ltd", "gmbh", "ag", "co", "corp", "the", "com", "billing", "support", "noreply"].contains($0) }.joined(separator: " ")
    }

    /// "city-power_april" is the name of a file, and "City power april" can be read.
    static func readable(_ title: String) -> String {
        guard !title.contains(" ") else { return title }
        let words = title.split { $0 == "-" || $0 == "_" }.joined(separator: " ")
        return words.prefix(1).uppercased() + words.dropFirst()
    }

    private struct Entry {
        var kind: Payment.Kind
        var name: String
        var amount: Clue.Money?
        var date: Date
        var clues: [Clue]
        var key: String { Ledger.key(name) }
        var codes: Set<String> { Set(clues.flatMap(\.codes).map { $0.uppercased() }) }

        init?(_ clue: Clue) {
            switch clue.needs {
            case .sendBack where clue.due != nil: kind = .sendBack
            case .renew where clue.due != nil: kind = .renewal
            // Something due without an amount is a deadline, and not always about money.
            case .pay where clue.due != nil && clue.amount != nil: kind = .bill
            default:
                guard clue.kind == .receipt, clue.amount != nil, clue.period?.start ?? clue.made != nil else { return nil }
                kind = .receipt
            }
            name = clue.organization ?? Ledger.readable(clue.title)
            amount = clue.amount
            date = kind == .receipt ? clue.made ?? clue.period!.start : clue.due!
            clues = [clue]
        }

        var payment: Payment {
            Payment(
                id: clues[0].id, kind: kind, name: name, amount: amount, date: date,
                items: clues.flatMap(\.items).reduce(into: []) { if !$0.contains($1) { $0.append($1) } }, clues: clues.map(\.id))
        }

        /// Whether this receipt is for that bill.
        func pays(_ bill: Entry) -> Bool {
            guard amount == bill.amount else { return false }
            let made = bill.clues.compactMap(\.made).min() ?? .distantPast
            return (!codes.isDisjoint(with: bill.codes) || key == bill.key) && date > made.addingTimeInterval(-86_400) && date < bill.date.addingTimeInterval(20 * 86_400)
        }
    }

    /// The same bill as an email and as a file is one bill.
    private static func merged(_ entries: [Entry], _ calendar: Calendar) -> [Entry] {
        var all: [Entry] = []
        // What names its sender best goes first and gives the name.
        for entry in entries.sorted(by: { ($0.clues[0].organization == nil ? 1 : 0, $0.date, $0.clues[0].id) < ($1.clues[0].organization == nil ? 1 : 0, $1.date, $1.clues[0].id) }) {
            let index = all.firstIndex { known in
                guard known.kind == entry.kind, known.amount == nil || entry.amount == nil || known.amount == entry.amount else { return false }
                let isSameDay = calendar.isDate(known.date, inSameDayAs: entry.date)
                if !known.codes.isDisjoint(with: entry.codes) { return entry.kind != .receipt || abs(known.date.timeIntervalSince(entry.date)) < 5 * 86_400 }
                // Two coffees on one day are two receipts, unless another Thing saw the same one.
                return isSameDay && known.amount == entry.amount && (known.key == entry.key || !known.clues.contains { $0.thing == entry.clues[0].thing })
                    && (entry.kind != .receipt || !known.clues.contains { $0.thing == entry.clues[0].thing })
            }
            if let index {
                all[index].clues += entry.clues
                all[index].amount = all[index].amount ?? entry.amount
            } else { all.append(entry) }
        }
        return all
    }

    private static func subscription(_ entries: [Entry], now: Date, _ calendar: Calendar) -> Subscription? {
        let sorted = entries.sorted { $0.date < $1.date }
        let paid = sorted.filter { $0.kind == .receipt && $0.amount != nil }
        let renewal = sorted.first { $0.kind == .renewal && $0.date >= calendar.startOfDay(for: now) } ?? sorted.last { $0.kind == .renewal }
        let said = entries.flatMap(\.clues).compactMap { $0.more["every"].flatMap(Subscription.Interval.init) }.first
        let gaps = zip(paid, paid.dropFirst()).map { $1.date.timeIntervalSince($0.date) / 86_400 }
        let isMonthly = !gaps.isEmpty && gaps.allSatisfy { (25...35).contains($0) }, isYearly = !gaps.isEmpty && gaps.allSatisfy { (350...380).contains($0) }
        // About the same every time, or it's just a shop that someone goes to.
        let values = paid.compactMap { $0.amount?.value }, isSteady = values.max().map { $0 <= values.min()! * Decimal(1.35) } ?? false
        guard renewal != nil || isSteady && (paid.count > 2 && isMonthly || paid.count > 1 && (isYearly || isMonthly && said == .month)) else { return nil }
        let interval = said ?? (isMonthly ? .month : isYearly ? .year : nil)
        let last = paid.last, amount = renewal?.amount ?? last?.amount
        let next = renewal.map(\.date) ?? last.flatMap { last in interval.flatMap { calendar.date(byAdding: $0 == .month ? .month : .year, value: 1, to: last.date) } }
        // The latest price that isn't the current one.
        let before = paid.last { $0.amount?.currency == amount?.currency && $0.amount != amount }?.amount
        // A subscription that wasn't paid for a while has probably ended.
        if let next, next < now.addingTimeInterval(-10 * 86_400) { return nil }
        return Subscription(
            name: (renewal ?? last)?.name ?? sorted[0].name, amount: amount, interval: interval, next: next.flatMap { $0 >= calendar.startOfDay(for: now) ? $0 : nil },
            before: before, items: sorted.reversed().flatMap { $0.payment.items })
    }
}

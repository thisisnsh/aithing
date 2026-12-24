import Foundation

extension ThingID {
    public static let finance = ThingID(rawValue: "builtin.finance")
}

extension FeatureID {
    public static let bills = FeatureID(rawValue: "finance.bills")
    public static let subscriptions = FeatureID(rawValue: "finance.subscriptions")
    public static let returns = FeatureID(rawValue: "finance.returns")
}

extension SuggestionKind {
    public static let bill = SuggestionKind(rawValue: "bill")
    public static let renewal = SuggestionKind(rawValue: "renewal")
    public static let sendBack = SuggestionKind(rawValue: "sendBack")
}

/// Keeps track of money without reading anything itself. It works with what Files, Photos and
/// Mail noticed, so it knows no more than they may read, and it never sees a bank account.
public struct FinanceThing: ThingModule {
    public init() {}

    public let contract = ThingContract(
        id: .finance, name: "Finance", symbol: "creditcard",
        purpose: "Keep an eye on bills, subscriptions and the last day to return something.",
        summary: "Bills and receipts from your other Things", sources: [])

    /// Where the documents come from. A feature is of use only if one of them may be read.
    private static let sources: Set<SourceKind> = [.files, .photos]

    public let features = [
        ThingFeature(
            id: .bills, name: "Bills due", symbol: "calendar.badge.clock", sources: sources, work: .suggestions([.bill]), importance: 2.2,
            subject: "bills", joinsLinks: .all, phrases: #"\b(bills?|invoices?|payments? due)\b"#),
        ThingFeature(
            id: .subscriptions, name: "Subscriptions", symbol: "arrow.triangle.2.circlepath", sources: sources, work: .suggestions([.renewal]), importance: 1.6,
            subject: "renewals", phrases: #"\b(subscriptions?|renewals?)\b"#),
        ThingFeature(
            id: .returns, name: "Return deadlines", symbol: "shippingbox", sources: sources, work: .suggestions([.sendBack]), importance: 1.8,
            subject: "returns", joinsLinks: .all, phrases: #"\b(return deadlines?|send\w* back)\b"#),
    ]

    static let daysAhead = 14.0

    public func ledger(from context: SuggestionContext) async throws -> Ledger {
        Ledger(try await context.clues(), putAway: try await context.putAwayClues(), now: context.now)
    }

    public func suggestions(from context: SuggestionContext) async throws -> [Suggestion] {
        let ledger = try await ledger(from: context), canAdd = await context.canRead(.nativeCalendar)
        return Self.suggestions(ledger, canAdd: canAdd, now: context.now)
    }

    static func suggestions(_ ledger: Ledger, canAdd: Bool, now: Date, calendar: Calendar = .current) -> [Suggestion] {
        let today = calendar.startOfDay(for: now)
        return ledger.ahead.filter { $0.date < now.addingTimeInterval(daysAhead * 86_400) }.map { payment in
            let day = calendar.startOfDay(for: payment.date), days = calendar.dateComponents([.day], from: today, to: day).day ?? 0
            let when = days == 0 ? "today" : days == 1 ? "tomorrow" : "on \(day.formatted(.dateTime.weekday(.wide).month(.wide).day()))"
            let kind: SuggestionKind, title: String, reason: String, reminder: String
            switch payment.kind {
            case .renewal:
                let known = ledger.subscriptions.first { $0.id == Ledger.key(payment.name) }
                (kind, title, reminder) = (.renewal, "\(payment.name) renews \(when)", "\(payment.name) renews")
                reason = [
                    payment.amount.map { "It costs \($0.formatted)." },
                    known?.before.flatMap { old in payment.amount.flatMap { $0.value > old.value ? "It was \(old.formatted) before." : nil } },
                ].compactMap(\.self).joined(separator: " ")
            case .sendBack:
                (kind, title, reminder) = (.sendBack, "Last day to return: \(payment.name)", "Last day to return: \(payment.name)")
                reason = "It’s \(when)."
            case .bill, .receipt:
                (kind, title, reminder) = (.bill, "\(payment.name): \(payment.amount?.formatted ?? "a bill")", "Pay \(payment.name)")
                reason = "Due \(when)."
            }
            // On the day itself, a reminder comes too late.
            let draft: ActionDraft? = canAdd && days > 0 ? .createEvent(title: reminder, start: day, end: day, allDay: true, evidence: payment.items) : nil
            return Suggestion(
                key: "\(kind.rawValue)|\(payment.id)|\(Int(day.timeIntervalSince1970 / 86_400))", kind: kind, title: title, reason: reason,
                confidence: .likely, evidence: payment.items, action: draft, due: calendar.date(byAdding: .day, value: 1, to: day))
        }
    }

    public func offers(from suggestions: [Suggestion], in context: OfferContext) -> [Offer] {
        suggestions.map { suggestion in
            let feature: FeatureID = switch suggestion.kind {
            case .renewal: .subscriptions
            case .sendBack: .returns
            default: .bills
            }
            let detail = suggestion.reason.isEmpty ? contract.name : "\(contract.name), \(suggestion.reason.lowercasingFirst().dropLast())"
            return Offer(
                id: suggestion.id.uuidString, thing: id, feature: feature, title: suggestion.title, detail: detail, reason: suggestion.reason,
                items: suggestion.evidence, suggestions: [suggestion], draft: suggestion.action,
                heading: suggestion.action.map { .init("Add a reminder", "“\($0.text("title"))” goes into your calendar. AI Thing never pays anything.") },
                opens: suggestion.action == nil ? .thing : .review)
        }
    }

    // MARK: Ask

    private static let asked = try! NSRegularExpression(
        pattern: #"\b(bills?|invoices?|subscri\w+|renew\w*|spen[dt]\w*|cost\w*|owe\w*|pay\w*|paid|receipts?|due|return\w*|money|expens\w+)\b"#, options: .caseInsensitive)

    /// Sums and dates for a question about money, because models can't add up.
    public func facts(for question: String, in context: SuggestionContext) async throws -> [ThingFact] {
        guard Self.asked.firstMatch(in: question, range: NSRange(question.startIndex..., in: question)) != nil else { return [] }
        return Self.facts(try await ledger(from: context), now: context.now)
    }

    static func facts(_ ledger: Ledger, now: Date) -> [ThingFact] {
        func day(_ date: Date) -> String { date.formatted(.dateTime.month(.wide).day().year()) }
        func list(_ money: [Clue.Money]) -> String { money.map(\.formatted).formatted(.list(type: .and)) }
        var facts: [ThingFact] = []
        let due = ledger.due(until: now.addingTimeInterval(31 * 86_400))
        if !due.isEmpty {
            let lines = due.prefix(8).map { "\($0.name)\($0.amount.map { ", \($0.formatted)" } ?? ""), \($0.kind == .renewal ? "renews" : "due") \(day($0.date))" }
            facts.append(ThingFact("To pay in the next month: \(lines.joined(separator: "; ")). Together: \(list(Ledger.total(due.map(\.amount)))).", due.flatMap(\.items)))
        }
        if !ledger.subscriptions.isEmpty {
            let lines = ledger.subscriptions.prefix(10).map { "\($0.name)\($0.amount.map { ", \($0.formatted)" } ?? "")\($0.interval.map { " a \($0.rawValue)" } ?? "")" }
            facts.append(ThingFact(
                "Subscriptions: \(lines.joined(separator: "; "))." + (ledger.perMonth.isEmpty ? "" : " Together per month: \(list(ledger.perMonth))."), ledger.subscriptions.flatMap(\.items)))
        }
        let returns = ledger.ahead.filter { $0.kind == .sendBack }
        if !returns.isEmpty { facts.append(ThingFact("Last days to return: \(returns.prefix(5).map { "\($0.name), \(day($0.date))" }.joined(separator: "; ")).", returns.flatMap(\.items))) }
        for month in ledger.months.prefix(3) {
            facts.append(ThingFact(
                "Receipts found from \(month.start.formatted(.dateTime.month(.wide).year())): \(month.receipts.count), together \(list(month.total)). There may be others.",
                month.receipts.flatMap(\.items)))
        }
        return facts
    }
}

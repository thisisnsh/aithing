import Foundation
import NaturalLanguage

/// What a text says that could connect it with something else: dates, numbers, amounts and
/// names. Worked out by rules, so it runs in the background and never makes anything up.
/// The words next to a date or a number are English. In other languages it finds less.
public struct ClueDetails: Hashable, Sendable {
    public var period: Clue.Period?
    public var due: Date?
    public var needs: ClueNeed?
    public var codes: [String] = []
    public var amount: Clue.Money?
    public var links: [String] = []
    public var places: [String] = []
    public var organizations: [String] = []
    /// People, places and companies, for comparing.
    public var names: [String] = []
    public var isTravel = false
    /// Something that was paid, with the amount.
    public var isReceipt = false
    /// "month" or "year", if it says that it comes back that often.
    public var every: String?

    /// Nothing in it that would connect it with anything.
    public var isEmpty: Bool { period == nil && due == nil && codes.isEmpty && amount == nil }

    public init(_ text: String) {
        let text = String(text.prefix(8_000))
        guard !text.isEmpty else { return }
        isTravel = Self.count(Self.travel, in: text) >= 2
        readDates(text)
        codes = Self.codes(in: text)
        amount = Self.amount(in: text)
        links = Self.links(in: text)
        isReceipt = amount != nil && due == nil && ScreenshotCategory(text: text) == .receipt
        if amount != nil {
            if Self.count(Self.monthly, in: text) > 0 { every = "month" } else if Self.count(Self.yearly, in: text) > 0 { every = "year" }
        }
        readNames(text)
    }

    private static let monthly = regex(#"\b(monthly|(per|a|each|every) month)\b|/\s?mo(nth)?\b"#)
    private static let yearly = regex(#"\b(yearly|annual(ly)?|(per|a|each|every) year)\b|/\s?y(ea)?r\b"#)

    // MARK: Dates

    /// The start of what comes right before a date, up to the previous one.
    private static let reach = 60
    private static let takesPlace = regex(
        #"\b(flight|depart\w*|arriv\w*|outbound|return flight|board\w*|check-?in|check-?out|reservation|reserved|booking|appointment|concert|show|doors|stay|event|date|when|from|to|pick-?up|drop-?off)\b"#)
    private static let needed: [(ClueNeed, NSRegularExpression)] = [
        (.sendBack, regex(#"\b(return (it |them |this |your (items?|order) )?(by|until|before)|returns? (are )?(accepted|possible|window)|send (it |them )?back)\b"#)),
        (.renew, regex(#"\b(renews?|renewal|auto-?renew\w*|next billing|next charge|next payment)\b"#)),
        (.pay, regex(#"\b(payment due|amount due|due (date|on|by)|is due|due|pay (it |this )?(by|before|until)|payable|will be (charged|debited))\b"#)),
    ]

    private mutating func readDates(_ text: String) {
        var days: [WrittenDate] = [], end = text.startIndex
        for written in WrittenDate.all(in: text) {
            let start = max(end, text.index(written.range.lowerBound, offsetBy: -Self.reach, limitedBy: text.startIndex) ?? text.startIndex)
            let before = String(text[start..<written.range.lowerBound])
            end = written.range.upperBound
            if due == nil, let need = Self.needed.first(where: { Self.count($0.1, in: before) > 0 }) {
                due = written.date
                needs = need.0
            } else if Self.count(Self.takesPlace, in: before) > 0 { days.append(written) }
        }
        guard let first = days.min(by: { $0.date < $1.date }) else { return }
        // Two dates of one booking are its start and end. Further apart, they are two things.
        let last = days.filter { $0.date.timeIntervalSince(first.date) < 45 * 86_400 }.max { $0.date < $1.date } ?? first
        let isLonger = !last.hasTime && !Calendar.current.isDate(first.date, inSameDayAs: last.date)
        // The last day counts as a whole.
        period = Clue.Period(first.date, isLonger ? Calendar.current.date(byAdding: .day, value: 1, to: last.date) : last.date, isAllDay: !first.hasTime)
    }

    // MARK: Numbers

    private static let code = regex(
        #"\b(?i:flight|booking|confirmation|reservation|reference|locator|pnr|order|invoice|ticket|tracking|itinerary|policy|ref)\b[\s#:.]*(?:(?i:reference|number|code|no|id|ref|locator)\b[\s#:.]*)*(?:(?i:is)\s+)?([A-Z0-9][A-Z0-9\-]{4,19})\b"#,
        ignoresCase: false)

    static func codes(in text: String) -> [String] {
        var found: [String] = []
        for match in code.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
            guard let range = Range(match.range(at: 1), in: text) else { continue }
            let code = text[range].trimmingCharacters(in: CharacterSet(charactersIn: "-"))
            let digits = code.count(where: \.isNumber), letters = code.count(where: \.isLetter)
            // Airlines use six letters, but so do words in a heading, so a label has to say what it is.
            let label = Range(match.range, in: text).map { String(text[$0.lowerBound..<range.lowerBound]) } ?? ""
            let isLabeled = label.range(of: #"\b(reference|number|code|no|id|ref|locator|pnr)\b[\s#:.]*(is\s+)?$"#, options: [.regularExpression, .caseInsensitive]) != nil
            // The number of a flight is the same every day it goes.
            let isFlight = label.lowercased().hasPrefix("flight") && code.range(of: #"^[A-Z0-9]{2}-?\d{1,4}$"#, options: .regularExpression) != nil
            guard !isFlight, digits > 0 || code.count == 6 && isLabeled, letters > 0 || digits >= 6, code.count >= 5,
                  code.range(of: #"^\d{4}-\d{2}(-\d{2})?$"#, options: .regularExpression) == nil else { continue }
            if !found.contains(code) { found.append(code) }
        }
        return Array(found.prefix(5))
    }

    private static let number = #"\d{1,3}(?:[ .,’']\d{3})+(?:[.,]\d{2})?|\d+(?:[.,]\d{2})?"#
    private static let money = regex(
        #"(?:([$€£¥₹]|\b(?:EUR|USD|GBP|INR|CHF|CAD|AUD|JPY|SEK|NOK|DKK|PLN)\b)\s?(\#(number))(?!\d))|(?:(?<![\d.,])(\#(number))\s?([€£¥₹]|\b(?:EUR|USD|GBP|INR|CHF|CAD|AUD|JPY|SEK|NOK|DKK|PLN)\b))"#)
    private static let total = regex(#"(?<!sub)(?<!sub-)\b(grand total|total|amount( due| paid)?|to pay|you paid|charged|payment of|balance due)\b[^\n]{0,25}$"#)

    /// The total if one is named, or the only amount there is. With several and no total,
    /// there's no telling which one counts.
    static func amount(in text: String, locale: Locale = .current) -> Clue.Money? {
        var all: [Clue.Money] = [], totals: [Clue.Money] = []
        for match in money.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
            func part(_ index: Int) -> String? { Range(match.range(at: index), in: text).map { String(text[$0]) } }
            guard let sign = part(1) ?? part(4), let digits = part(2) ?? part(3), let value = value(digits), value > 0,
                  let start = Range(match.range, in: text)?.lowerBound else { continue }
            let amount = Clue.Money(value, currency(sign, locale))
            all.append(amount)
            let from = text.index(start, offsetBy: -45, limitedBy: text.startIndex) ?? text.startIndex
            if count(total, in: String(text[from..<start])) > 0 { totals.append(amount) }
        }
        return totals.last ?? (Set(all).count == 1 ? all[0] : nil)
    }

    /// "1.234,56" and "1,234.56" are the same.
    static func value(_ text: String) -> Decimal? {
        var whole = text, cents = ""
        if let match = text.range(of: #"[.,]\d{2}$"#, options: .regularExpression) {
            whole = String(text[..<match.lowerBound])
            cents = String(text[match].dropFirst())
        }
        return Decimal(string: "\(whole.filter(\.isNumber)).\(cents.isEmpty ? "0" : cents)", locale: Locale(identifier: "en_US_POSIX"))
    }

    private static func currency(_ sign: String, _ locale: Locale) -> String {
        switch sign {
        case "€": "EUR"
        case "£": "GBP"
        case "₹": "INR"
        case "¥": "JPY"
        // Several countries write it like this, so the user's own one goes first.
        case "$": locale.currencySymbol?.contains("$") == true ? locale.currency?.identifier ?? "USD" : "USD"
        default: sign.uppercased()
        }
    }

    private static let address = regex(#"https://[^\s<>"')\]]+"#)

    /// Without what comes after "?", which differs in every email.
    static func links(in text: String) -> [String] {
        var found: [String] = []
        for match in address.matches(in: text, range: NSRange(text.startIndex..., in: text)).prefix(20) {
            guard let range = Range(match.range, in: text), let url = URL(string: String(text[range])), let host = url.host()?.lowercased(),
                  // The front page of a company says no more than its name.
                  url.path().count > 8 else { continue }
            let link = host + url.path().lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "/."))
            if !found.contains(link) { found.append(link) }
        }
        return Array(found.prefix(5))
    }

    // MARK: Names

    private static let travel = regex(
        #"\b(flight|boarding|departure|arrival|airport|terminal|gate|hotel|check-?in|check-?out|itinerary|airline|train|platform|passenger|nights?|guests?|room|rental car|pick-?up)\b"#)

    private mutating func readNames(_ text: String) {
        let tagger = NLTagger(tagSchemes: [.nameType])
        tagger.string = text
        var counts: [String: (kind: NLTag, count: Int, first: Int)] = [:]
        tagger.enumerateTags(
            in: text.startIndex..<text.endIndex, unit: .word, scheme: .nameType, options: [.omitWhitespace, .omitPunctuation, .joinNames]
        ) { tag, range in
            guard let tag, [.placeName, .organizationName, .personalName].contains(tag) else { return true }
            let name = text[range].split(whereSeparator: \.isWhitespace).joined(separator: " ")
            guard (3...40).contains(name.count) else { return true }
            let next = counts.count
            counts[name, default: (tag, 0, next)].count += 1
            return true
        }
        // Named most often first, and then in the order of the text.
        let sorted = counts.sorted { ($1.value.count, $0.value.first) < ($0.value.count, $1.value.first) }
        places = sorted.filter { $0.value.kind == .placeName }.prefix(3).map(\.key)
        organizations = sorted.filter { $0.value.kind == .organizationName }.prefix(3).map(\.key)
        names = sorted.prefix(12).map(\.key)
    }

    // MARK: Matching

    private static func regex(_ pattern: String, ignoresCase: Bool = true) -> NSRegularExpression {
        try! NSRegularExpression(pattern: pattern, options: ignoresCase ? .caseInsensitive : [])
    }

    private static func count(_ regex: NSRegularExpression, in text: String) -> Int {
        Set(regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { Range($0.range, in: text).map { text[$0].lowercased() } }).count
    }
}

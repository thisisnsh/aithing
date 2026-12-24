import Foundation

/// One line on Home and on a Thing's page. It can stand for several suggestions, because
/// thirty groups of identical photos are one thing to do.
public struct Offer: Identifiable, Hashable, Sendable {
    /// Where it leads.
    public enum Opens: Hashable, Sendable {
        /// A review with a change to approve.
        case review
        /// A page of its own.
        case page
        /// The page of the Thing it comes from.
        case thing
    }

    public let id: String
    /// Nil for one of the user's own Things.
    public let thing: ThingID?
    public let feature: FeatureID?
    public let title: String
    /// One short line.
    public let detail: String
    /// A sentence, for where there is room.
    public let reason: String
    /// The items it is about, those worth showing first.
    public let items: [ResourceReference]
    /// Empty for an invitation, such as to check the mail.
    public let suggestions: [Suggestion]
    public let opens: Opens
    /// What a review starts from. Nil if there is only something to look at.
    public let draft: ActionDraft?
    /// The title of the review and the line below it, if they differ from the ones above.
    public let heading: Heading
    /// When it is too late for it.
    public let due: Date?

    public struct Heading: Hashable, Sendable {
        public let title: String
        public let detail: String

        public init(_ title: String, _ detail: String) {
            self.title = title
            self.detail = detail
        }
    }

    public init(
        id: String, thing: ThingID?, feature: FeatureID?, title: String, detail: String, reason: String? = nil,
        items: [ResourceReference] = [], suggestions: [Suggestion] = [], draft: ActionDraft? = nil, heading: Heading? = nil, opens: Opens = .review, due: Date? = nil
    ) {
        self.id = id
        self.thing = thing
        self.feature = feature
        self.title = title
        self.detail = detail
        self.reason = reason ?? detail
        self.items = items
        self.suggestions = suggestions
        self.draft = draft
        self.heading = heading ?? Heading(title, self.reason)
        self.opens = opens
        self.due = due ?? suggestions.compactMap(\.due).min()
    }
}

/// What a Thing may use to word its offers: the items its suggestions are about.
public struct OfferContext: Sendable {
    public let items: [ResourceReference: Resource]
    public let now: Date

    public init(items: [ResourceReference: Resource] = [:], now: Date = .now) {
        self.items = items
        self.now = now
    }

    public func resources(_ references: [ResourceReference]) -> [Resource] { references.compactMap { items[$0] } }

    /// "September 12 to 18", or a single day.
    public func period(_ references: [ResourceReference], calendar: Calendar = .current) -> String? {
        let dates = resources(references).compactMap(\.created)
        guard let first = dates.min(), let last = dates.max() else { return nil }
        let isThisYear = calendar.isDate(last, equalTo: now, toGranularity: .year)
        func day(_ date: Date) -> String {
            isThisYear && calendar.isDate(date, equalTo: now, toGranularity: .year)
                ? date.formatted(.dateTime.month(.wide).day()) : date.formatted(.dateTime.month(.wide).day().year())
        }
        if calendar.isDate(first, inSameDayAs: last) { return day(first) }
        if calendar.isDate(first, equalTo: last, toGranularity: .month) {
            return "\(first.formatted(.dateTime.month(.wide).day())) to \(calendar.component(.day, from: last))"
                + (isThisYear ? "" : ", \(calendar.component(.year, from: last))")
        }
        return "\(day(first)) to \(day(last))"
    }

    /// The combined size, if it is known for all of them.
    public func size(_ references: [ResourceReference]) -> String? {
        let known = resources(references).compactMap { $0.details["bytes"].flatMap(Int64.init) }
        guard !known.isEmpty, known.count == references.count else { return nil }
        return known.reduce(0, +).formatted(.byteCount(style: .file))
    }

    /// "Sunday" within the last week, else the date.
    public func day(_ date: Date, calendar: Calendar = .current) -> String {
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: date)).day ?? 0
        switch days {
        case 0: return "today"
        case 1: return "tomorrow"
        case -1: return "yesterday"
        case -6...6: return date.formatted(.dateTime.weekday(.wide))
        default: return date.formatted(.dateTime.month(.wide).day())
        }
    }
}

extension ThingModule {
    /// One line for each suggestion, for Things that have nothing better to say.
    public func offer(
        _ suggestion: Suggestion, title: String? = nil, detail: String? = nil, draft: ActionDraft? = nil, heading: Offer.Heading? = nil
    ) -> Offer {
        let detail = detail ?? suggestion.reason.lowercasingFirst().trimmingCharacters(in: CharacterSet(charactersIn: "."))
        return Offer(
            id: suggestion.id.uuidString, thing: id, feature: features.first { $0.kinds.contains(suggestion.kind) }?.id,
            title: title ?? suggestion.title, detail: "\(contract.name), \(detail)", reason: suggestion.reason,
            items: suggestion.evidence, suggestions: [suggestion], draft: draft ?? suggestion.action, heading: heading)
    }

    public func offers(from suggestions: [Suggestion], in context: OfferContext) -> [Offer] { suggestions.map { offer($0) } }

    public func settled(_ offer: Offer, by draft: ActionDraft) -> [Suggestion.ID: Suggestion.Status] {
        Dictionary(uniqueKeysWithValues: offer.suggestions.map { ($0.id, .accepted) })
    }
}

extension String {
    /// For a sentence that continues another. Leaves names and abbreviations such as "PDF" alone.
    func lowercasingFirst() -> String {
        guard let first, dropFirst().first?.isUppercase != true else { return self }
        return first.lowercased() + dropFirst()
    }
}

extension ThingRegistry {
    /// Everything worth a look across all Things, in the order of the suggestions, which
    /// come best first.
    public func offers(from suggestions: [Suggestion], in context: OfferContext) -> [Offer] {
        var rank: [Suggestion.ID: Int] = [:]
        for (index, suggestion) in suggestions.enumerated() { rank[suggestion.id] = index }
        var all: [Offer] = []
        for module in modules {
            let own = suggestions.filter { module.kinds.contains($0.kind) }
            if !own.isEmpty { all += module.offers(from: own, in: context) }
        }
        all += suggestions.filter { thing(for: $0.kind) == nil }.map {
            Offer(id: $0.id.uuidString, thing: nil, feature: nil, title: $0.title, detail: $0.reason, items: $0.evidence, suggestions: [$0], draft: $0.action,
                  opens: $0.kind == .linked ? .page : .review)
        }
        func place(_ offer: Offer) -> Int { offer.suggestions.compactMap { rank[$0.id] }.min() ?? .max }
        return all.sorted { place($0) < place($1) }
    }

    /// Puts what isn't a saved suggestion into the same list: first if it is about the next
    /// day, near the top if it has a date, and otherwise at the end.
    public static func rank(_ offers: [Offer], with others: [Offer], now: Date = .now) -> [Offer] {
        let dated = others.filter { $0.due.map { $0 > now } ?? false }.sorted { $0.due! < $1.due! }
        let soon = dated.filter { $0.due! < now.addingTimeInterval(86_400) }, later = dated.filter { $0.due! >= now.addingTimeInterval(86_400) }
        return soon + offers.prefix(2) + later + offers.dropFirst(2) + others.filter { $0.due == nil }
    }
}

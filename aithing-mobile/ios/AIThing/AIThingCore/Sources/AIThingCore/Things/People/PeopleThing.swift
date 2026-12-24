import Foundation

extension ThingID {
    public static let people = ThingID(rawValue: "builtin.people")
}

extension FeatureID {
    public static let findPeople = FeatureID(rawValue: "people.find")
    public static let whosComing = FeatureID(rawValue: "people.coming")
    public static let birthdays = FeatureID(rawValue: "people.birthdays")
}

extension ToolID {
    public static let searchPhoneContacts = ToolID(rawValue: "contacts.search")
}

extension SuggestionKind {
    public static let birthday = SuggestionKind(rawValue: "birthday")
}

public struct PeopleThing: ThingModule {
    public init() {}

    public let contract = ThingContract(
        id: .people, name: "People", symbol: "person.2",
        purpose: "Look up your contacts, see who’s coming to an event, and be reminded of birthdays.",
        summary: "Contacts, guests and birthdays", sources: [.contacts, .googleContacts])

    public let features = [
        ThingFeature(id: .findPeople, name: "Find people", symbol: "magnifyingglass", sources: [.contacts, .googleContacts], work: .search,
            settings: [.words(isOptional: false)]),
        ThingFeature(id: .whosComing, name: "Who’s coming", symbol: "person.2", sources: [.contacts], work: .companion),
        ThingFeature(
            id: .birthdays, name: "Birthdays", symbol: "gift", sources: [.contacts], work: .suggestions([.birthday]), importance: 1.5,
            subject: "birthdays", joinsLinks: .all, phrases: #"\bbirthdays?\b"#),
    ]

    public let tools = [
        ToolDefinition(id: .searchPhoneContacts, thing: .people, source: .contacts, effect: .read, parameters: ToolDefinition.search),
        ToolDefinition(id: .searchContacts, thing: .people, source: .googleContacts, effect: .read, parameters: ToolDefinition.search),
    ]

    static let daysAhead = 7

    /// Birthdays in the next week.
    public func suggestions(from context: SuggestionContext) async throws -> [Suggestion] {
        Self.birthdays(try await context.resources(.contacts), now: context.now)
    }

    static func birthdays(_ contacts: [Resource], now: Date, calendar: Calendar = .current) -> [Suggestion] {
        let today = calendar.startOfDay(for: now)
        return contacts.compactMap { contact -> (Date, Suggestion)? in
            guard let person = contact.person, let birthday = person.birthday, let date = birthday.next(from: now, calendar: calendar),
                  let days = calendar.dateComponents([.day], from: today, to: date).day, days <= daysAhead,
                  let end = calendar.date(byAdding: .day, value: 1, to: date) else { return nil }
            let day = days == 0 ? "today" : days == 1 ? "tomorrow" : "on \(date.formatted(.dateTime.weekday(.wide).month(.wide).day()))"
            return (date, Suggestion(
                key: "birthday|\(contact.reference.identifier)|\(Calendar(identifier: .gregorian).component(.year, from: date))", kind: .birthday,
                title: "\(possessive(person.name)) birthday", reason: birthday.age(on: date).map { "Turns \($0) \(day)." } ?? "It’s \(day).",
                confidence: .certain, evidence: [contact.reference], due: end))
        }
        .sorted { $0.0 < $1.0 }.map(\.1)
    }

    static func possessive(_ name: String) -> String { name + (name.hasSuffix("s") ? "’" : "’s") }

    public func offers(from suggestions: [Suggestion], in context: OfferContext) -> [Offer] {
        suggestions.map { suggestion in
            Offer(
                id: suggestion.id.uuidString, thing: id, feature: .birthdays, title: suggestion.title,
                detail: "\(contract.name), \(suggestion.reason.lowercasingFirst().dropLast())", reason: suggestion.reason,
                items: suggestion.evidence, suggestions: [suggestion], opens: .page)
        }
    }
}

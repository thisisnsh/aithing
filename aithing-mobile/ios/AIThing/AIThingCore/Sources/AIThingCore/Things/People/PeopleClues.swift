import Foundation

extension ClueKind {
    public static let birthday = ClueKind(rawValue: "birthday")
}

extension PeopleThing {
    /// Birthdays around now. Other clues name people themselves, by their addresses.
    public func clues(from context: SuggestionContext) async throws -> [Clue]? {
        let start = context.now.addingTimeInterval(-14 * 86_400)
        return try await context.resources(.contacts).compactMap { contact in
            guard let person = contact.person, let day = person.birthday?.next(from: start), day.timeIntervalSince(start) < 74 * 86_400 else { return nil }
            var clue = Clue(
                id: "birthday|\(contact.reference.identifier)|\(Calendar(identifier: .gregorian).component(.year, from: day))", thing: id, kind: .birthday,
                title: "\(Self.possessive(person.name)) birthday", items: [contact.reference], found: context.now)
            clue.period = .init(day, isAllDay: true)
            clue.confidence = .certain
            clue.people = person.emails.map { .init(name: person.name, email: $0.value) }
            return clue
        }
    }
}

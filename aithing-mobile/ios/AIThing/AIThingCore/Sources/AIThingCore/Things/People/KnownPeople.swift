import Foundation

/// Works out who the user shares events with, and which files and photos name them (PI-02).
/// These are guesses, kept with what they are based on. They come from the calendar on the
/// iPhone, never from Google.
extension Library {
    static let forgottenPeople = "people.forgotten"
    /// Bigger meetings say little about who someone knows.
    public static let mostGuests = 12

    static func personKey(_ name: String) -> String {
        name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }.joined(separator: " ")
    }

    /// Brings the guesses in line with the index. Those without a basis go (PI-06), and
    /// people the user removed don't come back.
    public func inferPeople(scope: AccessScope, now: Date = .now, limit: Int = 30) throws {
        let old = try memories().filter { $0.person != nil }
        let taken = Set(old.filter { $0.kind == .confirmed }.compactMap { $0.person.map(Self.personKey) })
            .union(try state(Set<String>.self, for: Self.forgottenPeople) ?? [])

        var events: [String: (name: String, items: [Resource])] = [:]
        if scope.readableSources.contains(.nativeCalendar) {
            for event in try resources(SearchFilter(sources: [.nativeCalendar]))
            where event.details["canceled"] != "true" && event.details["declined"] != "true" {
                let names = (event.details["people"] ?? "").split(separator: "\n").map(String.init)
                for name in names where !name.contains("@") {
                    let key = Self.personKey(name)
                    guard !key.isEmpty, !taken.contains(key) else { continue }
                    events[key, default: (name, [])].items.append(event)
                }
            }
        }
        let known = events.filter { $0.value.items.count > 1 }
            .sorted { ($1.value.items.count, $0.key) < ($0.value.items.count, $1.key) }.prefix(limit)

        var kept: Set<Memory.ID> = []
        for (key, person) in known {
            func distance(_ event: Resource) -> TimeInterval { abs((event.created ?? .distantPast).timeIntervalSince(now)) }
            // One of each repeating event, the one closest to today.
            let distinct = Dictionary(grouping: person.items, by: \.title).values
                .compactMap { $0.min { distance($0) < distance($1) } }.sorted { distance($0) < distance($1) }
            let mentions = try mentions(of: key, scope: scope)
            var text = "\(person.name) shares “\(distinct[0].title)”"
            if distinct.count > 1 { text += distinct.count == 2 ? " and 1 other event" : " and \(distinct.count - 1) other events" }
            text += " with you"
            if !mentions.isEmpty { text += ", and is named in \(mentions.count == 1 ? "1 file or photo" : "\(mentions.count) files or photos")" }
            text += "."

            let previous = old.first { $0.kind == .inferred && $0.person.map(Self.personKey) == key }
            var memory = previous ?? Memory(kind: .inferred, text: "", person: person.name)
            memory.confidence = person.items.count > 2 || !mentions.isEmpty ? .likely : .possible
            memory.evidence = distinct.prefix(5).map(\.reference) + mentions
            if memory.text != text { memory.updated = now }
            memory.text = text
            if memory != previous { try save(memory) }
            kept.insert(memory.id)
        }
        for memory in old where memory.kind == .inferred && !kept.contains(memory.id) { try removeMemory(memory.id) }
    }

    /// Files and photos with the full name in them. A first name alone matches too much.
    private func mentions(of key: String, scope: AccessScope) throws -> [ResourceReference] {
        let sources = scope.readableSources.intersection([.files, .photos])
        guard key.contains(" "), !sources.isEmpty else { return [] }
        return try db.query(
            """
            SELECT DISTINCT r.source, r.account, r.identifier FROM words w
            JOIN chunks c ON c.id = w.rowid JOIN resources r ON r.id = c.resource_id
            WHERE words MATCH ? AND r.source IN (\(sources.map { "'\($0.rawValue)'" }.sorted().joined(separator: ",")))
            ORDER BY r.created DESC LIMIT 5
            """, [.text("\"\(key)\"")]
        ) { row in
            SourceKind(rawValue: row.string(0)).map { ResourceReference(source: $0, account: row.string(1), identifier: row.string(2)) }
        }.compactMap(\.self)
    }
}

extension Memory {
    /// Facts always count. A guess about a person only matters when they come up.
    func isRelevant(to question: String) -> Bool {
        guard let person, kind == .inferred else { return true }
        let words = Set(Library.personKey(question).split(separator: " "))
        return Library.personKey(person).split(separator: " ").contains { $0.count > 2 && words.contains($0) }
    }
}

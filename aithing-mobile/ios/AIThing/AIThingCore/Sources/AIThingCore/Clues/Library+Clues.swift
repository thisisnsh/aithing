import Foundation

extension Library {
    static let clueSchema = """
        CREATE TABLE clues (
            id TEXT PRIMARY KEY, thing TEXT NOT NULL, grouped TEXT, expires REAL, body BLOB NOT NULL);
        CREATE TABLE clue_choices (
            first TEXT NOT NULL, second TEXT NOT NULL, together INTEGER NOT NULL, by_user INTEGER NOT NULL,
            created REAL NOT NULL, PRIMARY KEY (first, second));
        CREATE TABLE clue_reads (
            source TEXT NOT NULL, account TEXT NOT NULL, identifier TEXT NOT NULL, revision TEXT NOT NULL,
            by_model INTEGER NOT NULL, created REAL NOT NULL, PRIMARY KEY (source, account, identifier));
        PRAGMA user_version = 2;
        """

    // MARK: Clues

    /// Everything a Thing noticed. What it no longer reports is dropped.
    public func replaceClues(_ clues: [Clue], of thing: ThingID) throws {
        let ids = Set(clues.map(\.id))
        let old = try db.query("SELECT id FROM clues WHERE thing = ?", [.text(thing.rawValue)]) { $0.string(0) }
        try db.transaction {
            for id in old where !ids.contains(id) { try dropClue(id) }
            for clue in clues { try write(clue) }
        }
    }

    /// Adds clues or brings them up to date, for a Thing that reads a little at a time.
    public func save(_ clues: [Clue]) throws {
        try db.transaction { for clue in clues { try write(clue) } }
    }

    public func dropClues(_ ids: [Clue.ID]) throws { for id in ids { try dropClue(id) } }

    private func write(_ clue: Clue) throws {
        var clue = clue
        if let old = try db.query("SELECT body FROM clues WHERE id = ?", [.text(clue.id)], { try? JSONDecoder().decode(Clue.self, from: $0.data(0)) }).first ?? nil {
            clue.found = min(old.found, clue.found)
            if clue == old { return }
        }
        try db.execute(
            """
            INSERT INTO clues (id, thing, expires, body) VALUES (?, ?, ?, ?)
            ON CONFLICT (id) DO UPDATE SET expires = excluded.expires, body = excluded.body
            """,
            [.text(clue.id), .text(clue.thing.rawValue), SQLValue(clue.expires), .blob(try JSONEncoder().encode(clue))])
    }

    private func dropClue(_ id: Clue.ID) throws { try db.execute("DELETE FROM clues WHERE id = ?", [.text(id)]) }

    /// Clues of Things that are on, from items that may be read right now.
    public func clues(scope: AccessScope, now: Date = .now) throws -> [Clue] {
        let readable = scope.readableSources
        return try db.query("SELECT body FROM clues WHERE expires IS NULL OR expires > ? ORDER BY id", [SQLValue(now)]) {
            try? JSONDecoder().decode(Clue.self, from: $0.data(0))
        }.compactMap(\.self).filter { scope.enabledThings.contains($0.thing) && $0.items.allSatisfy { readable.contains($0.source) } }
    }

    /// Google's terms limit how long anything may be kept. Whoever still needs a clue has read
    /// its item again by then.
    public func dropExpiredClues(now: Date = .now) throws {
        try db.execute("DELETE FROM clues WHERE expires IS NOT NULL AND expires <= ?", [SQLValue(now)])
        let limit = now.addingTimeInterval(-Google.longestRetention), old = SQLValue(limit)
        let known = Set(try db.query("SELECT id FROM clues") { $0.string(0) })
        try keepPutAway { $1 > limit || known.contains($0) }
        // What the user decided about something from an account may not outlast it either.
        try forgetEvidence(decidedBefore: limit, where: \.source.isLive)
        try db.execute("DELETE FROM clue_reads WHERE created <= ?", [old])
        try db.execute("DELETE FROM clue_choices WHERE created <= ? AND (first NOT IN (SELECT id FROM clues) OR second NOT IN (SELECT id FROM clues))", [old])
    }

    /// Removes what came from these items, wherever it was noted.
    func forgetClues(where matches: (ResourceReference) -> Bool) throws {
        clueDetails = clueDetails.filter { !matches($0.key) }
        for (id, body) in try db.query("SELECT id, body FROM clues", [], { ($0.string(0), $0.data(1)) }) {
            guard var clue = try? JSONDecoder().decode(Clue.self, from: body), clue.items.contains(where: matches) else { continue }
            clue.items.removeAll(where: matches)
            if clue.items.isEmpty {
                try dropClue(id)
                try keepPutAway { kept, _ in kept != id }
                try db.execute("DELETE FROM clue_choices WHERE first = ? OR second = ?", [.text(id), .text(id)])
            } else {
                try db.execute("UPDATE clues SET body = ? WHERE id = ?", [.blob(try JSONEncoder().encode(clue)), .text(id)])
            }
        }
    }

    /// Nothing from an account may stay once its access has ended.
    public func forgetClues(from sources: Set<SourceKind>, account: String) throws {
        try forgetClues { sources.contains($0.source) && $0.account == account }
        try forgetEvidence { sources.contains($0.source) && $0.account == account }
        for source in sources {
            try db.execute("DELETE FROM clue_reads WHERE source = ? AND account = ?", [.text(source.rawValue), .text(account)])
        }
    }

    /// Deletes what came from any account that isn't among these.
    public func keepClues(only connected: [(source: SourceKind, account: String)]) throws {
        func isGone(_ item: ResourceReference) -> Bool {
            item.source.isLive && !connected.contains { $0.source == item.source && $0.account == item.account }
        }
        try forgetClues(where: isGone)
        for (source, account) in try db.query("SELECT DISTINCT source, account FROM clue_reads", [], { ($0.string(0), $0.string(1)) }) {
            guard let kind = SourceKind(rawValue: source), !isGone(.init(source: kind, account: account, identifier: "")) else {
                try db.execute("DELETE FROM clue_reads WHERE source = ? AND account = ?", [.text(source), .text(account)])
                continue
            }
        }
    }

    /// Everything that was noted while reading an account, on its own or by hand.
    public func forgetClues(from source: SourceKind) throws {
        try forgetClues { $0.source == source }
        try forgetEvidence { $0.source == source }
        try db.execute("DELETE FROM clue_reads WHERE source = ?", [.text(source.rawValue)])
    }

    /// What the text of an item says, if it was read since the launch and hasn't changed.
    func knownDetails(of item: Resource) -> ClueDetails? {
        clueDetails[item.reference].flatMap { $0.revision == item.revision ? $0.details : nil }
    }

    func keep(_ details: ClueDetails, of item: Resource) { clueDetails[item.reference] = (item.revision, details) }

    // MARK: Items that were looked at

    /// A mark for something that was read in an account, so that it isn't fetched again. Holds
    /// no content.
    public struct ReadMark: Hashable, Sendable {
        public let item: ResourceReference
        public let revision: String
        /// Whether a model read it, or only the rules for the background.
        public let isByModel: Bool

        public init(item: ResourceReference, revision: String, isByModel: Bool) {
            self.item = item
            self.revision = revision
            self.isByModel = isByModel
        }
    }

    public func readMarks(_ source: SourceKind, account: String) throws -> [ReadMark] {
        try db.query("SELECT identifier, revision, by_model FROM clue_reads WHERE source = ? AND account = ?", [.text(source.rawValue), .text(account)]) {
            ReadMark(item: ResourceReference(source: source, account: account, identifier: $0.string(0)), revision: $0.string(1), isByModel: $0.int(2) == 1)
        }
    }

    public func mark(_ reads: [ReadMark], now: Date = .now) throws {
        try db.transaction {
            for read in reads {
                try db.execute(
                    "INSERT OR REPLACE INTO clue_reads (source, account, identifier, revision, by_model, created) VALUES (?, ?, ?, ?, ?, ?)",
                    [.text(read.item.source.rawValue), .text(read.item.account), .text(read.item.identifier), .text(read.revision),
                     .integer(read.isByModel ? 1 : 0), SQLValue(now)])
            }
        }
    }

    // MARK: Links

    public func clueChoices() throws -> [CluePair: ClueChoice] {
        let rows = try db.query("SELECT first, second, together, by_user FROM clue_choices") {
            (CluePair($0.string(0), $0.string(1)), ClueChoice(belongsTogether: $0.int(2) == 1, isByUser: $0.int(3) == 1))
        }
        return Dictionary(rows, uniquingKeysWith: { first, _ in first })
    }

    /// A model never overrules the user.
    public func choose(_ choices: [CluePair: ClueChoice], now: Date = .now) throws {
        try db.transaction {
            for (pair, choice) in choices {
                try db.execute(
                    """
                    INSERT INTO clue_choices (first, second, together, by_user, created) VALUES (?, ?, ?, ?, ?)
                    ON CONFLICT (first, second) DO UPDATE SET together = excluded.together, by_user = excluded.by_user, created = excluded.created
                    WHERE excluded.by_user >= by_user
                    """,
                    [.text(pair.first), .text(pair.second), .integer(choice.belongsTogether ? 1 : 0), .integer(choice.isByUser ? 1 : 0), SQLValue(now)])
            }
        }
    }

    /// Takes a decision back, as if nobody had made it.
    public func forgetChoices(_ pairs: [CluePair]) throws {
        try db.transaction {
            for pair in pairs { try db.execute("DELETE FROM clue_choices WHERE first = ? AND second = ?", [.text(pair.first), .text(pair.second)]) }
        }
    }

    // MARK: Put away

    private static let putAwayKey = "clues.putAway"

    /// Clues that the user is done with. They still count for links.
    public func putAwayClues() throws -> Set<Clue.ID> { Set((try state([String: Date].self, for: Self.putAwayKey) ?? [:]).keys) }

    public func putAway(_ id: Clue.ID, now: Date = .now) throws {
        var all = try state([String: Date].self, for: Self.putAwayKey) ?? [:]
        all[id] = now
        try setState(all, for: Self.putAwayKey)
    }

    public func bringBack(_ id: Clue.ID) throws { try keepPutAway { kept, _ in kept != id } }

    private func keepPutAway(where isKept: (Clue.ID, Date) -> Bool) throws {
        guard let all = try state([String: Date].self, for: Self.putAwayKey), !all.isEmpty else { return }
        try setState(all.filter(isKept), for: Self.putAwayKey)
    }

    // MARK: Groups

    private struct SavedName: Codable { let name: String; let clues: [Clue.ID] }
    private static let linkNames = "links.names"

    /// Works out what belongs together, and offers what is worth a look on Home.
    @discardableResult
    public func link(scope: AccessScope, now: Date = .now) throws -> [LinkedGroup] {
        try dropExpiredClues(now: now)
        let known = Dictionary(try db.query("SELECT id, grouped FROM clues WHERE grouped IS NOT NULL") { ($0.string(0), $0.string(1)) }, uniquingKeysWith: { first, _ in first })
        var groups = Linker(try clues(scope: scope, now: now), choices: try clueChoices()).groups(known: known)
        let names = try state([String: SavedName].self, for: Self.linkNames) ?? [:]
        for index in groups.indices { groups[index].name = names[groups[index].id]?.name }
        try db.transaction {
            for group in groups where group.isSure {
                for clue in group.clues where known[clue.id] != group.id {
                    try db.execute("UPDATE clues SET grouped = ? WHERE id = ?", [.text(group.id), .text(clue.id)])
                }
            }
        }
        try replacePending(groups.filter { $0.isWorthShowing(now: now) }.map { $0.suggestion(things: scope.things, now: now) }, of: [.linked])
        return groups
    }

    /// Keeps a name for as long as the group is about the same clues.
    public func name(_ group: LinkedGroup, _ name: String) throws {
        var names = try state([String: SavedName].self, for: Self.linkNames) ?? [:]
        names[group.id] = SavedName(name: name, clues: group.clues.map(\.id))
        let existing = Set(try db.query("SELECT DISTINCT grouped FROM clues WHERE grouped IS NOT NULL") { $0.string(0) })
        try setState(names.filter { existing.contains($0.key) || $0.key == group.id }, for: Self.linkNames)
    }

    /// Whether the name fits what is in the group now.
    public func hasName(_ group: LinkedGroup) throws -> Bool {
        guard let saved = try state([String: SavedName].self, for: Self.linkNames)?[group.id] else { return false }
        return Set(saved.clues).isSuperset(of: group.clues.filter { !$0.items.allSatisfy { $0.source == .photos } }.map(\.id))
    }
}

extension SuggestionKind {
    /// Clues that belong together. From no Thing in particular.
    public static let linked = SuggestionKind(rawValue: "linked")
}

extension LinkedGroup {
    /// "Calendar, Mail, and Photos", in the order of the app.
    public func sources(in registry: ThingRegistry) -> String {
        registry.contracts.filter { things.contains($0.id) }.map(\.name).formatted(.list(type: .and))
    }

    func suggestion(things: ThingRegistry, now: Date) -> Suggestion {
        Suggestion(
            key: "linked|\(id)", kind: .linked, title: title(now: now), reason: "Linked from \(sources(in: things))",
            confidence: .likely, evidence: items)
    }

    /// Whether an offer comes from this group.
    public func matches(_ offer: Offer) -> Bool { offer.suggestions.contains { $0.key == "linked|\(id)" } }

    /// Offers about items of this group, which its page shows instead of Home.
    public func joined(_ offers: [Offer], in registry: ThingRegistry) -> [Offer] {
        let own = Set(items)
        return offers.filter { offer in
            guard let join = offer.feature.flatMap({ registry.feature($0)?.feature.joinsLinks }), let first = offer.items.first else { return false }
            return switch join {
            case .all: own.isSuperset(of: offer.items)
            case .first: own.contains(first)
            }
        }
    }
}

extension [Offer] {
    /// Two Things can find the same date in one document, such as when a bill is due. The first
    /// one, which matters more, is enough.
    public func withoutRepeats(calendar: Calendar = .current) -> [Offer] {
        var known: [(tool: ToolID, day: Date, items: Set<ResourceReference>)] = []
        return filter { offer in
            guard let draft = offer.draft, let start = draft.date("start") else { return true }
            let day = calendar.startOfDay(for: start), items = Set(offer.items)
            if known.contains(where: { $0.tool == draft.call.tool && $0.day == day && !$0.items.isDisjoint(with: items) }) { return false }
            known.append((draft.call.tool, day, items))
            return true
        }
    }

    /// For Home: one line for a group, without those that are part of it.
    public func withoutJoined(_ groups: [LinkedGroup], in registry: ThingRegistry) -> [Offer] {
        let shown = groups.filter { group in contains(where: group.matches) }
        let joined = Set(shown.flatMap { $0.joined(self, in: registry) }.map(\.id))
        return filter { !joined.contains($0.id) }
    }
}

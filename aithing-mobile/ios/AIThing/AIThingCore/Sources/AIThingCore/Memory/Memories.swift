import Foundation

public struct Memory: Identifiable, Hashable, Codable, Sendable {
    public enum Kind: String, Codable, Sendable {
        /// Stated or confirmed by the user.
        case confirmed
        /// A guess from behavior or content. Always shown as one.
        case inferred
    }

    public let id: UUID
    public var kind: Kind
    public var text: String
    public var confidence: Confidence
    public var evidence: [ResourceReference]
    /// Who this is about, if it was worked out from what they share with the user.
    public var person: String?
    public let created: Date
    public var updated: Date

    public init(
        id: UUID = UUID(), kind: Kind, text: String, confidence: Confidence = .certain,
        evidence: [ResourceReference] = [], person: String? = nil, created: Date = .now, updated: Date = .now
    ) {
        self.id = id
        self.kind = kind
        self.text = text
        self.confidence = confidence
        self.evidence = evidence
        self.person = person
        self.created = created
        self.updated = updated
    }
}

extension Library {
    public func save(_ memory: Memory) throws {
        try db.execute(
            "INSERT OR REPLACE INTO memories (id, updated, body) VALUES (?, ?, ?)",
            [.text(memory.id.uuidString), SQLValue(memory.updated), .blob(try JSONEncoder().encode(memory))])
    }

    public func memories() throws -> [Memory] {
        try db.query("SELECT body FROM memories ORDER BY updated DESC") {
            try? JSONDecoder().decode(Memory.self, from: $0.data(0))
        }.compactMap(\.self)
    }

    /// A person the user removes isn't suggested again.
    public func deleteMemory(_ id: Memory.ID) throws {
        if let person = try memories().first(where: { $0.id == id })?.person {
            let forgotten = try state(Set<String>.self, for: Self.forgottenPeople) ?? []
            try setState(forgotten.union([Self.personKey(person)]), for: Self.forgottenPeople)
        }
        try removeMemory(id)
    }

    func removeMemory(_ id: Memory.ID) throws {
        try db.execute("DELETE FROM memories WHERE id = ?", [.text(id.uuidString)])
    }

    public func deleteAllMemories() throws {
        try db.execute("DELETE FROM memories")
        try setState(Set<String>?.none, for: Self.forgottenPeople)
    }

    /// Notes a repeated choice, such as accepting albums. Never replaces something
    /// the user stated.
    public func inferPreferences() throws {
        let profile = try feedback()
        let descriptions: [SuggestionKind: String] = [
            .album: "photo albums", .fileName: "clearer file names", .duplicatePhotos: "removing duplicate photos",
            .newEvent: "adding events found in documents", .similarPhotos: "tidying similar photos",
        ]
        for (kind, subject) in descriptions {
            let yes = profile.accepted[kind] ?? 0, no = profile.dismissed[kind] ?? 0
            let text = yes >= 3 && yes >= no * 3 ? "Usually accepts suggestions for \(subject)."
                : no >= 3 && no >= yes * 3 ? "Usually dismisses suggestions for \(subject)." : nil
            let old = try memories().filter { $0.kind == .inferred && $0.text.hasSuffix("suggestions for \(subject).") }
            if old.map(\.text) == [text].compactMap(\.self) { continue }
            for memory in old { try removeMemory(memory.id) }
            if let text { try save(Memory(kind: .inferred, text: text, confidence: .likely)) }
        }
    }

    /// A documented JSON file of what the user owns. Google-derived items and
    /// credentials are never part of it (PI-09).
    public func exportPersonalData() throws -> Data {
        struct Export: Encodable {
            let format = "aithing.personal-intelligence"
            let version = 1
            let exported = Date.now
            let memories: [Memory]
            let conversations: [Conversation]
            let customThings: [CustomThing]
        }
        func isExportable(_ evidence: [ResourceReference]) -> Bool {
            !evidence.contains { $0.source.isGoogleDerived }
        }
        let conversations = try conversations().map { conversation in
            var copy = conversation
            // Later messages may repeat what an answer from Google said, so those go too.
            copy.messages = Array(try messages(in: conversation.id).prefix { isExportable($0.evidence) })
            return copy
        }
        let customThings = try customThings().map { thing in
            var copy = thing
            if let run = thing.lastRun, !isExportable(run.evidence) { copy.lastRun = nil }
            return copy
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(Export(
            memories: try memories().filter { isExportable($0.evidence) },
            conversations: conversations, customThings: customThings))
    }
}

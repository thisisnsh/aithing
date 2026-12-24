import Foundation

public struct ChatMessage: Identifiable, Hashable, Codable, Sendable {
    public enum Role: String, Codable, Sendable { case user, assistant }

    public let id: UUID
    public let role: Role
    public var text: String
    public var evidence: [ResourceReference]
    /// Which model wrote this and where it ran (UX-07, XT-09).
    public var model: String?
    public var environment: ExecutionEnvironment?
    /// The provider that received this conversation. Nil for on-device answers.
    public var provider: String?
    /// Sources that were on but couldn't be used for this answer.
    public var missing: [SourceKind]
    public var failure: String?
    /// The user's own Thing that wrote this, where any changes it proposes are waiting.
    public var thing: CustomThing.ID?
    /// How many photos went with a question. The photos themselves aren't kept.
    public var photos: Int?
    /// What an answer about a photo rests on.
    public var basis: PhotoBasis?
    /// Where the answer was looked for. Nil if nothing was searched, or if it wasn't kept yet.
    public var searched: [SourceKind]?
    /// Changes that follow from the answer. Approving them is up to the user.
    public var changes: [CustomThing.Change]?
    public let created: Date

    public init(
        id: UUID = UUID(), role: Role, text: String, evidence: [ResourceReference] = [],
        model: String? = nil, environment: ExecutionEnvironment? = nil, provider: String? = nil,
        missing: [SourceKind] = [], failure: String? = nil, created: Date = .now
    ) {
        self.id = id
        self.role = role
        self.text = text
        self.evidence = evidence
        self.model = model
        self.environment = environment
        self.provider = provider
        self.missing = missing
        self.failure = failure
        self.created = created
    }
}

public struct Conversation: Identifiable, Hashable, Codable, Sendable {
    public let id: UUID
    public var title: String
    public var updated: Date
    /// Nil uses the model assigned to chat.
    public var model: ModelID?
    public var messages: [ChatMessage] = []

    public init(id: UUID = UUID(), title: String = "", updated: Date = .now, model: ModelID? = nil) {
        self.id = id
        self.title = title
        self.updated = updated
        self.model = model
    }
}

/// Something that happened: a change to the user's data, or data sent off the device.
/// Holds what is needed to account for it, not the content itself (PS-10, IE-10).
public struct ActivityEntry: Hashable, Codable, Sendable, Identifiable {
    public enum Kind: String, Codable, Sendable { case action, disclosure, workflow }
    public enum Outcome: String, Codable, Sendable { case succeeded, partial, failed }

    public let id: UUID
    public let kind: Kind
    public let outcome: Outcome
    public let summary: String
    public let detail: String?
    public let tools: [ToolID]
    public let sources: [SourceKind]
    public let model: String?
    public let created: Date
    /// What reverses the change. Nil if nothing can, or not anymore.
    public internal(set) var undo: ActionDraft?
    /// Nil in older entries.
    public internal(set) var isUndone: Bool?

    public init(
        kind: Kind, outcome: Outcome, summary: String, detail: String? = nil,
        tools: [ToolID] = [], sources: [SourceKind] = [], model: String? = nil, created: Date = .now, undo: ActionDraft? = nil
    ) {
        id = UUID()
        self.undo = undo
        self.kind = kind
        self.outcome = outcome
        self.summary = summary
        self.detail = detail
        self.tools = tools
        self.sources = sources
        self.model = model
        self.created = created
    }
}

extension Library {
    public func save(_ conversation: Conversation) throws {
        try db.execute(
            """
            INSERT INTO conversations (id, title, updated, model) VALUES (?, ?, ?, ?)
            ON CONFLICT (id) DO UPDATE SET title = excluded.title, updated = excluded.updated, model = excluded.model
            """,
            [.text(conversation.id.uuidString), .text(conversation.title),
             SQLValue(conversation.updated), SQLValue(conversation.model?.rawValue)])
    }

    public func save(_ message: ChatMessage, in conversation: Conversation.ID) throws {
        try db.execute(
            "INSERT OR REPLACE INTO messages (id, conversation, created, body) VALUES (?, ?, ?, ?)",
            [.text(message.id.uuidString), .text(conversation.uuidString),
             SQLValue(message.created), .blob(try JSONEncoder().encode(message))])
    }

    public func conversations() throws -> [Conversation] {
        try db.query("SELECT id, title, updated, model FROM conversations ORDER BY updated DESC") {
            Conversation(
                id: UUID(uuidString: $0.string(0)) ?? UUID(), title: $0.string(1),
                updated: $0.date(2) ?? .now, model: $0.optionalString(3).map(ModelID.init))
        }
    }

    public func messages(in conversation: Conversation.ID) throws -> [ChatMessage] {
        try db.query(
            "SELECT body FROM messages WHERE conversation = ? ORDER BY created",
            [.text(conversation.uuidString)]) { try? JSONDecoder().decode(ChatMessage.self, from: $0.data(0)) }
            .compactMap(\.self)
    }

    /// Chats with all of these words in the title or in one message.
    public func conversations(matching text: String) throws -> [Conversation] {
        let words = text.split(whereSeparator: \.isWhitespace)
        let all = try conversations()
        guard !words.isEmpty else { return all }
        func matches(_ text: String) -> Bool { words.allSatisfy { text.localizedStandardContains($0) } }
        return try all.filter { try matches($0.title) || messages(in: $0.id).contains { matches($0.text) } }
    }

    public func deleteConversation(_ id: Conversation.ID) throws {
        try db.execute("DELETE FROM conversations WHERE id = ?", [.text(id.uuidString)])
    }

    public func deleteAllConversations() throws {
        try db.execute("DELETE FROM conversations")
    }

    /// Applies the history setting. Nil keeps everything.
    public func pruneHistory(olderThan days: Int?, now: Date = .now) throws {
        guard let days else { return }
        let cutoff = SQLValue(now.addingTimeInterval(-Double(days) * 86_400))
        try db.execute("DELETE FROM conversations WHERE updated < ?", [cutoff])
        try db.execute("DELETE FROM activity WHERE created < ?", [cutoff])
    }

    /// Removes everything that was written from a live source: whole conversations,
    /// because later messages may repeat it, and results of custom Things. Runs when a
    /// source is disconnected, and for content older than the source's terms allow.
    /// With an `account`, what came from another one stays.
    public func forgetAnswers(from sources: Set<SourceKind>, account: String? = nil, before cutoff: Date = .distantFuture) throws {
        func isAffected(_ evidence: [ResourceReference], _ date: Date) -> Bool {
            date < cutoff && evidence.contains { item in
                // An empty account means it wasn't known, so that goes too.
                sources.contains(item.source) && (account == nil || item.account == account || item.account.isEmpty)
            }
        }
        for conversation in try conversations()
        where try messages(in: conversation.id).contains(where: { isAffected($0.evidence, $0.created) }) {
            try deleteConversation(conversation.id)
        }
        for var thing in try customThings() {
            guard let run = thing.lastRun, isAffected(run.shown, run.date) else { continue }
            thing.lastRun = nil
            try save(thing)
        }
    }

    public func record(_ entry: ActivityEntry) throws {
        try db.execute(
            "INSERT INTO activity (created, body) VALUES (?, ?)",
            [SQLValue(entry.created), .blob(try JSONEncoder().encode(entry))])
    }

    public func activity(limit: Int = 200) throws -> [ActivityEntry] {
        try db.query(
            "SELECT body FROM activity ORDER BY created DESC, id DESC LIMIT ?", [.integer(Int64(limit))]
        ) { try? JSONDecoder().decode(ActivityEntry.self, from: $0.data(0)) }.compactMap(\.self)
    }

    /// The change was taken back, so its record says so and doesn't offer it again.
    public func settleUndo(_ undo: ActionDraft) throws {
        let rows = try db.query("SELECT id, body FROM activity") { ($0.int(0), try? JSONDecoder().decode(ActivityEntry.self, from: $0.data(1))) }
        for (id, entry) in rows {
            guard var entry, entry.undo == undo else { continue }
            entry.undo = nil
            entry.isUndone = true
            try db.execute("UPDATE activity SET body = ? WHERE id = ?", [.blob(try JSONEncoder().encode(entry)), .integer(id)])
        }
    }

    public func deleteActivity() throws {
        try db.execute("DELETE FROM activity")
    }
}

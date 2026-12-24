import Foundation

/// What a suggestion is about. Each Thing has its own kinds, and the database keeps them, so
/// one from a Thing that is gone still loads.
public struct SuggestionKind: RawRepresentable, Hashable, Codable, Sendable {
    public let rawValue: String

    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    /// From one of the user's own Things.
    public static let custom = SuggestionKind(rawValue: "custom")
}

public enum Confidence: Int, Codable, Sendable, Comparable {
    case possible, likely, certain

    public static func < (a: Confidence, b: Confidence) -> Bool { a.rawValue < b.rawValue }
}

public struct Suggestion: Identifiable, Hashable, Codable, Sendable {
    public enum Status: String, Codable, Sendable {
        case pending, accepted, dismissed
        /// Looked at in a review and left as it is. Doesn't count against its kind.
        case kept
    }

    public let id: UUID
    /// The same idea about the same items always has the same key, so it is offered
    /// once and stays dismissed (PR-03, CA-11).
    public let key: String
    public let kind: SuggestionKind
    public let title: String
    /// Why this is being suggested, in terms the user can check.
    public let reason: String
    public let confidence: Confidence
    public let evidence: [ResourceReference]
    /// Nil when there is nothing to change, such as for a calendar conflict.
    public let action: ActionDraft?
    public let created: Date
    /// When it stops being useful, such as the start of an event. Nil if it can wait.
    public let due: Date?

    public init(
        id: UUID = UUID(), key: String, kind: SuggestionKind, title: String, reason: String,
        confidence: Confidence, evidence: [ResourceReference], action: ActionDraft? = nil,
        created: Date = .now, due: Date? = nil
    ) {
        self.id = id
        self.key = key
        self.kind = kind
        self.title = title
        self.reason = reason
        self.confidence = confidence
        self.evidence = evidence
        self.action = action
        self.created = created
        self.due = due
    }
}

/// Learns from answers to suggestions by counting them. No model is trained (PI-05).
public struct FeedbackProfile: Equatable, Sendable {
    public var accepted: [SuggestionKind: Int] = [:]
    public var dismissed: [SuggestionKind: Int] = [:]
    /// Dismissals since a kind was last accepted.
    public var dismissedInARow: [SuggestionKind: Int] = [:]

    public init() {}

    /// 1 with no history, up to 2 when always accepted, toward 0 when always dismissed.
    public func weight(_ kind: SuggestionKind) -> Double {
        let yes = Double(accepted[kind] ?? 0), no = Double(dismissed[kind] ?? 0)
        return 2 * (yes + 1) / (yes + no + 2)
    }

    /// Stops offering a kind the user keeps turning down.
    public func isSuppressed(_ kind: SuggestionKind) -> Bool {
        dismissedInARow[kind] ?? 0 >= 4
    }

    /// `importance` is how early a kind comes before anything is known about the user.
    public func rank(
        _ suggestions: [Suggestion], importance: (SuggestionKind) -> Double = { _ in 1 }, now: Date = .now
    ) -> [Suggestion] {
        suggestions.filter { !isSuppressed($0.kind) }
            .map { suggestion -> (Suggestion, Double) in
                let days = max(0, now.timeIntervalSince(suggestion.created) / 86_400)
                let certainty = 0.6 + 0.2 * Double(suggestion.confidence.rawValue)
                return (suggestion, importance(suggestion.kind) * certainty * weight(suggestion.kind) / (1 + days / 14))
            }
            .sorted { $0.1 > $1.1 }
            .map(\.0)
    }
}

extension Library {
    /// Adds new suggestions and drops pending ones that no longer hold. Anything
    /// already decided keeps its decision.
    public func replacePending(_ suggestions: [Suggestion], of kinds: Set<SuggestionKind>) throws {
        let keys = Set(suggestions.map(\.key))
        try db.transaction {
            let pending = try db.query(
                "SELECT key, kind FROM suggestions WHERE status = 'pending'"
            ) { ($0.string(0), SuggestionKind(rawValue: $0.string(1))) }
            for (key, kind) in pending where kinds.contains(kind) && !keys.contains(key) {
                try db.execute("DELETE FROM suggestions WHERE key = ?", [.text(key)])
            }
            for new in suggestions {
                // The same idea can cover more items than last time. It keeps its place.
                let old = try db.query(
                    "SELECT body FROM suggestions WHERE key = ? AND status = 'pending'", [.text(new.key)]
                ) { try? JSONDecoder().decode(Suggestion.self, from: $0.data(0)) }.first ?? nil
                let suggestion = old.map {
                    Suggestion(
                        id: $0.id, key: new.key, kind: new.kind, title: new.title, reason: new.reason,
                        confidence: new.confidence, evidence: new.evidence, action: new.action, created: $0.created, due: new.due)
                } ?? new
                try db.execute(
                    """
                    INSERT INTO suggestions (id, key, kind, status, created, body) VALUES (?, ?, ?, 'pending', ?, ?)
                    ON CONFLICT (key) DO UPDATE SET body = excluded.body WHERE status = 'pending'
                    """,
                    [.text(suggestion.id.uuidString), .text(suggestion.key), .text(suggestion.kind.rawValue),
                     SQLValue(suggestion.created), .blob(try JSONEncoder().encode(suggestion))])
            }
        }
    }

    /// Pending suggestions whose sources may all be read right now, best first.
    public func pendingSuggestions(scope: AccessScope, usesFeedback: Bool = true, now: Date = .now) throws -> [Suggestion] {
        let all = try db.query("SELECT body FROM suggestions WHERE status = 'pending'") {
            try? JSONDecoder().decode(Suggestion.self, from: $0.data(0))
        }.compactMap(\.self)
        let readable = scope.readableSources
        let visible = all.filter { suggestion in
            // One of a Thing that is off waits until it's on again.
            (scope.things.thing(for: suggestion.kind).map { scope.enabledThings.contains($0.id) } ?? true)
                && suggestion.evidence.allSatisfy { readable.contains($0.source) } && suggestion.due.map { $0 > now } ?? true
        }
        return (usesFeedback ? try feedback() : FeedbackProfile()).rank(visible, importance: scope.things.importance)
    }

    /// What the user turned down lately, newest first, so it can be brought back.
    public func dismissedSuggestions(scope: AccessScope, limit: Int = 50) throws -> [Suggestion] {
        let readable = scope.readableSources
        return try db.query(
            "SELECT body FROM suggestions WHERE status = 'dismissed' ORDER BY decided DESC LIMIT ?", [.integer(Int64(limit))]
        ) { try? JSONDecoder().decode(Suggestion.self, from: $0.data(0)) }
            .compactMap(\.self).filter { $0.evidence.allSatisfy { readable.contains($0.source) } }
    }

    public func decide(_ id: Suggestion.ID, _ status: Suggestion.Status) throws { try decide([id: status]) }

    /// One decision about everything behind an offer.
    public func decide(_ decisions: [Suggestion.ID: Suggestion.Status], now: Date = .now) throws {
        try db.transaction {
            for (id, status) in decisions {
                try db.execute(
                    "UPDATE suggestions SET status = ?, decided = ? WHERE id = ?",
                    [.text(status.rawValue), SQLValue(status == .pending ? nil : now), .text(id.uuidString)])
            }
        }
    }

    /// Turning down thirty groups of copies with one tap counts once, not thirty times.
    public func feedback() throws -> FeedbackProfile {
        var profile = FeedbackProfile()
        _ = try db.query(
            "SELECT kind, status FROM suggestions WHERE status IN ('accepted', 'dismissed') GROUP BY kind, status, decided ORDER BY decided"
        ) { row in
            let kind = SuggestionKind(rawValue: row.string(0))
            if row.string(1) == Suggestion.Status.accepted.rawValue {
                profile.accepted[kind, default: 0] += 1
                profile.dismissedInARow[kind] = 0
            } else {
                profile.dismissed[kind, default: 0] += 1
                profile.dismissedInARow[kind, default: 0] += 1
            }
        }
        return profile
    }

    /// Forgets every past answer, so suggestions start fresh.
    public func resetFeedback() throws {
        try db.execute("DELETE FROM suggestions WHERE status != 'pending'")
    }

    /// Deletes what the user decided long ago about items that may not be kept.
    func forgetEvidence(decidedBefore date: Date, where matches: (ResourceReference) -> Bool) throws {
        for (id, body) in try db.query("SELECT id, body FROM suggestions WHERE status != 'pending' AND decided <= ?", [SQLValue(date)], { ($0.string(0), $0.data(1)) }) {
            guard let suggestion = try? JSONDecoder().decode(Suggestion.self, from: body), suggestion.evidence.contains(where: matches) else { continue }
            try db.execute("DELETE FROM suggestions WHERE id = ?", [.text(id)])
        }
    }

    func forgetEvidence(where matches: (ResourceReference) -> Bool) throws {
        let rows = try db.query("SELECT id, body FROM suggestions") { ($0.string(0), $0.data(1)) }
        for (id, body) in rows {
            guard let suggestion = try? JSONDecoder().decode(Suggestion.self, from: body),
                  suggestion.evidence.contains(where: matches) else { continue }
            // A decision about a deleted file is still a lesson. One about an account that was
            // disconnected goes with it.
            let isLive = suggestion.evidence.contains { $0.source.isLive && matches($0) }
            try db.execute("DELETE FROM suggestions WHERE id = ?\(isLive ? "" : " AND status = 'pending'")", [.text(id)])
        }
        for memory in try memories() where memory.kind == .inferred {
            let remaining = memory.evidence.filter { !matches($0) }
            if remaining.count == memory.evidence.count { continue }
            // An assumption with nothing left behind it is dropped (PI-06).
            if remaining.isEmpty {
                try removeMemory(memory.id)
            } else {
                var updated = memory
                updated.evidence = remaining
                try save(updated)
            }
        }
    }
}

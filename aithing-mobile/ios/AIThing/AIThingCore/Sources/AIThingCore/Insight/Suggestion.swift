import Foundation

public enum SuggestionKind: String, CaseIterable, Codable, Sendable {
    case duplicatePhotos, similarPhotos, blurryPhotos, album
    case duplicateFiles, fileName, fileGroup
    case conflict, newEvent, preparation, custom
}

public enum Confidence: Int, Codable, Sendable, Comparable {
    case possible, likely, certain

    public static func < (a: Confidence, b: Confidence) -> Bool { a.rawValue < b.rawValue }
}

public struct Suggestion: Identifiable, Hashable, Codable, Sendable {
    public enum Status: String, Codable, Sendable {
        case pending, accepted, dismissed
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

    public init(
        id: UUID = UUID(), key: String, kind: SuggestionKind, title: String, reason: String,
        confidence: Confidence, evidence: [ResourceReference], action: ActionDraft? = nil,
        created: Date = .now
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

    public func rank(_ suggestions: [Suggestion], now: Date = .now) -> [Suggestion] {
        suggestions.filter { !isSuppressed($0.kind) }
            .map { suggestion -> (Suggestion, Double) in
                let base = switch suggestion.kind {
                case .conflict, .preparation: 2.0
                case .newEvent, .custom: 1.5
                default: 1.0
                }
                let days = max(0, now.timeIntervalSince(suggestion.created) / 86_400)
                let certainty = 0.6 + 0.2 * Double(suggestion.confidence.rawValue)
                return (suggestion, base * certainty * weight(suggestion.kind) / (1 + days / 14))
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
            for (key, kind) in pending where kind.map(kinds.contains) == true && !keys.contains(key) {
                try db.execute("DELETE FROM suggestions WHERE key = ?", [.text(key)])
            }
            for suggestion in suggestions {
                try db.execute(
                    """
                    INSERT OR IGNORE INTO suggestions (id, key, kind, status, created, body)
                    VALUES (?, ?, ?, 'pending', ?, ?)
                    """,
                    [.text(suggestion.id.uuidString), .text(suggestion.key), .text(suggestion.kind.rawValue),
                     SQLValue(suggestion.created), .blob(try JSONEncoder().encode(suggestion))])
            }
        }
    }

    /// Pending suggestions whose sources may all be read right now, best first.
    public func pendingSuggestions(scope: AccessScope, usesFeedback: Bool = true) throws -> [Suggestion] {
        let all = try db.query("SELECT body FROM suggestions WHERE status = 'pending'") {
            try? JSONDecoder().decode(Suggestion.self, from: $0.data(0))
        }.compactMap(\.self)
        let readable = scope.readableSources
        let visible = all.filter { $0.evidence.allSatisfy { readable.contains($0.source) } }
        return (usesFeedback ? try feedback() : FeedbackProfile()).rank(visible)
    }

    public func decide(_ id: Suggestion.ID, _ status: Suggestion.Status) throws {
        try db.execute(
            "UPDATE suggestions SET status = ?, decided = ? WHERE id = ?",
            [.text(status.rawValue), SQLValue(status == .pending ? nil : Date.now), .text(id.uuidString)])
    }

    public func feedback() throws -> FeedbackProfile {
        var profile = FeedbackProfile()
        _ = try db.query(
            "SELECT kind, status FROM suggestions WHERE status != 'pending' ORDER BY decided"
        ) { row in
            guard let kind = SuggestionKind(rawValue: row.string(0)) else { return }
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

    func forgetEvidence(where matches: (ResourceReference) -> Bool) throws {
        let rows = try db.query("SELECT id, body FROM suggestions") { ($0.string(0), $0.data(1)) }
        for (id, body) in rows {
            guard let suggestion = try? JSONDecoder().decode(Suggestion.self, from: body),
                  suggestion.evidence.contains(where: matches) else { continue }
            try db.execute("DELETE FROM suggestions WHERE id = ? AND status = 'pending'", [.text(id)])
        }
        for memory in try memories() where memory.kind == .inferred {
            let remaining = memory.evidence.filter { !matches($0) }
            if remaining.count == memory.evidence.count { continue }
            // An assumption with nothing left behind it is dropped (PI-06).
            if remaining.isEmpty {
                try deleteMemory(memory.id)
            } else {
                var updated = memory
                updated.evidence = remaining
                try save(updated)
            }
        }
    }
}

import Foundation

public enum Autonomy: String, CaseIterable, Codable, Sendable {
    /// Read only. No suggestions that change data.
    case observe
    /// May propose changes, but can't carry them out.
    case suggest
    /// Carries out a change after the user confirms that specific change.
    case approveAndAct
}

/// A change the user is asked to approve. Everything shown in the preview is part
/// of the value, so approving it approves exactly this and nothing else.
public struct ActionProposal: Identifiable, Hashable, Sendable {
    public let id: UUID
    public let call: ToolCall
    /// The specific items affected, by source identifier.
    public let targets: [String]
    /// The effect in words, as shown to the user.
    public let effect: String
    /// Revision of the targets when the preview was built.
    public let sourceRevision: String

    public init(
        id: UUID = UUID(), call: ToolCall, targets: [String],
        effect: String, sourceRevision: String
    ) {
        self.id = id
        self.call = call
        self.targets = targets
        self.effect = effect
        self.sourceRevision = sourceRevision
    }
}

public enum ActionRefusal: Error, Equatable, LocalizedError {
    case autonomyForbidsActions
    case notApproved
    case expired
    /// The action or its targets differ from what the user approved.
    case changedSinceApproval
    case invalid(PlanViolation)

    public var errorDescription: String? {
        switch self {
        case .autonomyForbidsActions: "Changes are turned off in Privacy and Data."
        case .notApproved, .expired: "This needs your approval again."
        case .changedSinceApproval: "Something changed since you approved this. Check it again."
        case .invalid: "This change isn’t allowed right now."
        }
    }
}

/// Holds approvals and spends each one once. An action runs only if `consume`
/// returns, and adapters must call it immediately before committing (XT-05, PS-14).
public struct ApprovalLedger: Sendable {
    private struct Approval {
        let proposal: ActionProposal
        let expires: Date
    }

    private var approvals: [UUID: Approval] = [:]
    private let lifetime: TimeInterval

    public init(lifetime: TimeInterval = 10 * 60) {
        self.lifetime = lifetime
    }

    /// Call only from an explicit user confirmation, never from model output.
    public mutating func approve(_ proposal: ActionProposal, at now: Date = .now) {
        approvals[proposal.id] = Approval(
            proposal: proposal, expires: now.addingTimeInterval(lifetime))
    }

    /// `proposal` must be rebuilt from the source's current state, so that a photo
    /// or file that changed after the preview no longer matches (IE-07).
    public mutating func consume(
        _ proposal: ActionProposal,
        autonomy: Autonomy,
        registry: CapabilityRegistry,
        scope: AccessScope,
        at now: Date = .now
    ) throws(ActionRefusal) {
        // Spent on any attempt: a failed check needs a fresh look from the user.
        guard let approval = approvals.removeValue(forKey: proposal.id) else {
            throw .notApproved
        }
        guard autonomy == .approveAndAct else { throw .autonomyForbidsActions }
        guard now < approval.expires else { throw .expired }
        guard approval.proposal == proposal else { throw .changedSinceApproval }
        do {
            try registry.validate(proposal.call, in: scope)
        } catch {
            throw .invalid(error)
        }
    }

    /// Drops every outstanding approval, such as when access is revoked.
    public mutating func revokeAll() {
        approvals.removeAll()
    }
}

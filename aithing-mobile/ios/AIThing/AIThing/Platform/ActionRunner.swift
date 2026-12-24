import AIThingCore
import Foundation

/// The only way to change the user's photos, files or calendar. Each change is described
/// from the source's current state, approved, checked again and then done.
@MainActor
final class ActionRunner {
    struct Outcome {
        let message: String
        let outcome: ActivityEntry.Outcome
        /// Reverses the change, if the source allows that.
        var undo: ActionDraft?
    }

    enum Problem: Error, LocalizedError {
        case canceled, nothingLeft, albumMissing, albumChanged, eventMissing, eventExists, readOnly, sameTime, seriesDay

        var errorDescription: String? {
            switch self {
            case .canceled: "Nothing was changed."
            case .nothingLeft: "Those items aren’t available anymore."
            case .albumMissing: "That album isn’t available anymore."
            case .albumChanged: "That album has changed since. You can delete it in Photos, and its photos stay."
            case .eventMissing: "That event has changed or been deleted."
            case .eventExists: "That event is already on your calendar."
            case .sameTime: "Pick another time."
            case .seriesDay: "A repeating event can only move to another time on the same day. Change the day in Calendar, or move only this occurrence."
            case .readOnly: "That calendar can’t be changed."
            }
        }
    }

    private var ledger = ApprovalLedger()
    private let library: Library
    private let connectors: [any Connector]
    private let tools: CapabilityRegistry

    init(library: Library, connectors: [any Connector], tools: CapabilityRegistry) {
        self.library = library
        self.connectors = connectors
        self.tools = tools
    }

    private func connector(for tool: ToolID) throws -> any Connector {
        guard let source = tools.source(of: tool), let connector = connectors.first(where: { $0.source == source }) else {
            throw ActionRefusal.invalid(.unknownTool(tool))
        }
        return connector
    }

    /// Reads the source and says exactly what would happen. Called for the preview and
    /// again right before the change.
    func proposal(for draft: ActionDraft, id: UUID = UUID()) async throws -> ActionProposal {
        let change = try await connector(for: draft.call.tool).describe(draft)
        return ActionProposal(id: id, call: change.call, targets: change.targets, effect: change.effect, sourceRevision: change.revision)
    }

    /// Call only from the button that shows this proposal's effect.
    func approve(
        _ approved: ActionProposal, draft: ActionDraft, autonomy: Autonomy, scope: AccessScope, isUndo: Bool = false
    ) async throws -> Outcome {
        ledger.approve(approved)
        let current = try await proposal(for: draft, id: approved.id)
        try ledger.consume(current, autonomy: autonomy, registry: tools, scope: scope)
        let connector = try connector(for: current.call.tool)
        // What came from Google isn't kept, so the record leaves out what the change was about.
        let origin = draft.targets.first { $0.source.isLive }?.source
        let sources = [connector.source, origin].compactMap(\.self)
        do {
            let outcome = try await connector.perform(current, library)
            try? await library.record(ActivityEntry(
                kind: .action, outcome: outcome.outcome,
                summary: origin == nil ? outcome.message : "Added an event found in Google to your calendar.",
                detail: origin == nil ? current.effect : nil, tools: [current.call.tool], sources: sources,
                // Taking something back twice would only be confusing.
                undo: origin == nil && !isUndo ? outcome.undo : nil))
            return outcome
        } catch Problem.canceled {
            throw Problem.canceled
        } catch {
            try? await library.record(ActivityEntry(
                kind: .action, outcome: .failed, summary: "Couldn’t finish: \(error.localizedDescription)",
                detail: origin == nil ? current.effect : nil, tools: [current.call.tool], sources: sources))
            throw error
        }
    }

    func revokeAll() { ledger.revokeAll() }
}

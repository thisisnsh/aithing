import AIThingCore
import AIThingRuntime
import SwiftUI

/// Where data on this iPhone comes from: the permission for it, reading it, and changing it.
/// Several Things can use the same one. What lives in an account is a `LiveSource` instead,
/// which can only be searched.
@MainActor
protocol Connector {
    var source: SourceKind { get }
    /// Access comes from picking something, such as a folder, and not from a system prompt.
    var isPicked: Bool { get }
    /// How to give access, if neither a system prompt nor the file picker does it.
    var setup: ConnectorSetup? { get }
    func authorization() -> SourceAuthorization
    /// Shows the system prompt if it hasn't been answered yet.
    func request() async -> SourceAuthorization
    /// Calls back when something changed in the source, for as long as the result is kept. Nil
    /// if it can't tell. Called only once access is given.
    func observe(_ changed: @escaping @Sendable () -> Void) -> AnyObject?
    /// Brings the index up to date. Returns whether anything changed.
    func read(_ pass: ReadingPass) async throws -> Bool
    /// Whether its items are also found by what they mean. Without that, only by their words.
    var isEmbedded: Bool { get }
    /// Vectors for an item, one for each part of it. Nil if it can't be read.
    func vectors(for item: Resource, _ embedder: LocalEmbedder, _ library: Library) async throws -> [[Float]]?
    /// How many items to take at once while making vectors.
    var batch: Int { get }
    /// Work that needs everything else to be done first.
    func finish(_ pass: ReadingPass, space: EmbeddingSpace?) async throws

    /// Items that are there but couldn't be opened.
    func unreadable(_ library: Library) async throws -> Int

    /// Those that are still there, for sources where that is quick to tell.
    func existing(_ items: [ResourceReference]) -> [ResourceReference]

    /// Where an item could be moved to. Empty if it can't be moved.
    func places(for item: ResourceReference) async -> [String]

    /// Reads the source and says exactly what a change would do. Changes nothing.
    func describe(_ draft: ActionDraft) async throws -> ChangeDescription
    /// Makes a change that was approved and has just been described again.
    func perform(_ proposal: ActionProposal, _ library: Library) async throws -> ActionRunner.Outcome

    /// A small picture of an item. Nil shows a symbol.
    func picture(of item: ResourceReference, side: CGFloat) -> AnyView?
    /// The item as the app that owns it would show it. Nil if it's gone.
    func original(_ item: Resource, close: @escaping () -> Void) -> AnyView?
    /// Whether `original` comes with its own bar and close button.
    var hasOwnFrame: Bool { get }
    /// What to read, for the page of a Thing that uses this. Nil shows the permission only.
    var options: AnyView? { get }
}

/// A page of its own that explains how a source gets connected.
struct ConnectorSetup {
    let detail: String
    let button: String
    let page: @MainActor () -> AnyView
}

/// What a change would do to the source as it is now.
struct ChangeDescription {
    var call: ToolCall
    var targets: [String]
    let effect: String
    let revision: String
}

/// One look through a source. The indexer decides when it has to stop.
@MainActor
struct ReadingPass {
    let library: Library
    let checkpoint: @MainActor () throws -> Void
    let progress: @MainActor (_ done: Int, _ total: Int) async -> Void
    /// Reports something that couldn't be read, without stopping the rest.
    let problem: @MainActor (String) -> Void
}

extension Connector {
    var batch: Int { 16 }
    var isEmbedded: Bool { true }
    var isPicked: Bool { false }
    var setup: ConnectorSetup? { nil }
    func observe(_ changed: @escaping @Sendable () -> Void) -> AnyObject? { nil }
    func picture(of item: ResourceReference, side: CGFloat) -> AnyView? { nil }
    var hasOwnFrame: Bool { false }
    var options: AnyView? { nil }

    func vectors(for item: Resource, _ embedder: LocalEmbedder, _ library: Library) async throws -> [[Float]]? {
        let texts = try await library.chunkTexts(of: item.reference)
        var all: [[Float]] = []
        for start in stride(from: 0, to: texts.count, by: 16) {
            try Task.checkCancellation()
            all += try await embedder.embed(documents: texts[start..<min(start + 16, texts.count)].map { (item.title, $0) })
        }
        return all
    }

    func finish(_ pass: ReadingPass, space: EmbeddingSpace?) async throws {}
    func unreadable(_ library: Library) async throws -> Int { 0 }

    func existing(_ items: [ResourceReference]) -> [ResourceReference] { items }
    func places(for item: ResourceReference) async -> [String] { [] }

    func describe(_ draft: ActionDraft) async throws -> ChangeDescription {
        throw ActionRefusal.invalid(.unknownTool(draft.call.tool))
    }

    func perform(_ proposal: ActionProposal, _ library: Library) async throws -> ActionRunner.Outcome {
        throw ActionRefusal.invalid(.unknownTool(proposal.call.tool))
    }
}

extension [String: ArgumentValue] {
    func string(_ key: String) -> String {
        if case .string(let value)? = self[key] { value } else { "" }
    }

    func strings(_ key: String) -> [String] {
        if case .strings(let value)? = self[key] { value } else { [] }
    }

    func date(_ key: String) throws -> Date {
        if case .date(let value)? = self[key] { return value }
        throw CocoaError(.coderInvalidValue)
    }
}

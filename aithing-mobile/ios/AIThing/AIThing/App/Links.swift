import AIThingCore
import Foundation
import Observation

/// What belongs together across Things. Each Thing leaves clues, and nothing here knows what
/// any of them means.
@MainActor @Observable
final class Links {
    /// Everything that has something in common, the sure ones first.
    private(set) var groups: [LinkedGroup] = []
    private let library: Library
    private let engine: Engine
    private let scope: () -> AccessScope

    init(library: Library, engine: Engine, scope: @escaping () -> AccessScope) {
        self.library = library
        self.engine = engine
        self.scope = scope
    }

    var sure: [LinkedGroup] { groups.filter(\.isSure) }
    var possible: [LinkedGroup] { groups.filter { !$0.isSure } }

    func group(_ id: LinkedGroup.ID) -> LinkedGroup? { groups.first { $0.id == id } }
    func group(for offer: Offer) -> LinkedGroup? { groups.first { $0.matches(offer) } }

    // MARK: Finding

    /// Asks every Thing that is on for its clues. One that fails keeps the ones it had.
    func read(_ context: SuggestionContext) async {
        for thing in scope().activeThings {
            guard !Task.isCancelled, let module = Things.registry.module(thing.id) else { continue }
            if let clues = try? await module.clues(from: context) { try? await library.replaceClues(clues, of: thing.id) }
        }
    }

    /// Compares what is there now.
    func update() async { groups = (try? await library.link(scope: scope())) ?? groups }

    /// Lets the model decide about unclear pairs and find names, a few at a time.
    /// Returns whether anything is different now.
    func think(_ model: any LanguageModel) async -> Bool {
        var didChange = false
        do {
            if try await engine.settleLinks(scope: scope(), model: model) {
                await update()
                didChange = true
            }
            for group in groups.filter({ $0.isWorthShowing() }).prefix(8) where try await !library.hasName(group) {
                try await engine.nameLink(group, model: model)
                didChange = true
            }
        } catch { return didChange }
        if didChange { await update() }
        return didChange
    }

    // MARK: Deciding

    /// Takes a clue out of a group, and keeps it out.
    func separate(_ clue: Clue, from group: LinkedGroup) async {
        Usage.log(.linkDecided("separate", isSure: group.isSure))
        await choose(group.pairs(with: clue), false)
    }

    /// The user is sure about a group that the app isn't sure about.
    func join(_ group: LinkedGroup) async {
        Usage.log(.linkDecided("join", isSure: group.isSure))
        await choose(group.links.map(\.pair), true)
    }

    func add(_ guess: LinkedGroup.Guess) async {
        Usage.log(.linkDecided("add", isSure: false))
        await choose([guess.link.pair], true)
    }

    func reject(_ guess: LinkedGroup.Guess, from group: LinkedGroup) async {
        Usage.log(.linkDecided("reject", isSure: false))
        await choose(group.clues.map { CluePair($0.id, guess.id) }, false)
    }

    private func choose(_ pairs: [CluePair], _ belongsTogether: Bool) async {
        try? await library.choose(Dictionary(pairs.map { ($0, ClueChoice(belongsTogether: belongsTogether, isByUser: true)) }, uniquingKeysWith: { first, _ in first }))
        await update()
    }

    func undo(_ pairs: [CluePair]) async {
        try? await library.forgetChoices(pairs)
        await update()
    }

    /// What Things can add now that these belong together. Each is approved on its own.
    func additions(to group: LinkedGroup, _ context: SuggestionContext) async -> [Addition] {
        var found: [Addition] = []
        for thing in scope().activeThings {
            guard let changes = try? await Things.registry.module(thing.id)?.additions(to: group, in: context) else { continue }
            found += changes.map { Addition(thing: thing, change: $0) }
        }
        return found
    }

    struct Addition: Identifiable {
        let thing: ThingContract
        let change: CustomThing.Change
        /// The same one each time it is worked out.
        var id: String { "\(thing.id.rawValue)|\(change.draft.call.tool.rawValue)|\(change.title)" }
    }

    func forget() { groups = [] }
}

import AIThingCore
import AIThingRuntime
import SwiftUI

/// What a Thing may work with in the app. Everything goes through what the user allowed, and
/// nothing here changes the user's items.
@MainActor
struct ThingData {
    private let services: Services
    let thing: ThingID

    init(_ services: Services, thing: ThingID) {
        self.services = services
        self.thing = thing
    }

    var scope: AccessScope { services.app.scope }
    var isActive: Bool { services.app.isActive }
    func canRead(_ source: SourceKind) -> Bool { scope.readableSources.contains(source) }

    /// What this Thing suggests right now, best first.
    var offers: [Offer] { services.allOffers.filter { $0.thing == thing } }

    // MARK: Clues

    /// What this Thing has noted, from sources that may be read.
    func clues() async -> [Clue] { ((try? await services.library.clues(scope: scope)) ?? []).filter { $0.thing == thing } }
    /// What every Thing that is on has noted.
    func allClues() async -> [Clue] { (try? await services.library.clues(scope: scope)) ?? [] }
    /// What the user is done with.
    func putAwayClues() async -> Set<Clue.ID> { (try? await services.library.putAwayClues()) ?? [] }
    func putAway(_ clue: Clue.ID) async { try? await services.library.putAway(clue) }
    func bringBack(_ clue: Clue.ID) async { try? await services.library.bringBack(clue) }
    /// Shows everywhere what follows from that.
    func changed() async { await services.decided() }
    /// Whether the user lets the app read this account on its own.
    func isWatched(_ source: SourceKind) -> Bool { services.app.settings.watchedSources.contains(source) && canRead(source) }
    func setWatched(_ source: SourceKind, _ isOn: Bool) async { await services.setWatched(source, isOn) }

    /// Items by reference, in the same order. Ones that are gone or out of reach are left out.
    func resources(_ references: [ResourceReference]) async -> [Resource] { await services.resources(references) }

    /// Items from the index, from the sources that may be read.
    func items(_ filter: SearchFilter, newestFirst: Bool = true, limit: Int = .max) async -> [Resource] {
        var filter = filter
        filter.sources.formIntersection(scope.readableSources)
        guard !filter.sources.isEmpty else { return [] }
        return (try? await services.library.resources(filter, newestFirst: newestFirst, limit: limit)) ?? []
    }

    /// Items that a review is about, without those deleted in another app since.
    func existing(_ items: [ResourceReference]) -> [ResourceReference] {
        var there: Set<ResourceReference> = []
        for (source, some) in Dictionary(grouping: items, by: \.source) { there.formUnion(services.app.connector(source)?.existing(some) ?? some) }
        return items.filter(there.contains)
    }

    /// Where an item could be moved to.
    func places(for item: ResourceReference) async -> [String] { await services.app.connector(item.source)?.places(for: item) ?? [] }
    /// A start for moving an event. Nil if it can't be moved.
    func moveDraft(_ event: ResourceReference) -> ActionDraft? { services.moveDraft(for: event) }
    /// Where the user goes on most days.
    var commute: Commute? { services.app.settings.commute }
    func setCommute(_ commute: Commute?) { services.app.update { $0.commute = commute } }
    var folderCount: Int { services.app.folders.count }

    func text(of item: ResourceReference, limit: Int) async -> String {
        canRead(item.source) ? (try? await services.library.text(of: item, limit: limit)) ?? "" : ""
    }

    /// When the index was last brought up to date.
    var lastChecked: Date? { services.indexer.lastFinished }
    func count(_ source: SourceKind) -> Int { canRead(source) ? services.indexer.counts[source]?.items ?? 0 : 0 }

    // MARK: Other Things

    /// A feature of another Thing works while that Thing is on and may read something for it.
    func canUse(_ feature: FeatureID) -> Bool {
        Things.registry.feature(feature).map { scope.enabledThings.contains($0.thing.id) && !$0.feature.sources.isDisjoint(with: scope.readableSources) } ?? false
    }

    func find(_ feature: FeatureID, _ request: FeatureRequest) async throws -> [Resource] {
        guard canUse(feature), let owner = Things.registry.feature(feature)?.thing.id, let interface = Things.interface(owner) else { return [] }
        return try await interface.find(feature, request, ThingData(services, thing: owner))
    }

    /// What another Thing shows about these items. Nil if it's off or has nothing to show.
    func element(_ feature: FeatureID, for items: [Resource]) -> AnyView? {
        guard let (thing, feature) = Things.registry.feature(feature), scope.enabledThings.contains(thing.id) else { return nil }
        return Things.interface(thing.id)?.element(ElementContext(
            place: .borrowed, data: ThingData(services, thing: thing.id), resources: items, feature: feature))
    }

    // MARK: Sources that are searched live

    func accounts(_ source: SourceKind) -> [LiveAccount] { services.liveAccounts(source) }
    /// An account to name next to an item. Nil if it goes without saying.
    func accountName(of item: ResourceReference) -> String? { services.accountName(of: item) }
    func isConnected(_ item: ResourceReference) -> Bool { services.isConnected(item) }
    /// Keeps items from an account at hand until the app closes, so they can be opened.
    func remember(_ items: [Resource]) { services.remember(items) }
    /// Shows a problem next to the account, or clears it.
    func note(_ problem: String?, _ source: SourceKind, account: String) { services.note(problem, for: .init(source, account)) }

    // MARK: Models

    var engine: Engine { services.engine }
    /// Always on this iPhone.
    func model(_ role: ModelRole) -> LocalLanguageModel? { services.localModel(role) }
    /// For work that nobody waits for. Nil while the app isn't open, because a model needs the GPU.
    func backgroundModel(_ role: ModelRole) -> LocalLanguageModel? { isActive ? services.localModel(role, .background) : nil }
    var embedder: LocalEmbedder? { services.models.embedder() }
}

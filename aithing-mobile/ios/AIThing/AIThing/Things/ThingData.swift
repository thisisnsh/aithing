import AIThingCore
import AIThingRuntime
import Foundation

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
    var offers: [Offer] { services.offers.filter { $0.thing == thing } }

    /// Items by reference, in the same order. Ones that are gone or out of reach are left out.
    func resources(_ references: [ResourceReference]) async -> [Resource] { await services.resources(references) }

    /// Items from the index, from the sources that may be read.
    func items(_ filter: SearchFilter, newestFirst: Bool = true, limit: Int = .max) async -> [Resource] {
        var filter = filter
        filter.sources.formIntersection(scope.readableSources)
        guard !filter.sources.isEmpty else { return [] }
        return (try? await services.library.resources(filter, newestFirst: newestFirst, limit: limit)) ?? []
    }

    func text(of item: ResourceReference, limit: Int) async -> String {
        canRead(item.source) ? (try? await services.library.text(of: item, limit: limit)) ?? "" : ""
    }

    var engine: Engine { services.engine }
    /// Always on this iPhone.
    func model(_ role: ModelRole) -> LocalLanguageModel? { services.localModel(role) }
    var embedder: LocalEmbedder? { services.models.embedder() }
}

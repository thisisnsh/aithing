import AIThingCore
import SwiftUI

extension CustomThing.Feature {
    /// "Beach" for a search, and the name of the feature for anything else.
    @MainActor func title(_ feature: ThingFeature) -> String {
        if let choice = choiceName(in: feature) { return choice }
        return words.isEmpty ? feature.name : words.prefix(1).uppercased() + words.dropFirst()
    }

    func choiceName(in feature: ThingFeature) -> String? {
        for case .choice(_, let choices) in feature.settings { return choices.first { $0.id == choice }?.name }
        return nil
    }
}

/// What one feature of the user's own Thing found, drawn by the Thing it comes from.
struct FeatureResult: View {
    @Environment(Services.self) private var services
    let picked: CustomThing.Feature
    /// Nil while it's being looked up.
    let items: [ResourceReference]?
    var failure: String?
    @State private var loaded: (references: [ResourceReference], items: [Resource])?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let (thing, feature) = Things.registry.feature(picked.feature) {
                content(thing, feature)
            } else {
                Text("Not available in this version of AI Thing.").font(.subheadline).foregroundStyle(.secondaryText).frame(minHeight: 44)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .task(id: items) {
            guard let wanted = items else { return }
            let found = await services.resources(wanted)
            if !Task.isCancelled { loaded = (wanted, found) }
        }
    }

    @ViewBuilder private func content(_ thing: ThingContract, _ feature: ThingFeature) -> some View {
        let data = ThingData(services, thing: thing.id)
        if let failure {
            Problem(failure).frame(minHeight: 44)
        } else if case .suggestions = feature.work, feature.settings.isEmpty {
            // What is still open now. Deleting starts there, in the review of its own Thing.
            let offers = data.offers.filter { $0.feature == feature.id }
            if offers.isEmpty { nothing("Nothing to look at in \(thing.name) right now.") } else { OfferList(offers: offers) }
        } else if let loaded, loaded.references == items || items == nil {
            if loaded.items.isEmpty {
                nothing(picked.words.isEmpty ? "Nothing found in \(thing.name)." : "Nothing in \(thing.name) for “\(picked.words)”.")
            } else {
                Things.interface(thing.id)?.element(ElementContext(place: .result, data: data, resources: loaded.items, feature: feature))
                    ?? ItemRows(items: loaded.items).erased
            }
        } else { LoadingRow("Looking") }
    }

    private func nothing(_ text: String) -> some View {
        Text(text).font(.subheadline).foregroundStyle(.secondaryText).frame(minHeight: 44, alignment: .leading)
    }
}

/// Items that are at hand already, as rows that open.
struct ItemRows: View {
    @Environment(Services.self) private var services
    @Environment(Router.self) private var router
    @Environment(\.zoom) private var zoom
    let items: [Resource]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(items) { item in
                Button { router.item = item } label: { ItemLine(item: item, account: services.accountName(of: item.reference)) }
                    .buttonStyle(.row).zoomSource(AnyHashable(item.reference), in: zoom).accessibilityHint("Opens the original")
            }
        }
    }
}

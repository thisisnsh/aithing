import AIThingCore
import SwiftUI

extension EnvironmentValues {
    /// Where a row grows into its page.
    @Entry var zoom: Namespace.ID?
}

extension View {
    @ViewBuilder func zoomSource(_ id: some Hashable, in zoom: Namespace.ID?) -> some View {
        if let zoom { matchedTransitionSource(id: id, in: zoom) } else { self }
    }

    @ViewBuilder func zoomed(from id: some Hashable, in zoom: Namespace.ID?, reduceMotion: Bool) -> some View {
        if let zoom, !reduceMotion { navigationTransition(.zoom(sourceID: AnyHashable(id), in: zoom)) } else { self }
    }
}

/// The first suggestion large and the others as rows.
struct OfferList: View {
    @Environment(Services.self) private var services
    let offers: [Offer]
    /// Whether the first one is large. On Home it also has buttons.
    var hasLead = false
    var hasButtons = false

    var body: some View {
        if hasLead, let first = offers.first {
            let picture = picture(first, .lead)
            // Without a picture, only Home has something large.
            if picture != nil || hasButtons {
                OfferLead(offer: first, picture: picture, hasButtons: hasButtons)
                ForEach(offers.dropFirst()) { OfferRow(offer: $0, picture: self.picture($0, .row)) }
            } else { ForEach(offers) { OfferRow(offer: $0, picture: self.picture($0, .row)) } }
        } else { ForEach(offers) { OfferRow(offer: $0, picture: picture($0, .row)) } }
    }

    private func picture(_ offer: Offer, _ place: ThingPlace) -> AnyView? {
        guard let thing = offer.thing else { return nil }
        return Things.interface(thing)?.element(ElementContext(
            place: place, data: ThingData(services, thing: thing), offer: offer, feature: offer.feature.flatMap { Things.registry.feature($0)?.feature }))
    }
}

extension Offer {
    @MainActor var symbol: String {
        suggestions.first?.kind == .linked ? "link" : feature.flatMap { Things.registry.feature($0)?.feature.symbol } ?? thing.flatMap { Things.registry.contract($0)?.symbol } ?? "sparkles"
    }
}

struct OfferLead: View {
    @Environment(Router.self) private var router
    let offer: Offer
    let picture: AnyView?
    let hasButtons: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Button { router.open(offer) } label: {
                VStack(alignment: .leading, spacing: 14) {
                    if let picture { picture.accessibilityHidden(true) } else { IconTile(symbol: offer.symbol, side: 64) }
                    VStack(alignment: .leading, spacing: 3) {
                        Text(offer.title).font(.title2.weight(.semibold)).tracking(-0.4).foregroundStyle(.ink)
                        Text(offer.reason).foregroundStyle(.secondaryText)
                    }
                    .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.row)
            if hasButtons {
                HStack(spacing: 8) {
                    Button(offer.opens == .review ? "Review" : "Open") { router.open(offer) }.buttonStyle(.compactMain).tipSpot(.homeReview)
                    Button("Not now") { router.dismiss(offer) }.buttonStyle(.compactQuiet)
                }
            }
        }
        .padding(.bottom, 14)
    }
}

struct OfferRow: View {
    @Environment(Router.self) private var router
    @Environment(\.zoom) private var zoom
    let offer: Offer
    let picture: AnyView?

    var body: some View {
        Button { router.open(offer) } label: {
            ItemRow(
                title: offer.title, detail: offer.detail,
                leading: Group { if let picture { picture.frame(width: 42, height: 42).clipShape(.rect(cornerRadius: 13)) } else { IconTile(symbol: offer.symbol) } })
        }
        .buttonStyle(.row)
        .zoomSource(AnyHashable(offer.id), in: zoom)
        .contextMenu {
            Button(offer.opens == .review ? "Review" : "Open", systemImage: "arrow.forward") { router.open(offer) }
            Button("Not Now", systemImage: "hand.thumbsdown") { router.dismiss(offer) }
        }
        .accessibilityAction(named: "Not now") { router.dismiss(offer) }
    }
}

/// Every suggestion, for whoever wants more than the best few.
struct AllOffersPage: View {
    @Environment(Services.self) private var services

    var body: some View {
        Page(title: "All suggestions", detail: services.offers.isEmpty ? nil : "The best ones come first. Touch and hold one to put it away.") {
            if services.offers.isEmpty { EmptyNote(symbol: "checkmark", title: "All done", detail: "There’s nothing left to look at.") }
            OfferList(offers: services.offers)
        }
    }
}

/// The page of one offer. Its Thing draws what is below the title.
struct OfferPage: View {
    @Environment(Services.self) private var services
    @Environment(\.zoom) private var zoom
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let offer: Offer

    var body: some View {
        Page(title: offer.title, detail: offer.reason) {
            if let thing = offer.thing,
               let element = Things.interface(thing)?.element(ElementContext(place: .detail, data: ThingData(services, thing: thing), offer: offer)) {
                element
            } else { ItemList(references: offer.items) }
        }
        .zoomed(from: offer.id, in: zoom, reduceMotion: reduceMotion)
    }
}

/// Everything the user turned down, for a change of mind later.
struct DismissedPage: View {
    @Environment(Services.self) private var services
    @State private var offers: [Offer]?

    var body: some View {
        Page(title: "Put away", detail: "Suggestions you didn’t want. They stay here until you bring them back.") {
            VStack(alignment: .leading, spacing: 0) {
                if let offers {
                    if offers.isEmpty { EmptyNote(symbol: "tray", title: "Nothing here", detail: "Suggestions you answer with Not now are listed here.") }
                    ForEach(offers) { offer in
                        ItemRow(title: offer.title, detail: offer.detail, leading: IconTile(symbol: offer.symbol)) {
                            Button("Bring Back") {
                                Task {
                                    await services.restore(offer)
                                    self.offers = await services.dismissedOffers()
                                }
                            }
                            .buttonStyle(.soft)
                        }
                    }
                } else { LoadingRow("Loading") }
            }
            .task { offers = await services.dismissedOffers() }
        }
    }
}

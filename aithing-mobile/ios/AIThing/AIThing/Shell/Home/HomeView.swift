import AIThingCore
import SwiftUI

/// The best suggestion large, the others below it in one ranked list, and today's events.
/// Asking something is always one tap away.
struct HomeView: View {
    @Environment(AppModel.self) private var model
    @Environment(Services.self) private var services
    @Environment(Router.self) private var router
    /// How many suggestions fit before "See all".
    private static let shown = 6

    private var enabled: [ThingContract] { Things.registry.contracts.filter(model.isEnabled) }

    var body: some View {
        let offers = services.offers
        Page(title: "Worth a look", detail: activity, hasBarItem: true) {
            waiting
            if enabled.isEmpty {
                EmptyNote(symbol: "square.stack.3d.up", title: "Nothing is turned on", detail: "Turn on a Thing in the menu, and suggestions show up here.") {
                    Button("Open Menu") { router.isMenuOpen = true }.buttonStyle(.compactMain)
                }
            } else if offers.isEmpty {
                empty
            } else {
                OfferList(offers: Array(offers.prefix(Self.shown)), hasLead: true, hasButtons: true)
            }
            more(offers.count)
            ForEach(enabled) { thing in
                Things.interface(thing.id)?.element(ElementContext(place: .home, data: ThingData(services, thing: thing.id)))
            }
        } bottom: { Composer(chat: router.chat) { router.push(.chat) } }
        .refreshable { services.refreshNow() }
        .onChange(of: ShownOffers(ids: offers.prefix(Self.shown).map(\.id), isVisible: router.isClear && router.path.isEmpty && model.isActive), initial: true) {
            if $1.isVisible { Usage.shared.shows(Array(offers.prefix(Self.shown))) }
        }
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                // A bar turns a plain symbol into its own button and drops the marker, so this is a stack.
                Button { router.isMenuOpen = true } label: {
                    ZStack { Image(systemName: "line.3.horizontal.decrease").tipSpot(.homeMenu) }.frame(minWidth: 30, minHeight: 30)
                }
                .accessibilityLabel("Menu")
            }
            ToolbarItem(placement: .principal) { ModelMenu(chat: router.chat).tipSpot(.homeModel) }
            ToolbarItem(placement: .topBarTrailing) { Button("New Chat", systemImage: "square.and.pencil") { Usage.tap("new_chat", on: "home"); router.showNewChat() } }
        }
        .tips(.home, isAvailable: router.isClear && router.path.isEmpty)
    }

    private struct ShownOffers: Equatable {
        let ids: [String]
        let isVisible: Bool
    }

    /// The way to what didn't make it onto Home. Links that aren't certain are only there.
    @ViewBuilder private func more(_ count: Int) -> some View {
        let hasMore = count > Self.shown, hasLinks = !services.links.groups.isEmpty
        if hasMore || hasLinks {
            HStack(spacing: 8) {
                if hasMore { Button("See All \(count)") { router.push(.suggestions) }.buttonStyle(.soft) }
                if hasLinks { Button("All Links") { router.push(.links) }.buttonStyle(.soft) }
            }
            .padding(.top, 10)
        }
    }

    /// One quiet line while something is being read. The rest is in Privacy and data.
    private var activity: String? {
        guard let progress = services.indexer.progress else { return services.indexer.pauseReason }
        return progress.total > 0 ? "\(progress.title), \(min(progress.done, progress.total).formatted()) of \(progress.total.formatted())" : progress.title
    }

    /// Things that can't do anything yet, on top of everything else.
    @ViewBuilder private var waiting: some View {
        let things = enabled.filter { [.needsAccess, .blocked].contains(model.status(of: $0)) }
        ForEach(things) { thing in
            Button { router.push(.thing(thing.id)) } label: {
                ItemRow(title: "\(thing.name) needs access", detail: "Tap to see what’s missing", leading: IconTile(symbol: thing.symbol)) { Chevron() }.problem()
            }
            .buttonStyle(.row)
        }
        if !things.isEmpty { Color.clear.frame(height: 12) }
    }

    @ViewBuilder private var empty: some View {
        if services.indexer.isRunning {
            EmptyNote(symbol: "text.magnifyingglass", title: "Having a first look", detail: "Suggestions show up here when it’s done. Asking works already, with what has been read so far.")
        } else if services.indexer.lastFinished == nil {
            EmptyNote(symbol: "text.magnifyingglass", title: "Nothing has been read yet", detail: "Pull down to start.")
        } else {
            EmptyNote(symbol: "checkmark", title: "All caught up", detail: "Pull down to look again.")
        }
    }
}

#Preview("Home") { HomePreview().previewed() }
#Preview("Home, dark") { HomePreview().previewed().preferredColorScheme(.dark) }
#Preview("Home, Ocean") { HomePreview().previewed().environment(\.theme, .named("ocean")) }

private struct HomePreview: View {
    var body: some View {
        NavigationStack {
            Page(title: "Worth a look") { OfferList(offers: PreviewData.offers, hasLead: true, hasButtons: true) } bottom: { Composer(chat: ChatModel(Conversation(), services: PreviewData.model.services!)) {} }
        }
    }
}

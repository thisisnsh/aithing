import AIThingCore
import StoreKit
import SwiftUI

/// The app after the first launch: Home, the menu behind it, and every page and review.
struct ShellView: View {
    @Environment(AppModel.self) private var model
    @State private var router: Router
    @Namespace private var zoom
    @Environment(\.requestReview) private var requestReview
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(services: Services) { _router = State(initialValue: Router(services: services)) }

    var body: some View {
        MenuContainer(isOpen: $router.isMenuOpen, canOpen: router.path.isEmpty) { MenuView() } content: {
            NavigationStack(path: $router.path) {
                HomeView()
                    .navigationDestination(for: Route.self) { RouteView(route: $0) }
            }
        }
        .overlay(alignment: .top) {
            if let toast = router.toast {
                ToastView(toast: toast) { if router.toast?.id == toast.id { router.toast = nil } }
                    .padding(.top, 4)
                    .transition(.blurReplace.combined(with: .move(edge: .top)))
            }
        }
        .animation(.smooth, value: router.toast?.id)
        .sheet(item: $router.review) { ReviewSheet(request: $0) }
        .sheet(item: $router.item) { OriginalView(item: $0).zoomed(from: $0.reference, in: zoom, reduceMotion: reduceMotion || model.connector($0.reference.source)?.picture(of: $0.reference, side: 1) == nil) }
        .onChange(of: router.review == nil && router.item == nil) { model.isReviewing = !$1 }
        .task(id: model.destination) {
            guard let destination = model.destination else { return }
            await router.open(destination)
            model.destination = nil
        }
        .task(id: model.asksForRating && router.isClear) {
            // Lets the message about the change be read first.
            guard model.asksForRating, router.isClear, (try? await Task.sleep(for: .seconds(2))) != nil else { return }
            model.asksForRating = false
            requestReview()
        }
        .environment(\.zoom, zoom)
        .environment(router)
    }
}

private struct RouteView: View {
    @Environment(Services.self) private var services
    let route: Route

    var body: some View {
        switch route {
        case .suggestions: AllOffersPage()
        case .links: AllLinksPage()
        case .link(let id): LinkPage(id: id)
        case .offer(let offer): OfferPage(offer: offer)
        case .dismissed: DismissedPage()
        case .thing(let id): if let thing = Things.registry.contract(id) { ThingPage(thing: thing) }
        case .part(let id, let name): Things.interface(id)?.part(name, ThingData(services, thing: id))
        case .ownThing(let id): OwnThingPage(id: id)
        case .editor(let thing): ThingEditor(thing: thing)
        case .chat: ChatPage()
        case .chats: ChatsPage()
        case .settings: SettingsPage()
        case .models: ModelsPage()
        case .speed: SpeedPage()
        case .connections: ConnectionsPage()
        case .knowledge: KnowledgePage()
        case .person(let memory): KnownPersonPage(memory: memory)
        case .activity: ActivityPage()
        case .privacy: PrivacyPage()
        case .acknowledgments: AcknowledgmentsPage()
        case .feedback(let kind, let facts): FeedbackPage(kind: kind, facts: facts)
        }
    }
}

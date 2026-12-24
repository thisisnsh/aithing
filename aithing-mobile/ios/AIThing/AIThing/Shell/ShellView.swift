import AIThingCore
import SwiftUI

/// The app after the first launch: Home, the menu behind it, and every page and review.
struct ShellView: View {
    @Environment(AppModel.self) private var model
    @State private var router: Router
    @Namespace private var zoom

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
        .sheet(item: $router.item) { OriginalView(item: $0) }
        .onChange(of: router.review == nil && router.item == nil) { model.isReviewing = !$1 }
        .task(id: model.destination) {
            guard let destination = model.destination else { return }
            await router.open(destination)
            model.destination = nil
        }
        .environment(\.zoom, zoom)
        .environment(router)
    }
}

private struct RouteView: View {
    let route: Route

    var body: some View {
        switch route {
        case .suggestions: AllOffersPage()
        case .offer(let offer): OfferPage(offer: offer)
        case .dismissed: DismissedPage()
        case .thing(let id): if let thing = Things.registry.contract(id) { ThingPage(thing: thing) }
        case .ownThing(let id): CustomThingView(id: id)
        case .editor(let thing): CustomThingEditor(thing: thing)
        case .chat, .chats: AskView()
        case .settings: SettingsView()
        case .models: ModelsView()
        case .connections: ProvidersView()
        case .knowledge: MemoriesView()
        case .activity: ActivityView()
        case .privacy: SettingsView()
        }
    }
}

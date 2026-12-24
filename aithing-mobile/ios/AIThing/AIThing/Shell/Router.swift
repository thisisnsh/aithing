import AIThingCore
import SwiftUI

/// Every page that can be pushed. Reviews are sheets.
enum Route: Hashable {
    case suggestions
    /// Everything that is linked, and one of them.
    case links
    case link(LinkedGroup.ID)
    case thing(ThingID)
    /// Another page of a Thing, by a name only that Thing knows.
    case part(ThingID, String)
    /// A page of its own for one offer.
    case offer(Offer)
    case ownThing(CustomThing.ID)
    case editor(CustomThing)
    case chat
    case chats
    /// Someone it made a guess about.
    case person(Memory)
    case settings, models, speed, connections, knowledge, activity, dismissed, privacy, acknowledgments
    case feedback(FeedbackKind, facts: String? = nil)
}

/// Where the user is. Things ask it to open something, and never each other.
@MainActor @Observable
final class Router {
    var path: [Route] = [] {
        // Home asks something new. An answer that is on its way goes on.
        didSet {
            if path != oldValue { Usage.log(path.last?.usage ?? .screen("home")) }
            if path.isEmpty, !chat.isEmpty { newChat(chat.conversation.model) }
        }
    }
    var isMenuOpen = false { didSet { if isMenuOpen, !oldValue { Usage.log(.screen("menu")) } } }
    var toast: Toast?
    /// A change to approve, or something to look through.
    var review: ReviewRequest?
    /// An item shown as the app that owns it would.
    var item: Resource? { didSet { if let item, item != oldValue { Usage.log(.itemOpened(UsageWord(item.reference.source))) } } }
    /// The chat on screen, or the one that starts with the next question.
    private(set) var chat: ChatModel
    /// Chats that were left while an answer was still being written.
    private var unfinished: [ChatModel] = []
    private let services: Services

    init(services: Services) {
        self.services = services
        chat = ChatModel(Conversation(), services: services)
    }

    /// Nothing covers the page, so a tip can point at it.
    var isClear: Bool { !isMenuOpen && review == nil && item == nil }

    /// Where something was opened from.
    var origin: UsageEvent.Origin {
        switch path.last {
        case nil: .home
        case .suggestions: .all
        case .chat: .chat
        case .link, .links: .link
        default: .thing
        }
    }

    func push(_ route: Route) { path.append(route) }

    /// The menu is behind Home, so it goes there first.
    func openMenu() {
        path = []
        isMenuOpen = true
    }

    /// From the menu, which leaves nothing behind but Home.
    func show(_ route: Route) {
        path = [route]
        isMenuOpen = false
    }

    // MARK: Offers

    func open(_ offer: Offer) {
        Usage.log(.offer(.opened, offer, in: Things.registry))
        switch offer.opens {
        case .review: review = ReviewRequest(offer)
        case .page: push(services.links.group(for: offer).map { .link($0.id) } ?? .offer(offer))
        case .thing: if let thing = offer.thing { push(.thing(thing)) }
        }
    }

    func dismiss(_ offer: Offer) {
        Task {
            await services.dismiss(offer)
            toast = Toast(text: "Won’t be suggested again") { [services] in await services.restore(offer) }
        }
    }

    func open(_ target: Notice.Target) async {
        review = nil
        item = nil
        isMenuOpen = false
        switch target {
        case .home: path = []
        case .thing(let id): path = [.ownThing(id)]
        case .suggestion(let id):
            path = []
            func offer() -> Offer? { services.allOffers.first { $0.suggestions.contains { $0.id == id } } }
            if offer() == nil { await services.refreshHome() }
            if let offer = offer() { open(offer) }
        }
    }

    // MARK: Chats

    /// Starts over, with the same model unless there's another one.
    func newChat(_ model: ModelID?) { use(ChatModel(Conversation(model: model), services: services)) }

    private func use(_ next: ChatModel) {
        unfinished = (unfinished + [chat]).filter { $0.activity != nil && $0 !== next }
        chat = next
    }

    func showNewChat() {
        if !chat.isEmpty { newChat(chat.conversation.model) }
        show(.chat)
    }

    func showChat(_ conversation: Conversation) {
        if chat.conversation.id != conversation.id {
            use(unfinished.first { $0.conversation.id == conversation.id } ?? ChatModel(conversation, services: services))
        }
        show(.chat)
    }
}

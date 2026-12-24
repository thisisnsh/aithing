import AIThingCore
import SwiftUI

/// Every page that can be pushed. Reviews are sheets.
enum Route: Hashable {
    case suggestions
    case thing(ThingID)
    /// A page of its own for one offer.
    case offer(Offer)
    case ownThing(CustomThing.ID)
    case editor(CustomThing)
    case chat
    case chats
    case settings, models, connections, knowledge, activity, dismissed, privacy
}

/// Where the user is. Things ask it to open something, and never each other.
@MainActor @Observable
final class Router {
    var path: [Route] = []
    var isMenuOpen = false
    var toast: Toast?
    /// The chat on screen, or the one that starts with the next question.
    private(set) var chat: ChatModel
    private let services: Services

    init(services: Services) {
        self.services = services
        chat = ChatModel(Conversation(), services: services)
    }

    func push(_ route: Route) { path.append(route) }

    /// From the menu, which leaves nothing behind but Home.
    func show(_ route: Route) {
        path = [route]
        isMenuOpen = false
    }

    /// Starts over, with the same model unless there's another one.
    func newChat(_ model: ModelID?) { chat = ChatModel(Conversation(model: model), services: services) }

    func showNewChat() {
        if !chat.isEmpty { newChat(chat.conversation.model) }
        show(.chat)
    }

    func showChat(_ conversation: Conversation) {
        // One that is still being answered goes on.
        if chat.conversation.id != conversation.id { chat = ChatModel(conversation, services: services) }
        show(.chat)
    }
}

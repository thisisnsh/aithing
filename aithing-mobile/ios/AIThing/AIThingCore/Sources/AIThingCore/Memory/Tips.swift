import Foundation

/// A control that a tip points at. Mark its view with `tipSpot(_:)` in the app.
public enum TipSpot: String, CaseIterable, Sendable {
    case homeReview, homeAsk, homeMenu, homeModel
    case changeItems, changeEffect, changeConfirm
    case askField, askAttach, askModel, askHistory
    case intelligenceNewThing, intelligenceModels
    case thingDescribe, thingSearches, thingInstructions, thingRun
    case modelGet, modelImport
}

public struct Tip: Identifiable, Equatable, Sendable {
    public let spot: TipSpot
    public let title: String
    public let detail: String
    /// Raise this when the feature changes enough to explain it again.
    public let revision: Int

    public init(_ spot: TipSpot, _ title: String, _ detail: String, revision: Int = 1) {
        self.spot = spot
        self.title = title
        self.detail = detail
        self.revision = revision
    }

    public var id: TipSpot { spot }
    /// What is remembered. The text isn't part of it, so rewording doesn't show a tip again.
    public var key: String { "\(spot.rawValue)|\(revision)" }
}

public enum TipPage: String, CaseIterable, Sendable {
    case home, change, ask, intelligence, thing, models

    public var tips: [Tip] {
        switch self {
        case .home: [
            Tip(.homeReview, "Review first", "You see exactly what will happen. Nothing is deleted or moved until you approve it."),
            Tip(.homeAsk, "Ask across everything", "One question searches every Thing that is on. Answers list their sources.", revision: 2),
            Tip(.homeMenu, "Things and chats", "Open the menu to see each Thing, make your own, or go back to a chat."),
            Tip(.homeModel, "Where answers are made", "Answers come from a model on this iPhone. Tap here to use another one you’ve connected."),
        ]
        case .change: [
            Tip(.changeItems, "Leave items out", "Only selected items are part of the change. Tap one to add it or leave it out."),
            Tip(.changeEffect, "Exactly what happens", "This describes the whole change. It updates as you edit."),
            Tip(.changeConfirm, "You decide", "Nothing happens until you tap here. If an item changes in the meantime, you’re asked again."),
        ]
        case .ask: [
            Tip(.askField, "Use your own words", "Try “What did I pay for the hotel?” Answers list the items they came from."),
            Tip(.askAttach, "Add something", "Attach a photo or a document to ask about it. It stays with the conversation until you remove it."),
            Tip(.askModel, "Choose who answers", "Models on this iPhone can search your items. A server sees only what you type and what you approve."),
            Tip(.askHistory, "Past chats", "They’re kept on this iPhone. You can search them and delete them there."),
        ]
        case .intelligence: [
            Tip(.intelligenceNewThing, "Make your own Thing", "Pick features from other Things, say what you want to know, and run it whenever you like."),
            Tip(.intelligenceModels, "Add a model", "Models write answers and find items by meaning, without a connection."),
        ]
        case .thing: [
            Tip(.thingDescribe, "Say it in your own words", "Describe what you want, and a model on this iPhone fills in the rest. Check it before you save."),
            Tip(.thingSearches, "What it can do", "Add up to six features from your other Things. It reads only what they need.", revision: 2),
            Tip(.thingInstructions, "What it does with them", "Say what you want to know, as you would to a person."),
            Tip(.thingRun, "When it runs", "Run it yourself, or let it run after your items change."),
        ]
        case .models: [
            Tip(.modelGet, "Get a model", "The recommended ones suit this iPhone. A download continues while you do something else."),
            Tip(.modelImport, "Bring your own", "Pick a folder with a supported MLX model."),
        ]
        }
    }
}

/// The tips being shown on one screen.
public struct TipQueue: Equatable, Sendable {
    public private(set) var tips: [Tip]
    public private(set) var index = 0

    /// Unseen tips whose control is on screen. Nil if there are none.
    public init?(_ page: TipPage, seen: Set<String>, visible: Set<TipSpot>) {
        tips = page.tips.filter { visible.contains($0.spot) && !seen.contains($0.key) }
        if tips.isEmpty { return nil }
    }

    public var current: Tip { tips[index] }
    public var number: Int { index + 1 }
    public var count: Int { tips.count }
    public var hasPrevious: Bool { index > 0 }
    public var hasNext: Bool { index + 1 < tips.count }

    public mutating func next() { if hasNext { index += 1 } }
    public mutating func previous() { if hasPrevious { index -= 1 } }
}

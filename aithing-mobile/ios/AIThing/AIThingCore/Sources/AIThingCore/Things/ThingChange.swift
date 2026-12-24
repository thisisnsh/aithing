import Foundation

/// A change that a custom Thing may suggest. A model on the iPhone only picks names, numbers
/// and dates. What becomes of them is decided here, from items that were really found.
public struct ThingChange: Identifiable, Sendable {
    public let id: CustomThing.Proposal
    /// As a choice in the editor, such as "Create an album".
    public let name: String
    public let tool: ToolID
    /// The search that has to find the items. Nil if it can come from anything.
    public let source: SourceKind?
    /// How many items to look for. A model reads only a few, but an album holds more.
    public let items: Int
    /// Tells the model what to come up with. Nil if there is nothing to choose from.
    let rule: @Sendable (Material) -> String?
    /// Nil if the idea doesn't hold up.
    let draft: @Sendable (Idea, Material) -> CustomThing.Change?
    /// Whether a description of a new Thing asks for this, in plain English.
    let isAskedFor: @Sendable (String) -> Bool

    public init(
        id: CustomThing.Proposal, name: String, tool: ToolID, source: SourceKind?, items: Int = 12,
        rule: @escaping @Sendable (Material) -> String?,
        draft: @escaping @Sendable (Idea, Material) -> CustomThing.Change?,
        isAskedFor: @escaping @Sendable (String) -> Bool = { _ in false }
    ) {
        self.id = id
        self.name = name
        self.tool = tool
        self.source = source
        self.items = items
        self.rule = rule
        self.draft = draft
        self.isAskedFor = isAskedFor
    }

    /// What the model came up with.
    public struct Idea: Decodable, Sendable {
        let kind: String
        public internal(set) var name: String
        let items: [Int]?
        public let date: String?
        public let time: String?
    }

    /// What a change can be made from.
    public struct Material: Sendable {
        public let hits: [SearchHit]
        public let albums: [PhotoAlbum]
        /// Every day that is written somewhere in it. Any other date was made up.
        public let days: Set<Date>
        public let now: Date

        /// The items an idea points at. The model saw the first ten, counted from 1.
        public func items(_ idea: Idea) -> [Resource] {
            let shown = hits.prefix(10)
            return (idea.items ?? []).filter { $0 >= 1 && $0 <= shown.count }.map { shown[$0 - 1].resource }
        }
    }

    static func matches(_ pattern: String, _ text: String) -> Bool {
        text.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
    }
}

extension CustomThing.Proposal {
    /// Shows the model the exact form of an answer.
    func example(_ rest: String) -> String { #"Example: {"changes":[{"kind":"\#(rawValue)",\#(rest)}]}"# }
}

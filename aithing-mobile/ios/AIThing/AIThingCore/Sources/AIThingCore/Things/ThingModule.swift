/// A Thing: what it is, what it can do, and the logic behind that. How it looks is the
/// app's part. Everything it reads comes through a context that holds only what the user
/// allowed, and everything it wants to change is a draft for the user to approve.
public protocol ThingModule: Sendable {
    var contract: ThingContract { get }
    var features: [ThingFeature] { get }
    var tools: [ToolDefinition] { get }
    /// Changes a custom Thing may put in front of the user.
    var changes: [ThingChange] { get }
    /// The facts in its items that could belong together with those of another Thing. Nil if it
    /// saves them itself, as one that reads an account a little at a time does.
    func clues(from context: SuggestionContext) async throws -> [Clue]?
    /// What it can add once clues turned out to belong together. Each is approved on its own.
    func additions(to group: LinkedGroup, in context: SuggestionContext) async throws -> [CustomThing.Change]
    /// What it can work out for a question in Ask, such as a sum. The model gets it next to what
    /// was found, because code adds up better.
    func facts(for question: String, in context: SuggestionContext) async throws -> [ThingFact]
    /// Everything worth suggesting right now. What it leaves out is taken back.
    func suggestions(from context: SuggestionContext) async throws -> [Suggestion]
    /// How its suggestions read as lines on Home. Several can become one.
    func offers(from suggestions: [Suggestion], in context: OfferContext) -> [Offer]
    /// What an approved change decides about the suggestions behind an offer. Those left out
    /// stay open.
    func settled(_ offer: Offer, by draft: ActionDraft) -> [Suggestion.ID: Suggestion.Status]
    /// Something to do that follows from an answer in Ask, from the items it cites. What a
    /// question asks for outright goes through `changes` instead.
    func followUps(to cited: [SearchHit], in context: SuggestionContext) async throws -> [CustomThing.Change]
    /// What a feature finds for a custom Thing. Nil leaves it to the shared way: a search, or
    /// the suggestions that are open.
    func found(by picked: CustomThing.Feature, in context: FeatureContext) async throws -> [SearchHit]?
    /// The kinds worth working out even when iOS gives only seconds, such as two events at once.
    var urgentKinds: Set<SuggestionKind> { get }
    func urgentSuggestions(from context: SuggestionContext) async throws -> [Suggestion]
}

extension ThingModule {
    public var id: ThingID { contract.id }
    public var tools: [ToolDefinition] { [] }
    public var changes: [ThingChange] { [] }
    public func clues(from context: SuggestionContext) async throws -> [Clue]? { [] }
    public func additions(to group: LinkedGroup, in context: SuggestionContext) async throws -> [CustomThing.Change] { [] }
    public func facts(for question: String, in context: SuggestionContext) async throws -> [ThingFact] { [] }
    public func suggestions(from context: SuggestionContext) async throws -> [Suggestion] { [] }
    public func followUps(to cited: [SearchHit], in context: SuggestionContext) async throws -> [CustomThing.Change] { [] }
    public func found(by picked: CustomThing.Feature, in context: FeatureContext) async throws -> [SearchHit]? { nil }
    public var urgentKinds: Set<SuggestionKind> { [] }
    public func urgentSuggestions(from context: SuggestionContext) async throws -> [Suggestion] { [] }

    /// The kinds that `suggestions(from:)` answers for.
    public var kinds: Set<SuggestionKind> { features.reduce(into: []) { $0.formUnion($1.kinds) } }
}

/// Something a Thing worked out, and the items it comes from.
public struct ThingFact: Hashable, Sendable {
    public let text: String
    public let items: [ResourceReference]

    public init(_ text: String, _ items: [ResourceReference] = []) {
        self.text = text
        self.items = items
    }
}

/// The Things in the app. Shared code asks this what exists and never names one itself.
public struct ThingRegistry: Sendable {
    public let modules: [any ThingModule]
    public let tools: CapabilityRegistry
    private let byKind: [SuggestionKind: (thing: ThingID, feature: ThingFeature)]

    /// The order here is the order everywhere in the app.
    public init(_ modules: [any ThingModule]) {
        self.modules = modules
        tools = CapabilityRegistry(modules.flatMap(\.tools))
        byKind = Dictionary(uniqueKeysWithValues: modules.flatMap { module in
            module.features.flatMap { feature in feature.kinds.map { ($0, (module.id, feature)) } }
        })
    }

    public var contracts: [ThingContract] { modules.map(\.contract) }
    public var changes: [ThingChange] { modules.flatMap(\.changes) }

    public func module(_ id: ThingID) -> (any ThingModule)? { modules.first { $0.id == id } }
    public func contract(_ id: ThingID) -> ThingContract? { module(id)?.contract }
    public func change(_ id: CustomThing.Proposal) -> ThingChange? { changes.first { $0.id == id } }

    /// A feature and the Thing it belongs to. Nil if this version of the app doesn't have it.
    public func feature(_ id: FeatureID) -> (thing: ThingContract, feature: ThingFeature)? {
        for module in modules {
            if let feature = module.features.first(where: { $0.id == id }) { return (module.contract, feature) }
        }
        return nil
    }

    /// The feature that searches a source.
    public func search(of source: SourceKind) -> ThingFeature? {
        modules.flatMap(\.features).first { $0.work == .search && $0.sources.contains(source) }
    }

    /// The Thing a suggestion belongs to. Nil for the user's own Things.
    public func thing(for kind: SuggestionKind) -> ThingContract? { byKind[kind].flatMap { contract($0.thing) } }
    public func feature(for kind: SuggestionKind) -> ThingFeature? { byKind[kind]?.feature }

    func importance(of kind: SuggestionKind) -> Double { feature(for: kind)?.importance ?? (kind == .linked ? 2.5 : kind == .custom ? 1.5 : 1) }
}

import Foundation

extension CustomThing {
    /// A feature the user picked, and what it was told. Unknown ones, and connectors this
    /// version doesn't have, are kept as they are.
    public struct Feature: Identifiable, Hashable, Codable, Sendable {
        /// Which one it is, since the same feature can be picked twice with other words.
        public let id: UUID
        public let feature: FeatureID
        /// What to look for.
        public var words: String
        /// Looks this many days back, and for calendars this many days ahead.
        public var days: Int?
        /// One of the feature's own choices, such as a type of screenshot.
        public var choice: String?
        /// Nil stands for everything the feature can use.
        private var connectors: [String]?

        /// As versions 1 and 2 saved it, from a source that may be unknown.
        fileprivate init(_ feature: FeatureID, words: String, days: Int?, connector: String) {
            id = UUID()
            self.feature = feature
            self.words = words
            self.days = days
            connectors = [connector]
        }

        public init(
            id: UUID = UUID(), _ feature: FeatureID, words: String = "", days: Int? = nil, choice: String? = nil, sources: Set<SourceKind>? = nil
        ) {
            self.id = id
            self.feature = feature
            self.words = words
            self.days = days
            self.choice = choice
            connectors = sources?.map(\.rawValue).sorted()
        }

        /// The sources to look in. Never more than what was chosen.
        public func sources(of feature: ThingFeature) -> Set<SourceKind> {
            guard let connectors else { return feature.sources }
            return feature.sources.filter { connectors.contains($0.rawValue) }
        }

        /// Whether someone said which sources to use. Otherwise it uses those it can read.
        var hasChosenSources: Bool { connectors != nil }

        public mutating func choose(_ sources: Set<SourceKind>, of feature: ThingFeature) {
            let unknown = (connectors ?? []).filter { SourceKind(rawValue: $0) == nil }
            connectors = (sources.intersection(feature.sources).map(\.rawValue) + unknown).sorted()
        }
    }

    /// What one feature found in a run. The items are part of the run's evidence too.
    public struct Result: Hashable, Codable, Sendable {
        /// The picked feature it belongs to.
        public let id: Feature.ID
        public let items: [ResourceReference]
        /// Why there is nothing, if something went wrong.
        public let failure: String?

        public init(id: Feature.ID, items: [ResourceReference], failure: String? = nil) {
            self.id = id
            self.items = items
            self.failure = failure
        }
    }

    /// A search as versions 1 and 2 saved it.
    struct SavedSearch: Decodable {
        let source: String
        let query: String
        let days: Int?

        /// What each of those sources is searched with now. This list is history: it never
        /// needs a new line.
        private static let features: [String: FeatureID] = [
            "photos": .findPhotos, "files": .findFiles, "nativeCalendar": .upcomingEvents, "contacts": .findPeople,
            "gmail": .findMail, "googleCalendar": .upcomingEvents, "googleTasks": .tasks, "googleDrive": .findFiles, "googleContacts": .findPeople,
        ]

        var feature: Feature {
            Feature(Self.features[source] ?? FeatureID(rawValue: "\(source).find"), words: query, days: days, connector: source)
        }
    }

    /// The picked features that this version knows, with what they are.
    public func known(in things: ThingRegistry) -> [(picked: Feature, thing: ThingContract, feature: ThingFeature)] {
        features.compactMap { picked in things.feature(picked.feature).map { (picked, $0.thing, $0.feature) } }
    }

    public func sources(in things: ThingRegistry) -> Set<SourceKind> {
        known(in: things).reduce(into: []) { $0.formUnion($1.picked.sources(of: $1.feature)) }
    }

    /// The changes it can suggest with the features that were picked.
    public func possibleChanges(in things: ThingRegistry) -> [ThingChange] {
        let sources = sources(in: things)
        return things.changes.filter { change in change.source.map(sources.contains) ?? (!sources.isEmpty || environment != .onDevice) }
    }
}

extension CustomThing.Feature {
    /// The same tool calls the engine validates for any other request (CT-09).
    func calls(in feature: ThingFeature, tools: CapabilityRegistry, now: Date) -> [ToolCall] {
        sources(of: feature).sorted { $0.rawValue < $1.rawValue }.compactMap { source in
            guard let tool = tools.searchTool(for: source) else { return nil }
            var arguments: [String: ArgumentValue] = ["query": .string(words)]
            if let days {
                let span = Double(days) * 86_400
                arguments["after"] = .date(source.isCalendar ? now : now.addingTimeInterval(-span))
                if source.isCalendar { arguments["before"] = .date(now.addingTimeInterval(span)) }
            }
            return ToolCall(tool: tool, arguments: arguments)
        }
    }
}

/// What a Thing may use to work out one of its features for a custom Thing.
public struct FeatureContext: Sendable {
    public let items: SuggestionContext
    public let scope: AccessScope
    /// On this iPhone, and nil while no model can run.
    public let model: (any LanguageModel)?
    public let engine: Engine
    public let limit: Int
    public var now: Date { items.now }
}

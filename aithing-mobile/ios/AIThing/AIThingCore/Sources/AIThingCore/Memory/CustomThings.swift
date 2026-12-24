import Foundation

/// A workflow the user puts together from existing tools. It is data, never code.
public struct CustomThing: Identifiable, Hashable, Codable, Sendable {
    /// 2 added models elsewhere, web search and changes to propose.
    public static let currentVersion = 2

    public enum Trigger: String, CaseIterable, Codable, Sendable {
        case manual
        /// When iOS next allows background work after the sources change.
        case sourceChange
        /// About once a day, at a time iOS chooses (CT-05).
        case daily
    }

    public struct Step: Hashable, Codable, Sendable {
        public var source: SourceKind
        public var query: String
        /// Looks this many days back, and for calendars this many days ahead.
        public var days: Int?

        public init(source: SourceKind, query: String, days: Int? = nil) {
            self.source = source
            self.query = query
            self.days = days
        }
    }

    /// A change it may put in front of the user. There is none that deletes anything.
    /// The Thing it belongs to decides what it does. One that this version doesn't know is kept.
    public struct Proposal: RawRepresentable, Hashable, Codable, Sendable {
        public let rawValue: String

        public init(rawValue: String) {
            self.rawValue = rawValue
        }

        public static let newAlbum = Proposal(rawValue: "newAlbum")
        public static let addToAlbum = Proposal(rawValue: "addToAlbum")
        public static let renameFile = Proposal(rawValue: "renameFile")
        public static let moveFile = Proposal(rawValue: "moveFile")
        public static let addEvent = Proposal(rawValue: "addEvent")
    }

    /// One change the last run came up with. Approving it is up to the user.
    public struct Change: Identifiable, Hashable, Codable, Sendable {
        public let id: UUID
        public let title: String
        /// A line below the title, such as when an event is.
        public let detail: String?
        public let draft: ActionDraft

        public init(id: UUID = UUID(), title: String, detail: String? = nil, draft: ActionDraft) {
            self.id = id
            self.title = title
            self.detail = detail
            self.draft = draft
        }
    }

    public let id: UUID
    public var version: Int
    public var name: String
    public var symbol: String
    public var purpose: String
    public var instructions: String
    public var steps: [Step]
    public var trigger: Trigger
    public var autonomy: Autonomy
    public var notifies: Bool
    public var isEnabled: Bool
    /// Nil uses the model assigned to workflows.
    public var model: ModelID?
    /// Where that model runs. Anywhere but this iPhone, a person has to start every run.
    public var environment = ExecutionEnvironment.onDevice
    public var usesWebSearch = false
    public var proposals: Set<Proposal> = []
    public var lastRun: Run?

    public struct Run: Hashable, Codable, Sendable {
        public let date: Date
        public let text: String
        public let evidence: [ResourceReference]
        public let failure: String?
        public var changes: [Change]?

        public init(
            date: Date = .now, text: String, evidence: [ResourceReference], failure: String? = nil, changes: [Change]? = nil
        ) {
            self.changes = changes
            self.date = date
            self.text = text
            self.evidence = evidence
            self.failure = failure
        }
    }

    public init(
        id: UUID = UUID(), name: String = "", symbol: String = "sparkle.magnifyingglass", purpose: String = "",
        instructions: String = "", steps: [Step] = [], trigger: Trigger = .manual,
        autonomy: Autonomy = .suggest, notifies: Bool = false, isEnabled: Bool = true, model: ModelID? = nil
    ) {
        self.id = id
        version = Self.currentVersion
        self.name = name
        self.symbol = symbol
        self.purpose = purpose
        self.instructions = instructions
        self.steps = steps
        self.trigger = trigger
        self.autonomy = autonomy
        self.notifies = notifies
        self.isEnabled = isEnabled
        self.model = model
    }

    public enum Problem: Error, Equatable {
        case missingName, missingInstructions, noSteps, tooManySteps, unsupportedVersion
        case emptyQuery(SourceKind)
        /// Google content may only be read for something the user is doing.
        case needsManualRun(SourceKind)
        /// Google content never goes to a model elsewhere, whatever the user agrees to, and
        /// contacts only if the user attaches them.
        case neverLeaves(SourceKind)
        /// A model elsewhere needs a review before each run, so it can't run on its own.
        case needsPerson
        case needsSearch(Proposal, SourceKind)
    }

    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(UUID.self, forKey: .id)
        version = try values.decode(Int.self, forKey: .version)
        name = try values.decode(String.self, forKey: .name)
        symbol = try values.decode(String.self, forKey: .symbol)
        purpose = try values.decode(String.self, forKey: .purpose)
        instructions = try values.decode(String.self, forKey: .instructions)
        steps = try values.decode([Step].self, forKey: .steps)
        trigger = try values.decode(Trigger.self, forKey: .trigger)
        autonomy = try values.decode(Autonomy.self, forKey: .autonomy)
        notifies = try values.decode(Bool.self, forKey: .notifies)
        isEnabled = try values.decode(Bool.self, forKey: .isEnabled)
        model = try values.decodeIfPresent(ModelID.self, forKey: .model)
        environment = try values.decodeIfPresent(ExecutionEnvironment.self, forKey: .environment) ?? .onDevice
        usesWebSearch = try values.decodeIfPresent(Bool.self, forKey: .usesWebSearch) ?? false
        proposals = try values.decodeIfPresent(Set<Proposal>.self, forKey: .proposals) ?? []
        lastRun = try values.decodeIfPresent(Run.self, forKey: .lastRun)
    }

    /// Checked when saving and again before every run (CT-07).
    public func validate(things: ThingRegistry) throws(Problem) {
        func isBlank(_ text: String) -> Bool { text.allSatisfy(\.isWhitespace) }
        guard (1...Self.currentVersion).contains(version) else { throw .unsupportedVersion }
        guard !isBlank(name) else { throw .missingName }
        guard !isBlank(instructions) else { throw .missingInstructions }
        let isElsewhere = environment != .onDevice
        // A model elsewhere can work from the instructions alone, such as to plan a trip.
        guard !steps.isEmpty || isElsewhere else { throw .noSteps }
        guard steps.count <= 6 else { throw .tooManySteps }
        guard !isElsewhere || trigger == .manual else { throw .needsPerson }
        for change in things.changes where proposals.contains(change.id) {
            if let source = change.source, !steps.contains(where: { $0.source == source }) { throw .needsSearch(change.id, source) }
        }
        for step in steps {
            guard step.source.isSearchableForOthers || !isElsewhere else { throw .neverLeaves(step.source) }
            guard !step.source.isLive || trigger == .manual else { throw .needsManualRun(step.source) }
            guard !isBlank(step.query) else { throw .emptyQuery(step.source) }
        }
    }

    /// The same tool calls the engine validates for any other request (CT-09).
    public func calls(tools: CapabilityRegistry, now: Date = .now) -> [ToolCall] {
        steps.compactMap { step in
            guard let tool = tools.searchTool(for: step.source) else { return nil }
            var arguments: [String: ArgumentValue] = ["query": .string(step.query)]
            if let days = step.days {
                let span = Double(days) * 86_400
                let isCalendar = step.source.isCalendar
                arguments["after"] = .date(isCalendar ? now : now.addingTimeInterval(-span))
                if isCalendar { arguments["before"] = .date(now.addingTimeInterval(span)) }
            }
            return ToolCall(tool: tool, arguments: arguments)
        }
    }
}

extension Library {
    public func save(_ thing: CustomThing) throws {
        var thing = thing
        thing.version = max(thing.version, CustomThing.currentVersion)
        try db.execute(
            "INSERT OR REPLACE INTO custom_things (id, body) VALUES (?, ?)",
            [.text(thing.id.uuidString), .blob(try JSONEncoder().encode(thing))])
    }

    public func customThings() throws -> [CustomThing] {
        try db.query("SELECT body FROM custom_things") {
            try? JSONDecoder().decode(CustomThing.self, from: $0.data(0))
        }.compactMap(\.self).sorted { $0.name.localizedCompare($1.name) == .orderedAscending }
    }

    public func deleteCustomThing(_ id: CustomThing.ID) throws {
        try db.execute("DELETE FROM custom_things WHERE id = ?", [.text(id.uuidString)])
    }
}

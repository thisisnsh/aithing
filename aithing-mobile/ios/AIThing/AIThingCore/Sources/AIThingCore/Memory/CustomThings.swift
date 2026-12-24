import Foundation

/// A workflow the user puts together from existing tools. It is data, never code.
public struct CustomThing: Identifiable, Hashable, Codable, Sendable {
    public static let currentVersion = 1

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
    public var lastRun: Run?

    public struct Run: Hashable, Codable, Sendable {
        public let date: Date
        public let text: String
        public let evidence: [ResourceReference]
        public let failure: String?

        public init(date: Date = .now, text: String, evidence: [ResourceReference], failure: String? = nil) {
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
    }

    /// Checked when saving and again before every run (CT-07).
    public func validate() throws(Problem) {
        func isBlank(_ text: String) -> Bool { text.allSatisfy(\.isWhitespace) }
        guard version == Self.currentVersion else { throw .unsupportedVersion }
        guard !isBlank(name) else { throw .missingName }
        guard !isBlank(instructions) else { throw .missingInstructions }
        guard !steps.isEmpty else { throw .noSteps }
        guard steps.count <= 6 else { throw .tooManySteps }
        for step in steps {
            guard !step.source.isLive || trigger == .manual else { throw .needsManualRun(step.source) }
            guard !isBlank(step.query) else { throw .emptyQuery(step.source) }
        }
    }

    /// The same tool calls the engine validates for any other request (CT-09).
    public func calls(now: Date = .now) -> [ToolCall] {
        steps.map { step in
            var arguments: [String: ArgumentValue] = ["query": .string(step.query)]
            if let days = step.days {
                let span = Double(days) * 86_400
                let isCalendar = step.source.isCalendar
                arguments["after"] = .date(isCalendar ? now : now.addingTimeInterval(-span))
                if isCalendar { arguments["before"] = .date(now.addingTimeInterval(span)) }
            }
            return ToolCall(tool: CapabilityRegistry.searchTool(for: step.source), arguments: arguments)
        }
    }
}

extension Library {
    public func save(_ thing: CustomThing) throws {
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

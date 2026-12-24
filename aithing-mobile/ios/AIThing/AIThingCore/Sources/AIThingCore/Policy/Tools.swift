import Foundation

public struct ToolID: RawRepresentable, Hashable, Codable, Sendable {
    public let rawValue: String

    public init(rawValue: String) {
        self.rawValue = rawValue
    }
}

public enum ToolEffect: String, Codable, Sendable {
    case read
    /// Changes user data. Always needs an approval for that exact change.
    case modify
}

public enum ArgumentValue: Hashable, Codable, Sendable {
    case string(String)
    case integer(Int)
    case boolean(Bool)
    case strings([String])
    case date(Date)

    var type: ArgumentType {
        switch self {
        case .string: .string
        case .integer: .integer
        case .boolean: .boolean
        case .strings: .strings
        case .date: .date
        }
    }
}

public enum ArgumentType: String, Codable, Sendable {
    case string, integer, boolean, strings, date
}

public struct ToolDefinition: Sendable {
    public struct Parameter: Sendable {
        public let type: ArgumentType
        public let isRequired: Bool

        public init(_ type: ArgumentType, required: Bool = true) {
            self.type = type
            self.isRequired = required
        }
    }

    public let id: ToolID
    public let thing: ThingID
    public let source: SourceKind
    public let effect: ToolEffect
    public let parameters: [String: Parameter]

    public init(
        id: ToolID, thing: ThingID, source: SourceKind,
        effect: ToolEffect, parameters: [String: Parameter]
    ) {
        self.id = id
        self.thing = thing
        self.source = source
        self.effect = effect
        self.parameters = parameters
    }
}

public struct ToolCall: Hashable, Codable, Sendable {
    public let tool: ToolID
    public let arguments: [String: ArgumentValue]

    public init(tool: ToolID, arguments: [String: ArgumentValue]) {
        self.tool = tool
        self.arguments = arguments
    }
}

/// What the user has allowed right now. Built from live state for each run and
/// never from model output, so source text can't widen it (IE-06, PS-11).
public struct AccessScope: Sendable {
    public let enabledThings: Set<ThingID>
    public let authorizations: [SourceKind: SourceAuthorization]

    public init(
        enabledThings: Set<ThingID>,
        authorizations: [SourceKind: SourceAuthorization]
    ) {
        self.enabledThings = enabledThings
        self.authorizations = authorizations
    }

    /// Sources that may be read right now: authorized, and used by a Thing
    /// that is turned on.
    public var readableSources: Set<SourceKind> {
        let used = ThingContract.builtIn.filter { enabledThings.contains($0.id) }.flatMap(\.sources)
        return Set(used.filter { authorizations[$0]?.canRead == true })
    }

    /// Sources that are on but can't be read, so answers can say what they missed.
    public var unreadableSources: [SourceKind] {
        // Two Things can use the same source, such as Mail and Google.
        let expected = Set(ThingContract.builtIn.filter { enabledThings.contains($0.id) }
            .flatMap { $0.expectedSources(authorizations) })
        return SourceKind.allCases.filter { expected.contains($0) && authorizations[$0]?.canRead != true }
    }

    /// A narrower scope, for a custom Thing or a single question. It can't add access.
    public func restricted(to sources: Set<SourceKind>) -> AccessScope {
        AccessScope(
            enabledThings: enabledThings,
            authorizations: authorizations.filter { sources.contains($0.key) })
    }

    func check(_ tool: ToolDefinition) throws(PlanViolation) {
        // Any Thing that is on may use its sources, whichever one a tool is listed under.
        guard ThingContract.builtIn.contains(where: { enabledThings.contains($0.id) && $0.sources.contains(tool.source) }) else {
            throw .thingDisabled(tool.thing)
        }
        guard authorizations[tool.source]?.canRead == true else {
            throw .sourceNotAuthorized(tool.source)
        }
    }
}

public enum PlanViolation: Error, Equatable {
    case empty
    case tooManySteps(limit: Int)
    case unknownTool(ToolID)
    case missingArgument(ToolID, String)
    case unexpectedArgument(ToolID, String)
    case wrongArgumentType(ToolID, String)
    case thingDisabled(ThingID)
    case sourceNotAuthorized(SourceKind)
    /// Changes go through an ActionProposal, never through a plan (IE-07).
    case modifiesData(ToolID)
}

/// The only tools that exist (IE-02). A model can name a tool, but it can't add one.
public struct CapabilityRegistry: Sendable {
    private let tools: [ToolID: ToolDefinition]

    /// Duplicate IDs are a programming error, so this traps rather than letting
    /// one definition quietly replace another.
    public init(_ definitions: [ToolDefinition]) {
        tools = Dictionary(uniqueKeysWithValues: definitions.map { ($0.id, $0) })
    }

    func definition(_ id: ToolID) -> ToolDefinition? { tools[id] }

    /// Checks one call against its schema and the current scope (IE-05).
    @discardableResult
    public func validate(
        _ call: ToolCall, in scope: AccessScope
    ) throws(PlanViolation) -> ToolDefinition {
        guard let tool = tools[call.tool] else { throw .unknownTool(call.tool) }
        for name in call.arguments.keys.sorted() where tool.parameters[name] == nil {
            throw .unexpectedArgument(tool.id, name)
        }
        for (name, parameter) in tool.parameters.sorted(by: { $0.key < $1.key }) {
            guard let value = call.arguments[name] else {
                if parameter.isRequired { throw .missingArgument(tool.id, name) }
                continue
            }
            guard value.type == parameter.type else {
                throw .wrongArgumentType(tool.id, name)
            }
        }
        try scope.check(tool)
        return tool
    }

    /// Accepts a read-only plan or rejects all of it. Nothing runs from a plan
    /// that is only partly valid (XT-02, IE-08).
    public func validateReadPlan(
        _ calls: [ToolCall], in scope: AccessScope, maxSteps: Int = 8
    ) throws(PlanViolation) {
        guard !calls.isEmpty else { throw .empty }
        guard calls.count <= maxSteps else { throw .tooManySteps(limit: maxSteps) }
        for call in calls {
            let tool = try validate(call, in: scope)
            guard tool.effect == .read else { throw .modifiesData(tool.id) }
        }
    }
}

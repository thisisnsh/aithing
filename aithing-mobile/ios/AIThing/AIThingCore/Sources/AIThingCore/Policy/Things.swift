public struct ThingID: RawRepresentable, Hashable, Codable, Sendable {
    public let rawValue: String

    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    public static let photos = ThingID(rawValue: "builtin.photos")
    public static let files = ThingID(rawValue: "builtin.files")
    public static let mail = ThingID(rawValue: "builtin.mail")
    public static let calendar = ThingID(rawValue: "builtin.calendar")
    public static let google = ThingID(rawValue: "builtin.google")
}

public enum ThingTrigger: String, Codable, Sendable {
    case manual
    case naturalLanguage
    case sourceChange
    /// Best effort only. iOS decides when background work runs (PR-10).
    case periodic
}

/// The versioned contract every Thing exposes (IE-01). Declaring a source or tool
/// here grants nothing: authorization is checked separately on each use.
public struct ThingContract: Identifiable, Equatable, Sendable {
    public static let currentVersion = 1

    public let id: ThingID
    public let contractVersion: Int
    public let name: String
    public let purpose: String
    public let sources: [SourceKind]
    public let tools: [ToolID]
    public let triggers: [ThingTrigger]

    public init(
        id: ThingID,
        contractVersion: Int = ThingContract.currentVersion,
        name: String,
        purpose: String,
        sources: [SourceKind],
        tools: [ToolID] = [],
        triggers: [ThingTrigger] = [.manual, .naturalLanguage]
    ) {
        self.id = id
        self.contractVersion = contractVersion
        self.name = name
        self.purpose = purpose
        self.sources = sources
        self.tools = tools
        self.triggers = triggers
    }

    /// The sources to count on. One the user never connected isn't missed while the
    /// Thing has another, such as Google Calendar next to the iPhone's calendars.
    public func expectedSources(_ authorizations: [SourceKind: SourceAuthorization]) -> [SourceKind] {
        let used = sources.filter { (authorizations[$0] ?? .notRequested) != .notRequested }
        return used.isEmpty ? sources : used
    }

    /// Tool lists stay empty until a milestone implements and registers them.
    public static let builtIn: [ThingContract] = [
        ThingContract(
            id: .photos, name: "Photos",
            purpose: "Find and organize the photos you already have.",
            sources: [.photos]),
        ThingContract(
            id: .files, name: "Files",
            purpose: "Search and organize documents in folders you choose.",
            sources: [.files]),
        ThingContract(
            id: .calendar, name: "Calendar",
            purpose: "Understand upcoming events and help you prepare.",
            sources: [.nativeCalendar, .googleCalendar]),
        ThingContract(
            id: .mail, name: "Mail",
            purpose: "Find reservations, deadlines and follow-ups in Gmail.",
            sources: [.gmail]),
        ThingContract(
            id: .google, name: "Google",
            purpose: "Search Gmail, Google Calendar, Drive, Tasks and Contacts together. It can only read.",
            sources: SourceKind.google),
    ]
}

/// What to tell the user about a Thing as a whole.
public enum ThingStatus: Equatable, Sendable {
    case off
    case needsAccess
    /// On, but every source has been refused or has gone away.
    case blocked
    /// On and readable, though some of a source is out of reach.
    case partial
    case ready

    public static func derive(
        for thing: ThingContract,
        isEnabled: Bool,
        authorizations: [SourceKind: SourceAuthorization]
    ) -> ThingStatus {
        guard isEnabled else { return .off }

        let states = thing.expectedSources(authorizations).map { authorizations[$0] ?? .notRequested }
        if states.contains(where: \.canRead) {
            return states.allSatisfy { $0 == .granted } ? .ready : .partial
        }
        return states.contains(.notRequested) ? .needsAccess : .blocked
    }
}

extension ThingContract {
    public static func named(_ id: ThingID) -> ThingContract? { builtIn.first { $0.id == id } }
}

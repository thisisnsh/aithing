public struct ThingID: RawRepresentable, Hashable, Codable, Sendable {
    public let rawValue: String

    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    public static let photos = ThingID(rawValue: "builtin.photos")
    public static let files = ThingID(rawValue: "builtin.files")
    public static let mail = ThingID(rawValue: "builtin.mail")
    public static let calendar = ThingID(rawValue: "builtin.calendar")
    /// Covered every Google service until each one moved to the Thing it belongs to. Still in
    /// the settings of whoever had it on.
    static let formerGoogle = ThingID(rawValue: "builtin.google")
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
    /// The name of an SF Symbol.
    public let symbol: String
    public let purpose: String
    /// A few words for a list, such as "Folders you choose".
    public let summary: String
    /// The ones on this iPhone come first. Empty for a Thing that reads nothing itself and works
    /// with what the others notice.
    public let sources: [SourceKind]
    public let triggers: [ThingTrigger]

    public init(
        id: ThingID,
        contractVersion: Int = ThingContract.currentVersion,
        name: String,
        symbol: String = "square.dashed",
        purpose: String,
        summary: String = "",
        sources: [SourceKind],
        triggers: [ThingTrigger] = [.manual, .naturalLanguage]
    ) {
        self.id = id
        self.contractVersion = contractVersion
        self.name = name
        self.symbol = symbol
        self.purpose = purpose
        self.summary = summary
        self.sources = sources
        self.triggers = triggers
    }

    /// The sources to count on. One the user never connected isn't missed while the
    /// Thing has another, such as Google Calendar next to the iPhone's calendars.
    public func expectedSources(_ authorizations: [SourceKind: SourceAuthorization]) -> [SourceKind] {
        let used = sources.filter { (authorizations[$0] ?? .notRequested) != .notRequested }
        return used.isEmpty ? sources : used
    }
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
        if thing.sources.isEmpty { return .ready }

        let states = thing.expectedSources(authorizations).map { authorizations[$0] ?? .notRequested }
        if states.contains(where: \.canRead) {
            return states.allSatisfy { $0 == .granted } ? .ready : .partial
        }
        return states.contains(.notRequested) ? .needsAccess : .blocked
    }
}

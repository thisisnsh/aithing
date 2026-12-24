import Foundation

/// Settings with a safe starting point: every Thing is off until the user turns
/// it on. A missing value gets its default, and a damaged one the most private choice.
public struct AppSettings: Codable, Equatable, Sendable {
    public var hasCompletedOnboarding = false
    public var onboardingStep = OnboardingStep.welcome
    /// Keys of the tips that were shown.
    public var seenTips: Set<String> = []
    public var appearance = Appearance.system
    private var themeID = Theme.paper.id
    public var theme: Theme {
        get { .named(themeID) }
        set { themeID = newValue.id }
    }
    public var enabledThings: Set<ThingID> = []
    /// Sources on this iPhone that wait for the user, although iOS would let the app read them.
    public var pausedSources: Set<SourceKind> = []
    /// Sources in an account that may be read without asking each time. Only mail can be.
    public var watchedSources: Set<SourceKind> = []
    public var autonomy = Autonomy.approveAndAct
    public var usesPersonalization = true
    public var notifies = false
    public var analyzesInBackground = true
    /// Whether the developer may see how the app is used. Never what is in it.
    public var sharesUsage = true
    public var rating = RatingPrompt()
    /// Nil keeps history until it is deleted by hand.
    public var historyDays: Int?
    /// Calendars the user left out.
    public var hiddenCalendars: Set<String> = []
    /// Where to look for rain. Nil until the user picks a place, and nothing is asked before.
    public var commute: Commute?
    public var assignments: [ModelRole: ModelID] = [:]
    public var providers: [Provider] = []
    /// The user's own Google client, for builds that come without one. Not a secret.
    public var googleClientID = ""
    /// Identifies this installation to ChatGPT sign-in. Random, and not tied to the user.
    public var installationID = "urn:uuid:\(UUID().uuidString.lowercased())"

    private enum CodingKeys: String, CodingKey {
        case hasCompletedOnboarding, onboardingStep, seenTips, appearance, themeID = "theme", enabledThings, pausedSources, watchedSources, autonomy, usesPersonalization
        case notifies, analyzesInBackground, historyDays, hiddenCalendars, assignments, providers, googleClientID, installationID, sharesUsage, rating, commute
    }

    public init() {}

    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        func value<T: Decodable>(_ key: CodingKeys, missing: T, damaged: T) -> T {
            do { return try values.decodeIfPresent(T.self, forKey: key) ?? missing } catch { return damaged }
        }
        let defaults = AppSettings()
        hasCompletedOnboarding = value(.hasCompletedOnboarding, missing: false, damaged: false)
        onboardingStep = value(.onboardingStep, missing: .welcome, damaged: .welcome)
        seenTips = value(.seenTips, missing: [], damaged: [])
        appearance = value(.appearance, missing: .system, damaged: .system)
        themeID = value(.themeID, missing: Theme.paper.id, damaged: Theme.paper.id)
        enabledThings = value(.enabledThings, missing: [], damaged: [])
        pausedSources = value(.pausedSources, missing: [], damaged: Set(SourceKind.allCases.filter { !$0.isLive }))
        watchedSources = value(.watchedSources, missing: [], damaged: [])
        autonomy = value(.autonomy, missing: defaults.autonomy, damaged: .observe)
        usesPersonalization = value(.usesPersonalization, missing: true, damaged: false)
        notifies = value(.notifies, missing: false, damaged: false)
        analyzesInBackground = value(.analyzesInBackground, missing: true, damaged: false)
        sharesUsage = value(.sharesUsage, missing: true, damaged: false)
        rating = value(.rating, missing: RatingPrompt(), damaged: RatingPrompt())
        historyDays = value(.historyDays, missing: nil, damaged: nil)
        hiddenCalendars = value(.hiddenCalendars, missing: [], damaged: [])
        commute = value(.commute, missing: nil, damaged: nil)
        assignments = value(.assignments, missing: [:], damaged: [:])
        providers = value(.providers, missing: [], damaged: [])
        googleClientID = value(.googleClientID, missing: "", damaged: "")
        installationID = value(.installationID, missing: defaults.installationID, damaged: defaults.installationID)
    }
}

/// A folder the user picked, with the bookmark that reopens it (FI-02).
public struct AuthorizedFolder: Codable, Identifiable, Equatable, Sendable {
    public let id: UUID
    public let name: String
    public var bookmark: Data

    public init(id: UUID = UUID(), name: String, bookmark: Data) {
        self.id = id
        self.name = name
        self.bookmark = bookmark
    }
}

/// One JSON file in app-private storage, encrypted while the device is locked and
/// left out of backups (DR-12, PS-09).
public struct ProtectedStore<Value: Codable & Sendable>: Sendable {
    public let url: URL

    public init(directory: URL, name: String) {
        url = directory.appending(path: "\(name).json")
    }

    /// Returns nil if nothing was saved or the contents are damaged. Throws if the
    /// file exists but can't be read, for example while the device is locked, so
    /// that callers don't mistake that for a fresh start and overwrite it.
    public func load() throws -> Value? {
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return nil
        }
        return try? JSONDecoder().decode(Value.self, from: data)
    }

    public func save(_ value: Value) throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        // Readable after the first unlock, because background work runs while locked.
        try JSONEncoder().encode(value).write(
            to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        // An atomic write replaces the file, so this has to be set every time.
        var file = url
        var attributes = URLResourceValues()
        attributes.isExcludedFromBackup = true
        try file.setResourceValues(attributes)
    }

    public func erase() throws {
        do {
            try FileManager.default.removeItem(at: url)
        } catch let error as CocoaError where error.code == .fileNoSuchFile {
            return
        }
    }
}

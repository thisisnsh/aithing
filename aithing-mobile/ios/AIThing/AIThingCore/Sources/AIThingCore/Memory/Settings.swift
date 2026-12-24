import Foundation

/// Settings with a safe starting point: every Thing is off until the user turns
/// it on, and a value that can't be read falls back to its off state.
public struct AppSettings: Codable, Equatable, Sendable {
    public var hasCompletedOnboarding = false
    public var enabledThings: Set<ThingID> = []

    public init() {}

    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        hasCompletedOnboarding =
            (try? values.decode(Bool.self, forKey: .hasCompletedOnboarding)) ?? false
        enabledThings = (try? values.decode(Set<ThingID>.self, forKey: .enabledThings)) ?? []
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
        try JSONEncoder().encode(value).write(to: url, options: [.atomic, .completeFileProtection])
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

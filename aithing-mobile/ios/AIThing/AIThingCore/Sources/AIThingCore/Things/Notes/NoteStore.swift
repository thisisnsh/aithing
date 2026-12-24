import CryptoKit
import Foundation

/// A copy of a note. Notes has no way for other apps to read it, so the user hands them over,
/// with a shortcut or from the share sheet.
public struct NoteCopy: Codable, Hashable, Sendable, Identifiable {
    public enum Origin: String, Codable, Sendable { case shortcut, shared }

    public var id: String
    public var text: String
    public var origin: Origin
    /// When it was written, if the shortcut said so.
    public var created: Date?
    /// When it was changed, or when a change was first noticed.
    public var modified: Date

    public init(id: String = UUID().uuidString, text: String, origin: Origin, created: Date? = nil, modified: Date = .now) {
        self.id = id
        self.text = text
        self.origin = origin
        self.created = created
        self.modified = modified
    }

    /// The first line that says something, as in Notes.
    public var title: String { Self.title(of: text) }

    static func title(of text: String) -> String {
        let line = text.split(whereSeparator: \.isNewline).lazy
            .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "#*-•[]").union(.whitespaces)) }.first { !$0.isEmpty }
        return line.map { $0.count > 80 ? String($0.prefix(79)) + "…" : $0 } ?? "Note"
    }

    /// Changes whenever the text does.
    public var revision: String { "1-" + SHA256.hash(data: Data(text.utf8)).prefix(12).map { String(format: "%02x", $0) }.joined() }
}

/// The copies, one file for each. They can be deleted without touching the notes themselves.
public struct NoteStore: Sendable {
    public struct Change: Equatable, Sendable {
        public var added = 0, changed = 0, removed = 0, total = 0
    }

    /// One note as the shortcut hands it over.
    public struct Incoming: Sendable {
        public let text: String
        public let created: Date?
        public let modified: Date?

        public init(_ text: String, created: Date? = nil, modified: Date? = nil) {
            self.text = text
            self.created = created
            self.modified = modified
        }
    }

    public static let largest = 200_000, most = 20_000

    let directory: URL

    public init(directory: URL) { self.directory = directory }

    private func file(_ id: String) -> URL { directory.appending(path: id + ".json") }

    /// The identifier of every copy.
    public func identifiers() -> [String] {
        ((try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.pathExtension == "json" }.map { $0.deletingPathExtension().lastPathComponent }
    }

    public var isEmpty: Bool { identifiers().isEmpty }

    public func note(_ id: String) -> NoteCopy? {
        // An identifier can come from a saved item, so it may only name a file in here.
        guard !id.contains("/"), !id.contains("..") else { return nil }
        return (try? Data(contentsOf: file(id))).flatMap { try? JSONDecoder().decode(NoteCopy.self, from: $0) }
    }

    public func all() -> [NoteCopy] { identifiers().compactMap(note) }

    public func save(_ note: NoteCopy) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var options: Data.WritingOptions = [.atomic]
        #if os(iOS)
        options.insert(.completeFileProtectionUntilFirstUserAuthentication)
        #endif
        try JSONEncoder().encode(note).write(to: file(note.id), options: options)
    }

    public func remove(_ id: String) throws {
        guard !id.contains("/"), !id.contains("..") else { return }
        try FileManager.default.removeItem(at: file(id))
    }

    public func removeAll() throws {
        if FileManager.default.fileExists(atPath: directory.path) { try FileManager.default.removeItem(at: directory) }
    }

    /// Brings the copies up to date with what the shortcut found. `isAll` says that these are
    /// all notes, so copies of others are of notes that were deleted.
    @discardableResult
    public func take(_ incoming: [Incoming], isAll: Bool, now: Date = .now) throws -> Change {
        // Locked notes come without text. An empty hand-over is a failure, not an empty Notes.
        let incoming = incoming.filter { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.prefix(Self.most)
        guard !incoming.isEmpty else { return Change(total: identifiers().count) }
        var left = all().filter { $0.origin == .shortcut }, change = Change()
        for (new, old) in Self.matches(incoming.map { Incoming(String($0.text.prefix(Self.largest)), created: $0.created, modified: $0.modified) }, left) {
            if let old {
                left.removeAll { $0.id == old.id }
                guard old.text != new.text || new.created != nil && old.created != new.created else { continue }
                var note = old
                if old.text != new.text { change.changed += 1 }
                (note.text, note.created, note.modified) = (new.text, new.created ?? old.created, new.modified ?? now)
                try save(note)
            } else {
                try save(NoteCopy(text: new.text, origin: .shortcut, created: new.created, modified: new.modified ?? new.created ?? now))
                change.added += 1
            }
        }
        if isAll {
            for gone in left { try remove(gone.id) }
            change.removed = left.count
        }
        change.total = identifiers().count
        return change
    }

    /// Shortcuts gives no identifier, so a note is recognized by when it was written, its text,
    /// its title, or most of its lines, in this order.
    static func matches(_ incoming: [Incoming], _ known: [NoteCopy]) -> [(Incoming, NoteCopy?)] {
        var left = Dictionary(uniqueKeysWithValues: known.map { ($0.id, $0) }), found: [Int: NoteCopy] = [:]
        func pair<Key: Hashable>(_ mine: (Incoming) -> Key?, _ theirs: (NoteCopy) -> Key?) {
            var byKey: [Key: [NoteCopy]] = [:]
            for note in left.values.sorted(by: { $0.id < $1.id }) { if let key = theirs(note) { byKey[key, default: []].append(note) } }
            for (index, new) in incoming.enumerated() where found[index] == nil {
                guard let key = mine(new), let match = byKey[key]?.popLast() else { continue }
                found[index] = match
                left[match.id] = nil
            }
        }
        pair({ $0.text }, { $0.text })
        pair({ $0.created.map { Int($0.timeIntervalSince1970) } }, { $0.created.map { Int($0.timeIntervalSince1970) } })
        pair({ NoteCopy.title(of: $0.text) }, { $0.title })
        // Only the few with a new title are left, so comparing each with each is quick.
        func lines(_ text: String) -> Set<String> { Set(text.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.filter { $0.count > 3 }) }
        let open = left.mapValues { lines($0.text) }
        if open.count <= 500 {
            for (index, new) in incoming.enumerated() where found[index] == nil {
                let mine = lines(new.text)
                guard mine.count > 1 else { continue }
                let best = left.keys.map { ($0, Double(mine.intersection(open[$0]!).count) / Double(max(mine.count, open[$0]!.count, 1))) }.max { ($0.1, $1.0) < ($1.1, $0.0) }
                if let best, best.1 >= 0.5 { found[index] = left.removeValue(forKey: best.0) }
            }
        }
        return incoming.indices.map { (incoming[$0], found[$0]) }
    }
}

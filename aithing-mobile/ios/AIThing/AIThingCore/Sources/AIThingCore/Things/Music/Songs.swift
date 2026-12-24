import Foundation

/// A song in the user's library, as the index keeps it.
public struct Song: Hashable, Sendable {
    public var id: String
    public var title: String
    public var artist: String
    public var album: String
    public var genres: [String]
    public var plays: Int
    public var lastPlayed: Date?
    public var added: Date?

    public init(id: String, title: String, artist: String, album: String = "", genres: [String] = [], plays: Int = 0, lastPlayed: Date? = nil, added: Date? = nil) {
        self.id = id
        self.title = title
        self.artist = artist
        self.album = album
        self.genres = genres
        self.plays = plays
        self.lastPlayed = lastPlayed
        self.added = added
    }

    public var reference: ResourceReference { ResourceReference(source: .music, identifier: id) }

    /// Changes when it was played, so what someone likes stays current.
    public var revision: String { "1-\(plays)-\(Int(lastPlayed?.timeIntervalSince1970 ?? 0))-\(title.count + artist.count + album.count)" }

    public var resource: (Resource, [IndexedChunk]) {
        var details = ["artist": artist, "album": album, "genres": genres.joined(separator: "|"), "plays": "\(plays)"]
        details["played"] = lastPlayed.map { "\(Int($0.timeIntervalSince1970))" }
        // The moments it suits are words to find it by.
        let words = [title, artist, album, genres.joined(separator: ", "), Mix.allCases.filter { $0.suits(self) == true }.map(\.name).joined(separator: ", ")]
        return (
            Resource(reference: reference, revision: revision, kind: .song, title: title, created: added, modified: lastPlayed, details: details),
            [IndexedChunk(text: words.filter { !$0.isEmpty }.joined(separator: "\n"))])
    }
}

extension Resource {
    public var song: Song? {
        guard kind == .song else { return nil }
        return Song(
            id: reference.identifier, title: title, artist: details["artist"] ?? "", album: details["album"] ?? "",
            genres: details["genres"]?.split(separator: "|").map(String.init) ?? [], plays: details["plays"].flatMap(Int.init) ?? 0,
            lastPlayed: details["played"].flatMap(Double.init).map(Date.init(timeIntervalSince1970:)), added: created)
    }
}

/// A playlist that the user has. Its identifier can't be mistaken for a song's.
public enum PlaylistItem {
    private static let prefix = "playlist:"

    public static func resource(id: String, name: String, detail: String?, played: Date?) -> (Resource, [IndexedChunk]) {
        let text = [name, detail ?? ""].filter { !$0.isEmpty }.joined(separator: "\n")
        return (
            Resource(
                reference: ResourceReference(source: .music, identifier: prefix + id), revision: "1-\(text.count)-\(Int(played?.timeIntervalSince1970 ?? 0))-\(name)",
                kind: .playlist, title: name, modified: played),
            [IndexedChunk(text: text)])
    }

    public static func id(_ identifier: String) -> String? { identifier.hasPrefix(prefix) ? String(identifier.dropFirst(prefix.count)) : nil }
}

/// Songs for a moment, picked by rules from what is in the library.
public enum Mix: String, CaseIterable, Sendable {
    case commute, workout, rainyDay, forgotten

    public var name: String {
        switch self {
        case .commute: "Commute"
        case .workout: "Workout"
        case .rainyDay: "Rainy day"
        case .forgotten: "Forgotten favorites"
        }
    }

    public var detail: String {
        switch self {
        case .commute: "What you play most these days"
        case .workout: "Songs with energy"
        case .rainyDay: "Calm songs"
        case .forgotten: "Played a lot once, but not for months"
        }
    }

    private static let lively = ["dance", "electro", "house", "techno", "hip-hop", "hip hop", "rap", "metal", "rock", "punk", "drum", "edm", "reggaeton", "disco", "funk"]
    private static let calm = ["jazz", "classical", "ambient", "singer", "folk", "acoustic", "blues", "soul", "piano", "new age", "chill", "lo-fi", "lofi", "bossa"]

    /// Whether the genre fits. Nil where the genre doesn't matter, or isn't known.
    func suits(_ song: Song) -> Bool? {
        guard !song.genres.isEmpty else { return nil }
        let genres = song.genres.joined(separator: ",").lowercased()
        return switch self {
        case .workout: Self.lively.contains(where: genres.contains) && !Self.calm.contains(where: genres.contains)
        case .rainyDay: Self.calm.contains(where: genres.contains) && !Self.lively.contains(where: genres.contains)
        case .commute, .forgotten: nil
        }
    }

    /// Fewer make no playlist.
    public static let fewest = 8

    public func songs(from library: [Song], now: Date = .now, limit: Int = 30) -> [Song] {
        let day = 86_400.0
        func since(_ song: Song) -> Double { song.lastPlayed.map { now.timeIntervalSince($0) / day } ?? .infinity }
        let fitting: [Song] = switch self {
        case .commute: library.filter { $0.plays > 1 && since($0) < 60 }
        case .workout, .rainyDay: library.filter { suits($0) == true }
        case .forgotten: library.filter { $0.plays >= 10 && since($0) > 180 && $0.lastPlayed != nil }
        }
        return Self.varied(fitting.sorted { ($0.plays, $1.id) > ($1.plays, $0.id) }, limit: limit)
    }

    /// The best first, with at most a few by the same artist, and no song twice.
    static func varied(_ songs: [Song], limit: Int, perArtist: Int = 4) -> [Song] {
        var count: [String: Int] = [:], seen: Set<String> = [], picked: [Song] = []
        for song in songs where picked.count < limit {
            let artist = song.artist.lowercased()
            guard count[artist, default: 0] < perArtist, seen.insert("\(artist)|\(song.title.lowercased())").inserted else { continue }
            count[artist, default: 0] += 1
            picked.append(song)
        }
        return picked
    }
}

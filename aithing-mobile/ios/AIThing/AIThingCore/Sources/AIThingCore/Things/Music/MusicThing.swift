import Foundation

extension ThingID {
    public static let music = ThingID(rawValue: "builtin.music")
}

extension FeatureID {
    public static let findSongs = FeatureID(rawValue: "music.find")
    public static let forgottenFavorites = FeatureID(rawValue: "music.forgotten")
    public static let concerts = FeatureID(rawValue: "music.concerts")
}

extension ToolID {
    public static let searchMusic = ToolID(rawValue: "music.search")
    public static let createPlaylist = ToolID(rawValue: "music.createPlaylist")
}

extension SuggestionKind {
    public static let forgottenFavorites = SuggestionKind(rawValue: "forgottenFavorites")
    public static let concert = SuggestionKind(rawValue: "concert")
}

extension CustomThing.Proposal {
    public static let newPlaylist = CustomThing.Proposal(rawValue: "newPlaylist")
}

extension ActionDraft {
    public static func createPlaylist(named name: String, songs: [ResourceReference]) -> ActionDraft {
        ActionDraft(call: ToolCall(tool: .createPlaylist, arguments: ["name": .string(name), "songs": .strings(songs.map(\.identifier))]), targets: songs)
    }
}

public struct MusicThing: ThingModule {
    public init() {}

    public let contract = ThingContract(
        id: .music, name: "Music", symbol: "music.note", purpose: "Find songs, make playlists, and bring back what you once loved.",
        summary: "Playlists from your own library", sources: [.music])

    public let features = [
        ThingFeature(id: .findSongs, name: "Find songs", symbol: "magnifyingglass", sources: [.music], work: .search, settings: [.words(isOptional: false)]),
        ThingFeature(
            id: .forgottenFavorites, name: "Forgotten favorites", symbol: "clock.arrow.circlepath", sources: [.music],
            work: .suggestions([.forgottenFavorites]), importance: 0.6, subject: "forgotten favorites", phrases: #"\bforgotten (favou?rites?|songs?)\b"#),
        ThingFeature(
            id: .concerts, name: "Before a concert", symbol: "music.mic", sources: [.music], work: .suggestions([.concert]), importance: 1.2,
            subject: "playlists for concerts", joinsLinks: .all, phrases: #"\bconcerts?\b"#),
    ]

    public let tools = [
        ToolDefinition(id: .searchMusic, thing: .music, source: .music, effect: .read, parameters: ToolDefinition.search),
        ToolDefinition(id: .createPlaylist, thing: .music, source: .music, effect: .modify,
                       parameters: ["name": .init(.string), "songs": .init(.strings)], approval: "Create Playlist"),
    ]

    // MARK: Suggestions

    public func suggestions(from context: SuggestionContext) async throws -> [Suggestion] {
        let songs = try await context.resources(.music).compactMap(\.song), calendar = Calendar(identifier: .gregorian)
        guard !songs.isEmpty else { return [] }
        var found: [Suggestion] = []
        let forgotten = Mix.forgotten.songs(from: songs, now: context.now)
        if forgotten.count >= Mix.fewest {
            let parts = calendar.dateComponents([.year, .month], from: context.now)
            let artists = Self.artists(forgotten).prefix(2).map(\.name).filter { !$0.isEmpty }
            found.append(Suggestion(
                // At most once in a quarter of a year.
                key: "forgotten|\(parts.year!)|\((parts.month! - 1) / 3)", kind: .forgottenFavorites, title: "\(forgotten.count) songs you used to love",
                reason: artists.isEmpty ? "You haven’t played them for months." : "You haven’t played them for months. Among them: \(artists.formatted(.list(type: .and))).",
                confidence: .likely, evidence: forgotten.map(\.reference), action: .createPlaylist(named: Mix.forgotten.name, songs: forgotten.map(\.reference))))
        }
        let ahead = try await context.clues().filter { clue in clue.period.map { $0.end > context.now && $0.start < context.now.addingTimeInterval(60 * 86_400) } == true }
        var artists: Set<String> = []
        for clue in ahead.sorted(by: { $0.period!.start < $1.period!.start }) {
            guard let concert = Self.concert(clue.title, in: songs), artists.insert(concert.artist).inserted else { continue }
            let day = clue.period!.start.formatted(.dateTime.weekday(.wide).month(.wide).day())
            found.append(Suggestion(
                key: "concert|\(concert.artist.lowercased())|\(Int(clue.period!.start.timeIntervalSince1970 / 86_400))", kind: .concert,
                title: "Get ready for \(concert.artist)", reason: "“\(clue.title)” is on \(day).", confidence: .likely,
                evidence: clue.items + concert.songs.map(\.reference), action: .createPlaylist(named: concert.artist, songs: concert.songs.map(\.reference)), due: clue.period!.end))
        }
        return found
    }

    private static let hint = try! NSRegularExpression(pattern: #"\b(concert|live|tour|gig|festival|show|tickets?|arena)\b"#, options: .caseInsensitive)

    /// The artist an event is about. Many are named like a place or an everyday word, so the
    /// title has to be just the name, or say that it's a concert.
    static func concert(_ title: String, in songs: [Song]) -> (artist: String, songs: [Song])? {
        func words(_ text: String) -> String { " " + text.lowercased().split { !$0.isLetter && !$0.isNumber }.joined(separator: " ") + " " }
        let name = words(title), isConcert = hint.firstMatch(in: title, range: NSRange(title.startIndex..., in: title)) != nil
        let match = artists(songs).filter { artist in
            let its = words(artist.name)
            guard artist.songs.count >= 5, its.count > 4 else { return false }
            return isConcert ? name.contains(its) : name == its
        }.max { $0.name.count < $1.name.count }
        return match.map { ($0.name, Mix.varied($0.songs.sorted { $0.plays > $1.plays }, limit: 30, perArtist: 30)) }
    }

    /// The most played first.
    static func artists(_ songs: [Song]) -> [(name: String, songs: [Song], plays: Int)] {
        Dictionary(grouping: songs.filter { !$0.artist.isEmpty }) { $0.artist.lowercased() }.values
            .map { ($0[0].artist, $0, $0.reduce(0) { $0 + $1.plays }) }.sorted { ($0.2, $1.0) > ($1.2, $0.0) }
    }

    public func offers(from suggestions: [Suggestion], in context: OfferContext) -> [Offer] {
        suggestions.map { suggestion in
            let isConcert = suggestion.kind == .concert, songs = suggestion.action?.targets.count ?? 0
            return Offer(
                id: suggestion.id.uuidString, thing: id, feature: isConcert ? .concerts : .forgottenFavorites, title: suggestion.title,
                detail: isConcert ? "\(contract.name), \(songs) songs from your library" : "\(contract.name), not played for months", reason: suggestion.reason,
                items: suggestion.action?.targets ?? suggestion.evidence, suggestions: [suggestion], draft: suggestion.action,
                heading: .init("New playlist", suggestion.reason), opens: .review)
        }
    }

    /// Songs for the way, if a trip is ahead.
    public func additions(to group: LinkedGroup, in context: SuggestionContext) async throws -> [CustomThing.Change] {
        guard await context.canRead(.music), let period = group.period, period.end > context.now, group.clues.contains(where: \.isAway) else { return [] }
        let songs = Mix.commute.songs(from: try await context.resources(.music).compactMap(\.song), now: context.now)
        guard songs.count >= Mix.fewest else { return [] }
        let name = group.name ?? group.plainName
        return [.init(title: "Make a playlist: \(name)", detail: "\(songs.count) songs you play these days", draft: .createPlaylist(named: name, songs: songs.map(\.reference)))]
    }

    // MARK: Ask

    private static let asked = #"\b(music|songs?|artists?|bands?|listen\w*|playlists?)\b"#

    /// What is played most, counted here, because models can't.
    public func facts(for question: String, in context: SuggestionContext) async throws -> [ThingFact] {
        guard ThingChange.matches(Self.asked, question) else { return [] }
        let songs = try await context.resources(.music).compactMap(\.song), top = songs.filter { $0.plays > 0 }.sorted { ($0.plays, $1.id) > ($1.plays, $0.id) }.prefix(8)
        guard !top.isEmpty else { return [] }
        return [
            ThingFact("Most played artists: \(Self.artists(songs).filter { $0.plays > 0 }.prefix(8).map { "\($0.name), \($0.plays) plays" }.joined(separator: "; ")).", []),
            ThingFact("Most played songs: \(top.map { "\($0.title) by \($0.artist), \($0.plays) plays" }.joined(separator: "; ")).", top.map(\.reference)),
        ]
    }

    public let changes = [
        ThingChange(
            id: .newPlaylist, name: "Create a playlist", tool: .createPlaylist, source: .music, items: 40,
            rule: { _ in
                "Name one new playlist for the songs that were found. \"name\" is the playlist's name. "
                    + CustomThing.Proposal.newPlaylist.example(#""name":"Evening","items":[]"#)
            },
            draft: { idea, material in
                let songs = material.hits.filter { $0.resource.kind == .song }.map(\.id)
                guard !songs.isEmpty else { return nil }
                return .init(title: "New playlist: \(idea.name)", draft: .createPlaylist(named: idea.name, songs: songs))
            },
            isAskedFor: { ThingChange.matches(#"\b(make|create|build|put together)\b.*\bplaylists?\b"#, $0) }),
    ]
}

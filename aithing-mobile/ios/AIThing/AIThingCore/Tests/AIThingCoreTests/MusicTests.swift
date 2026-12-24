import Foundation
import Testing
@testable import AIThingCore

/// Everything here is made up.
struct MusicTests {
    private let now = Date.now
    private func song(_ n: Int, _ artist: String, _ genres: [String] = [], plays: Int = 0, daysAgo: Double? = nil) -> Song {
        Song(id: "\(artist)-\(n)", title: "Song \(n)", artist: artist, genres: genres, plays: plays, lastPlayed: daysAgo.map { now.addingTimeInterval(-$0 * 86_400) })
    }

    private func library(_ songs: [Song]) async throws -> Library {
        let library = try Library(url: nil)
        for song in songs { let (item, chunks) = song.resource; try await library.index(item, chunks: chunks, space: nil) }
        return library
    }

    private let scope = AccessScope(enabledThings: [.music, .calendar], authorizations: [.music: .granted, .nativeCalendar: .granted])

    @Test func songsSurviveTheIndex() async throws {
        let one = Song(id: "a", title: "Rain", artist: "The Pines", album: "Weather", genres: ["Jazz", "Soul"], plays: 3, lastPlayed: Date(timeIntervalSince1970: 1_000), added: Date(timeIntervalSince1970: 500))
        let library = try await library([one])
        #expect(try await library.resources(SearchFilter(sources: [.music])).first?.song == one)
        #expect(one.resource.1[0].text.contains("Rainy day"))
    }

    @Test func mixesPickWhatFits() {
        let songs = (0..<6).map { song($0, "Volt", ["Dance"], plays: 5, daysAgo: 3) } + (0..<3).map { song($0, "Pines", ["Jazz"], plays: 20, daysAgo: 400) } + [song(9, "Mist", [], plays: 1)]
        #expect(Mix.workout.songs(from: songs).map(\.artist) == ["Volt", "Volt", "Volt", "Volt"])
        #expect(Mix.rainyDay.songs(from: songs).count == 3 && Mix.forgotten.songs(from: songs).count == 3)
        #expect(Set(Mix.commute.songs(from: songs).map(\.artist)) == ["Volt"])
        // The same song from two albums counts once.
        #expect(Mix.varied([song(1, "A"), Song(id: "x", title: "song 1", artist: "a")], limit: 5).count == 1)
    }

    @Test func anArtistNamedLikeAPlaceIsNoConcert() {
        let songs = (0..<5).map { song($0, "Lisbon") } + (0..<5).map { song($0, "The Pines") } + [song(0, "Rare")]
        #expect(MusicThing.concert("Trip to Lisbon", in: songs) == nil)
        #expect(MusicThing.concert("The Pines", in: songs)?.artist == "The Pines")
        #expect(MusicThing.concert("The Pines live at the arena", in: songs)?.songs.count == 5)
        #expect(MusicThing.concert("Rare concert", in: songs) == nil)
        #expect(MusicThing.concert("Pinescone concert", in: songs) == nil)
    }

    @Test func suggestsForgottenOnesAndConcerts() async throws {
        let library = try await library((0..<12).map { song($0, "Artist \($0 % 4)", plays: 15, daysAgo: 300) } + (0..<5).map { song($0, "The Pines", plays: 2, daysAgo: 10) })
        let event = Resource(
            reference: .init(source: .nativeCalendar, identifier: "e"), revision: "1", kind: .event, title: "The Pines tour", created: now.addingTimeInterval(5 * 86_400), ends: now.addingTimeInterval(5 * 86_400 + 7_200))
        try await library.index(event, chunks: [], space: nil)
        let context = SuggestionContext(library: library, scope: scope)
        try await library.replaceClues(try await CalendarThing().clues(from: context) ?? [], of: .calendar)
        let music = MusicThing(), found = try await music.suggestions(from: context)
        #expect(found.map(\.kind) == [.forgottenFavorites, .concert])
        #expect(found[1].title == "Get ready for The Pines" && found[1].action?.targets.count == 5)
        #expect(music.offers(from: found, in: OfferContext()).allSatisfy { $0.opens == .review })
    }

    @Test func songsAreSearchedOnlyWhenAskedFor() async throws {
        let library = try await library([Song(id: "p", title: "Paris", artist: "The Pines", plays: 4)])
        let engine = Engine(library: library)
        func hits(_ question: String) async throws -> [String] {
            var found: [SearchHit] = []
            for try await event in engine.ask(question, scope: scope, model: nil, embedder: nil, usesMemory: false) { if case .evidence(let hits) = event { found = hits } }
            return found.map(\.id.identifier)
        }
        #expect(try await hits("When do I fly to Paris?").isEmpty)
        #expect(try await hits("Which song is called Paris?") == ["p"])
        let facts = try await MusicThing().facts(for: "Which artist do I listen to most?", in: SuggestionContext(library: library, scope: scope))
        #expect(facts.first?.text == "Most played artists: The Pines, 4 plays.")
    }
}

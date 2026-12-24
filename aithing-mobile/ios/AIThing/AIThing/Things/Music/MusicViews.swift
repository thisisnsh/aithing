import AIThingCore
import MusicKit
import SwiftUI

/// Playlists for a moment. Ones with too few songs aren't offered.
struct Mixes: View {
    @Environment(Router.self) private var router
    let data: ThingData
    @State private var mixes: [(mix: Mix, songs: [AIThingCore.Song])]?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            GroupTitle("Make a playlist")
            if let mixes {
                if mixes.isEmpty { Note("There aren’t enough songs in your library yet. Songs count once you’ve added them to it.") }
                ForEach(mixes, id: \.mix) { mix, songs in
                    Button {
                        router.review = ReviewRequest(
                            title: mix.name, detail: "\(mix.detail). From your library.", draft: .createPlaylist(named: mix.name, songs: songs.map(\.reference)))
                    } label: {
                        ItemRow(title: mix.name, detail: "\(mix.detail), \(songs.count) songs", leading: IconTile(symbol: mix.symbol)) { Chevron() }
                    }
                    .buttonStyle(.row)
                }
            } else { LoadingRow("Looking through your songs") }
        }
        .task(id: data.count(.music)) {
            let songs = await data.items(SearchFilter(sources: [.music])).compactMap(\.song)
            mixes = await Task.detached { Mix.allCases.map { ($0, $0.songs(from: songs)) }.filter { $0.1.count >= Mix.fewest } }.value
        }
    }
}

extension Mix {
    var symbol: String {
        switch self {
        case .commute: "tram"
        case .workout: "figure.run"
        case .rainyDay: "cloud.rain"
        case .forgotten: "clock.arrow.circlepath"
        }
    }
}

struct Cover: View {
    let identifier: String
    let side: CGFloat
    @State private var artwork: Artwork?

    var body: some View {
        Group {
            if let artwork { ArtworkImage(artwork, width: side, height: side) } else {
                Image(systemName: "music.note").font(.system(size: side * 0.4)).foregroundStyle(.secondaryText)
                    .frame(width: side, height: side).background(.group)
            }
        }
        .clipShape(.rect(cornerRadius: side * 0.24, style: .continuous))
        .accessibilityHidden(true)
        .task(id: identifier) { artwork = try? await MusicConnector.songs([identifier]).first?.artwork }
    }
}

struct SongCard: View {
    let song: Resource

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Cover(identifier: song.reference.identifier, side: 56)
            Text(song.title).font(.subheadline.weight(.semibold)).foregroundStyle(.ink).lineLimit(2)
            Text(song.song?.artist ?? "").font(.caption).foregroundStyle(.secondaryText).lineLimit(1)
        }
        .padding(14).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

struct SongPage: View {
    @Environment(\.openURL) private var openURL
    let song: AIThingCore.Song
    @State private var problem: String?

    var body: some View {
        Page(title: song.title, detail: [song.artist, song.album].filter { !$0.isEmpty }.joined(separator: ", "), picture: Cover(identifier: song.id, side: 120).erased) {
            VStack(alignment: .leading, spacing: 10) {
                Button("Play in Music") { play() }.buttonStyle(.main)
                if let link = song.spotify { Button("Open in Spotify") {
                    Usage.tap("spotify", on: "song")
                    openURL(link)
                }.buttonStyle(.soft) }
                if let problem { Text(problem).font(.subheadline).foregroundStyle(.warning) }
            }
            .padding(.vertical, 12)
            if song.plays > 0 { ItemRow(title: "Played", detail: song.plays == 1 ? "Once" : "\(song.plays.formatted()) times") }
            if let last = song.lastPlayed { ItemRow(title: "Last played", detail: last.formatted(date: .long, time: .omitted)) }
            if !song.genres.isEmpty { ItemRow(title: "Genre", detail: song.genres.joined(separator: ", ")) }
            Note("Open in Spotify looks for the title and the artist there.")
        }
    }

    private func play() {
        Usage.tap("play", on: "song")
        Task {
            do {
                guard let song = try await MusicConnector.songs([song.id]).first else { return problem = "This song isn’t in your library anymore." }
                SystemMusicPlayer.shared.queue = [song]
                try await SystemMusicPlayer.shared.play()
                problem = nil
            } catch { problem = "Music couldn’t play this song. \(error.localizedDescription)" }
        }
    }
}

struct PlaylistPage: View {
    let playlist: Resource
    @State private var tracks: [String]?
    @State private var problem: String?

    var body: some View {
        Page(title: playlist.title, detail: "A playlist in Music") {
            Button("Play in Music") {
                Usage.tap("play", on: "playlist")
                Task {
                    do {
                        guard let found = try await MusicConnector.playlist(playlist.reference.identifier) else { return problem = "This playlist isn’t in your library anymore." }
                        SystemMusicPlayer.shared.queue = [found]
                        try await SystemMusicPlayer.shared.play()
                        problem = nil
                    } catch { problem = "Music couldn’t play this playlist. \(error.localizedDescription)" }
                }
            }
            .buttonStyle(.main).padding(.vertical, 12)
            if let problem { Text(problem).font(.subheadline).foregroundStyle(.warning) }
            if let tracks {
                if tracks.isEmpty { Note("No songs could be read.") }
                ForEach(Array(tracks.enumerated()), id: \.offset) { ItemRow(title: $0.element) }
            } else { LoadingRow("Reading the playlist") }
        }
        .task {
            let found = try? await MusicConnector.playlist(playlist.reference.identifier)?.with([.tracks])
            tracks = found?.tracks?.map { "\($0.title), \($0.artistName)" } ?? []
        }
    }
}

extension AIThingCore.Song {
    var spotify: URL? {
        URL(string: "https://open.spotify.com/search")?.appending(path: "\(artist) \(title)".replacingOccurrences(of: "/", with: " "))
    }
}

/// The name and the songs of a new playlist.
struct PlaylistReview: View {
    let context: ElementContext
    @Binding var draft: ActionDraft
    @State private var songs: [Resource] = []

    init(context: ElementContext, draft: Binding<ActionDraft>) {
        self.context = context
        _draft = draft
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            TextField("Playlist name", text: Binding(get: { draft.text("name") }, set: { draft = draft.setting("name", to: .string($0)) }))
                .submitLabel(.done).field()
            Text("\(draft.targets.count) \(draft.targets.count == 1 ? "song" : "songs"). Tap one to leave it out.")
                .font(.subheadline).foregroundStyle(.secondaryText).contentTransition(.numericText()).padding(.horizontal, 2)
            LazyVStack(spacing: 0) {
                ForEach(songs) { song in
                    let isIn = draft.targets.contains(song.reference)
                    Button {
                        draft = draft.setting(targets: songs.map(\.reference).filter { $0 == song.reference ? !isIn : draft.targets.contains($0) }, in: "songs")
                    } label: {
                        ItemRow(title: song.title, detail: song.song?.artist, leading: Cover(identifier: song.reference.identifier, side: 42)) {
                            Image(systemName: isIn ? "checkmark.circle.fill" : "circle").font(.title3).foregroundStyle(isIn ? .ink : .secondaryText)
                        }
                        .opacity(isIn ? 1 : 0.5)
                    }
                    .buttonStyle(.row).accessibilityAddTraits(isIn ? .isSelected : [])
                }
            }
        }
        .task { songs = await context.data.resources(context.items) }
    }
}

#Preview("A song") { NavigationStack { SongPage(song: PreviewData.song) }.previewed() }
#Preview("A song, dark") { NavigationStack { SongPage(song: PreviewData.song) }.previewed().preferredColorScheme(.dark) }
#Preview("A song, large text") { NavigationStack { SongPage(song: PreviewData.song) }.previewed().dynamicTypeSize(.accessibility2) }

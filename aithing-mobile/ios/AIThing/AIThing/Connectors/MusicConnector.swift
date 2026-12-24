import AIThingCore
import MediaPlayer
import MusicKit
import SwiftUI

/// The music library on this iPhone. Apple is asked for nothing: only what is on the iPhone is
/// read, and only names, genres and how often something was played.
struct MusicConnector: Connector {
    let source = SourceKind.music
    // Songs are found by their names and genres, not by what they mean.
    let isEmbedded = false

    func authorization() -> SourceAuthorization {
        switch MusicAuthorization.currentStatus {
        case .notDetermined: .notRequested
        case .authorized: .granted
        case .restricted: .restricted
        case .denied: .denied
        @unknown default: .denied
        }
    }

    func request() async -> SourceAuthorization {
        _ = await MusicAuthorization.request()
        return authorization()
    }

    func observe(_ changed: @escaping @Sendable () -> Void) -> AnyObject? { LibraryChanges(changed) }

    func read(_ pass: ReadingPass) async throws -> Bool {
        var songs: [String: AIThingCore.Song] = [:]
        var request = MusicLibraryRequest<MusicKit.Song>()
        request.limit = 500
        while true {
            try Task.checkCancellation()
            let page = try await request.response().items
            for song in page { songs[song.id.rawValue] = Self.song(song) }
            guard page.count == 500 else { break }
            request.offset = (request.offset ?? 0) + 500
        }
        var items = songs.mapValues(\.resource)
        for playlist in try await MusicLibraryRequest<MusicKit.Playlist>().response().items {
            let found = PlaylistItem.resource(id: playlist.id.rawValue, name: playlist.name, detail: playlist.standardDescription, played: playlist.lastPlayedDate)
            items[found.0.reference.identifier] = found
        }
        let found = items
        return try await IndexPass.run(
            pass.library, source: .music, current: found.mapValues(\.0.revision), checkpoint: { try Task.checkCancellation() }, progress: pass.progress
        ) { found[$0] }
    }

    private static func song(_ song: MusicKit.Song) -> AIThingCore.Song {
        AIThingCore.Song(
            // Every song also has the genre "Music".
            id: song.id.rawValue, title: song.title, artist: song.artistName, album: song.albumTitle ?? "", genres: song.genreNames.filter { $0 != "Music" },
            plays: song.playCount ?? 0, lastPlayed: song.lastPlayedDate, added: song.libraryAddedDate)
    }

    static func songs(_ identifiers: [String]) async throws -> [MusicKit.Song] {
        var request = MusicLibraryRequest<MusicKit.Song>()
        request.filter(matching: \.id, memberOf: identifiers.map { MusicItemID($0) })
        // MusicKit says only "Unknown error" where there is no music library.
        guard let items = try? await request.response().items else { throw Problem.unreachable }
        let found = Dictionary(items.map { ($0.id.rawValue, $0) }, uniquingKeysWith: { first, _ in first })
        return identifiers.compactMap { found[$0] }
    }

    static func playlist(_ identifier: String) async throws -> MusicKit.Playlist? {
        guard let id = PlaylistItem.id(identifier) else { return nil }
        var request = MusicLibraryRequest<MusicKit.Playlist>()
        request.filter(matching: \.id, equalTo: MusicItemID(id))
        return try await request.response().items.first
    }

    enum Problem: Error, LocalizedError {
        case unreachable
        var errorDescription: String? { "Your music library can’t be reached right now." }
    }

    func picture(of item: ResourceReference, side: CGFloat) -> AnyView? { Cover(identifier: item.identifier, side: side).erased }
    func original(_ item: Resource, close: @escaping () -> Void) -> AnyView? { item.song.map { SongPage(song: $0).erased } ?? PlaylistPage(playlist: item).erased }

    // MARK: Changing

    func describe(_ draft: ActionDraft) async throws -> ChangeDescription {
        guard draft.call.tool == .createPlaylist else { throw ActionRefusal.invalid(.unknownTool(draft.call.tool)) }
        var arguments = draft.call.arguments
        let there = try await Self.songs(arguments.strings("songs")).map(\.id.rawValue)
        guard !there.isEmpty else { throw ActionRunner.Problem.nothingLeft }
        arguments["songs"] = .strings(there)
        return ChangeDescription(
            call: ToolCall(tool: draft.call.tool, arguments: arguments), targets: there,
            effect: "Create the playlist “\(arguments.string("name"))” in Music with \(there.count == 1 ? "1 song" : "\(there.count) songs"). AI Thing can’t remove it again, but you can in Music.",
            revision: there.joined(separator: ","))
    }

    func perform(_ proposal: ActionProposal, _ library: Library) async throws -> ActionRunner.Outcome {
        guard proposal.call.tool == .createPlaylist else { throw ActionRefusal.invalid(.unknownTool(proposal.call.tool)) }
        let songs = try await Self.songs(proposal.targets), name = proposal.call.arguments.string("name")
        guard !songs.isEmpty else { throw ActionRunner.Problem.nothingLeft }
        let playlist = try await MusicLibrary.shared.createPlaylist(name: name, items: songs)
        // Read back instead of assuming that it worked (XT-06). Music can need a moment for it.
        let count = (try? await playlist.with([.tracks]))?.tracks?.count
        return .init(
            message: "Created the playlist “\(name)”\(count.map { " with \($0) of \(songs.count) songs" } ?? "").",
            outcome: count.map { $0 >= songs.count ? .succeeded : .partial } ?? .succeeded)
    }
}

private final class LibraryChanges: @unchecked Sendable {
    private let token: any NSObjectProtocol

    init(_ changed: @escaping @Sendable () -> Void) {
        MPMediaLibrary.default().beginGeneratingLibraryChangeNotifications()
        token = NotificationCenter.default.addObserver(forName: .MPMediaLibraryDidChange, object: nil, queue: nil) { _ in changed() }
    }

    deinit {
        NotificationCenter.default.removeObserver(token)
        MPMediaLibrary.default().endGeneratingLibraryChangeNotifications()
    }
}

import AIThingCore
import SwiftUI

struct MusicInterface: ThingInterface {
    let module: any ThingModule = MusicThing()
    let examples = ["What do I listen to most?", "Make a playlist of my jazz songs"]

    func summary(_ data: ThingData) -> String? {
        let count = data.count(.music)
        return count == 0 ? nil : count == 1 ? "1 item from your library" : "\(count.formatted()) songs and playlists"
    }

    func actions(for items: [Resource], _ data: ThingData) -> [ItemAction] {
        let songs = items.filter { $0.kind == .song }.map(\.reference)
        guard songs.count > 1 else { return [] }
        return [ItemAction(label: "Make a playlist", symbol: "music.note.list", request: ReviewRequest(
            title: "New playlist", detail: "\(songs.count) songs from this answer", draft: .createPlaylist(named: "", songs: songs)))]
    }

    func element(_ context: ElementContext) -> AnyView? {
        switch context.place {
        case .page: Mixes(data: context.data).erased
        case .row: context.offer?.items.first { $0.source == .music }.map { Cover(identifier: $0.identifier, side: 42).erased }
        case .source: context.resources.first.map { SongCard(song: $0).erased }
        case .review: context.draft.map { PlaylistReview(context: context, draft: $0).erased }
        default: nil
        }
    }
}

import AIThingCore
import SwiftUI

@MainActor @Observable
final class PhotosInterface: ThingInterface {
    let module: any ThingModule = PhotosThing()

    /// Newest first in each. Nil until they were sorted once.
    private(set) var screenshots: [ScreenshotCategory: [ResourceReference]]?
    @ObservationIgnored private var sorted: Date?

    func summary(_ data: ThingData) -> String? {
        let count = data.count(.photos)
        guard count > 0 else { return nil }
        return (count == 1 ? "1 photo" : "\(count.formatted()) photos")
            + (data.lastChecked.map { ", checked \($0.formatted(.relative(presentation: .named)))" } ?? "")
    }

    /// Goes through the text of every screenshot, so only when something was read since.
    func sort(_ data: ThingData) async {
        guard screenshots == nil || sorted != data.lastChecked else { return }
        let checked = data.lastChecked
        var found: [ScreenshotCategory: [ResourceReference]] = [:]
        for shot in await data.items(SearchFilter(sources: [.photos], kinds: [.screenshot])) {
            guard !Task.isCancelled else { return }
            let text = await data.text(of: shot.reference, limit: 4_000)
            found[await Task.detached { ScreenshotCategory(text: text) }.value, default: []].append(shot.reference)
        }
        screenshots = found
        sorted = checked
    }

    func accessEnded(_ sources: Set<SourceKind>, account: String) { if sources.contains(.photos) { forget() } }

    func forget() {
        screenshots = nil
        sorted = nil
    }

    let examples = ["Find my latest screenshots", "Show me photos of the sea", "Find photos of food"]

    func actions(for items: [Resource], _ data: ThingData) -> [ItemAction] {
        let photos = items.map(\.reference)
        guard photos.count > 1 else { return [] }
        let detail = "\(photos.count) photos from this answer"
        return [ItemAction(label: "Make an album", symbol: "rectangle.stack.badge.plus", request: ReviewRequest(
            title: "New album", detail: detail, draft: .createAlbum(named: "", photos: photos)))]
            + PhotoSource.albums().map { album in
                let name = album.localizedTitle ?? "Album"
                return ItemAction(label: "Add to \(name)", symbol: "rectangle.stack", request: ReviewRequest(
                    title: "Add to \(name)", detail: detail, draft: .addToAlbum(album.localIdentifier, photos: photos)))
            }
    }

    func element(_ context: ElementContext) -> AnyView? {
        switch context.place {
        case .lead:
            guard let items = context.offer?.items, !items.isEmpty else { return nil }
            return PhotoFan(photos: Array(items.prefix(3))).erased
        case .row:
            guard let offer = context.offer, offer.feature == .albums, let first = offer.items.first else { return nil }
            return PhotoThumbnail(identifier: first.identifier, side: 42).erased
        case .source: return context.resources.first.map { PhotoThumbnail(identifier: $0.reference.identifier, side: 148, fills: true).erased }
        case .result where context.feature?.id == .findPhotos || context.feature?.id == .screenshots:
            return PhotoGrid(photos: context.resources).erased
        case .page: return ScreenshotTypes(photos: self, data: context.data).erased
        case .review:
            guard let draft = context.draft else { return nil }
            return draft.wrappedValue.call.tool == .deletePhotos
                ? DeletionReview(context: context, draft: draft).erased : AlbumReview(context: context, draft: draft).erased
        default: return nil
        }
    }

    func part(_ name: String, _ data: ThingData) -> AnyView? {
        ScreenshotCategory(rawValue: name).map { ScreenshotsPage(category: $0, photos: self, data: data).erased }
    }
}

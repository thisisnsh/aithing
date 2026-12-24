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

    func element(_ context: ElementContext) -> AnyView? {
        switch context.place {
        case .lead:
            guard let items = context.offer?.items, !items.isEmpty else { return nil }
            return PhotoFan(photos: Array(items.prefix(3))).erased
        case .row:
            guard let offer = context.offer, offer.feature == .albums, let first = offer.items.first else { return nil }
            return PhotoThumbnail(identifier: first.identifier, side: 42).erased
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

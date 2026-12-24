import AIThingCore
import SwiftUI

/// How many screenshots there are of each type, on the page of Photos.
struct ScreenshotTypes: View {
    @Environment(Router.self) private var router
    let photos: PhotosInterface
    let data: ThingData

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let sorted = photos.screenshots {
                if !sorted.isEmpty {
                    GroupTitle("Screenshots, sorted")
                    CardGroup {
                        ForEach(ScreenshotCategory.allCases.filter { sorted[$0] != nil }, id: \.self) { category in
                            Button { router.push(.part(.photos, category.rawValue)) } label: {
                                LinkRow(title: category.name, value: sorted[category]?.count.formatted())
                            }
                            .buttonStyle(.row)
                        }
                    }
                    Note("Sorted by the text in them, so some can be in the wrong place.")
                }
            } else { LoadingRow("Sorting screenshots") }
        }
        .task(id: data.lastChecked) { await photos.sort(data) }
    }
}

/// All screenshots of one type.
struct ScreenshotsPage: View {
    @Environment(Router.self) private var router
    @Environment(\.zoom) private var zoom
    @Environment(\.dynamicTypeSize) private var size
    let category: ScreenshotCategory
    let photos: PhotosInterface
    let data: ThingData

    var body: some View {
        let items = photos.screenshots?[category] ?? []
        Page(title: category.name, detail: photos.screenshots == nil ? nil : items.count == 1 ? "1 screenshot" : "\(items.count.formatted()) screenshots") {
            if photos.screenshots == nil { LoadingRow("Sorting screenshots") }
            else if items.isEmpty { EmptyNote(symbol: "camera.viewfinder", title: "None left", detail: "New ones show up here after the next look.") }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: size.isAccessibilitySize ? 2 : 3), spacing: 8) {
                ForEach(items, id: \.self) { item in
                    Button { Task { router.item = await data.resources([item]).first } } label: {
                        PhotoThumbnail(identifier: item.identifier, side: 128, isFlexible: true).clipShape(.rect(cornerRadius: 18, style: .continuous))
                    }
                    .buttonStyle(.row).zoomSource(AnyHashable(item), in: zoom).accessibilityLabel("Screenshot \((items.firstIndex(of: item) ?? 0) + 1)")
                }
            }
        }
        .toolbar {
            if !items.isEmpty {
                Menu("Options", systemImage: "ellipsis") {
                    Button("Make an Album", systemImage: "rectangle.stack.badge.plus") {
                        router.review = ReviewRequest(
                            title: "New album", detail: "Screenshots that look like \(category.name.lowercased())",
                            draft: .createAlbum(named: category.name, photos: items))
                    }
                    Button("Choose Some to Delete", systemImage: "trash") {
                        router.review = ReviewRequest(title: "\(category.name)", detail: "Tap the ones to delete.", draft: .deletePhotos([]), items: items)
                    }
                }
            }
        }
        .task(id: data.lastChecked) { await photos.sort(data) }
    }
}

#Preview("Types") { Page(title: "Photos") { ScreenshotTypes(photos: PhotosInterface(), data: PreviewData.data(.photos)) }.previewed() }
#Preview("One type, dark") {
    NavigationStack { ScreenshotsPage(category: .receipt, photos: PhotosInterface(), data: PreviewData.data(.photos)) }.previewed().preferredColorScheme(.dark)
}

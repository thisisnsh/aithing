import AIThingCore
import SwiftUI

/// Up to three photos side by side, for the first suggestion.
struct PhotoFan: View {
    let photos: [ResourceReference]

    var body: some View {
        HStack(spacing: 6) {
            ForEach(Array(photos.enumerated()), id: \.element) { index, photo in
                PhotoThumbnail(identifier: photo.identifier, side: 160, fills: true).frame(height: 122)
                    .clipShape(UnevenRoundedRectangle(
                        topLeadingRadius: index == 0 ? 22 : 14, bottomLeadingRadius: 14, bottomTrailingRadius: 14,
                        topTrailingRadius: index == photos.count - 1 ? 22 : 14, style: .continuous))
            }
        }
    }
}

/// Photos to look at. The first nine, and the others when asked for.
struct PhotoGrid: View {
    @Environment(Router.self) private var router
    @Environment(\.zoom) private var zoom
    @Environment(\.dynamicTypeSize) private var size
    let photos: [Resource]
    @State private var showsAll = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: size.isAccessibilitySize ? 2 : 3), spacing: 8) {
                ForEach(showsAll ? photos : Array(photos.prefix(9))) { photo in
                    Button { router.item = photo } label: {
                        PhotoThumbnail(identifier: photo.reference.identifier, side: 128, isFlexible: true).clipShape(.rect(cornerRadius: 18, style: .continuous))
                    }
                    .buttonStyle(.row).zoomSource(AnyHashable(photo.reference), in: zoom)
                    .accessibilityLabel(photo.created.map { "\(photo.title), \($0.formatted(date: .long, time: .shortened))" } ?? photo.title)
                }
            }
            if photos.count > 9, !showsAll { Button("Show All \(photos.count)") { withAnimation { showsAll = true } }.buttonStyle(.soft) }
        }
    }
}

/// A photo that can be marked for deletion. A marked one shrinks and darkens.
struct PhotoTile: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let photo: ResourceReference
    let label: String
    let isSelected: Bool
    /// Words in the corner, instead of a check.
    var tag: String?
    var tapped: () -> Void

    var body: some View {
        Button(action: tapped) {
            PhotoThumbnail(identifier: photo.identifier, side: 128, isFlexible: true)
                .overlay { if isSelected { Color.black.opacity(0.42) } }
                .overlay(alignment: tag == nil ? .bottomTrailing : .bottomLeading) {
                    Group {
                        if let tag {
                            Text(tag).font(.footnote.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
                                .foregroundStyle(isSelected ? AnyShapeStyle(.onDelete) : AnyShapeStyle(Color(white: 0.05)))
                                .padding(.horizontal, 9).padding(.vertical, 3)
                                .background(isSelected ? AnyShapeStyle(.delete) : AnyShapeStyle(Color.white.opacity(0.92)), in: .rect(cornerRadius: 11))
                        } else if isSelected {
                            Image(systemName: "checkmark").font(.footnote.weight(.bold)).foregroundStyle(.onDelete)
                                .frame(width: 28, height: 28).background(.delete, in: .circle)
                        }
                    }
                    .padding(8)
                }
                .clipShape(.rect(cornerRadius: 18, style: .continuous))
                .scaleEffect(isSelected ? 0.93 : 1)
                .animation(reduceMotion ? nil : .spring(duration: 0.3, bounce: 0.3), value: isSelected)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button(isSelected ? "Keep" : "Delete", systemImage: isSelected ? "checkmark" : "trash", action: tapped)
        } preview: { LargePhoto(identifier: photo.identifier) }
        .accessibilityLabel(label)
        .accessibilityValue([isSelected ? "Will be deleted" : "Stays", tag.flatMap { ["Keep", "Delete"].contains($0) ? nil : $0 }].compactMap(\.self).joined(separator: ", "))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// What touching and holding a photo shows, to tell look-alikes apart.
private struct LargePhoto: View {
    let identifier: String
    @State private var image: CGImage?

    var body: some View {
        Group {
            if let image { Image(decorative: image, scale: 1).resizable().scaledToFit() } else { Rectangle().fill(.group).frame(width: 320, height: 320) }
        }
        .task {
            guard let asset = PhotoSource.assets([identifier]).first else { return }
            image = await PhotoSource.image(asset, side: 1_400)
        }
    }
}

#Preview("Grid") { PhotoGrid(photos: PreviewData.photos.map { Resource(reference: $0, revision: "", kind: .photo, title: "Photo") }).padding(20).previewed() }
#Preview("Fan") { PhotoFan(photos: Array(PreviewData.photos.prefix(3))).padding(20).themed() }
#Preview("Tiles, dark") {
    HStack {
        PhotoTile(photo: PreviewData.photos[0], label: "Photo", isSelected: false, tag: "Sharpest") {}
        PhotoTile(photo: PreviewData.photos[1], label: "Photo", isSelected: true) {}
        PhotoTile(photo: PreviewData.photos[2], label: "Photo", isSelected: true, tag: "Delete") {}
    }
    .padding(20).themed().preferredColorScheme(.dark)
}

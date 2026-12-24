import AIThingCore
import Photos
import SwiftUI

extension PhotosConnector {
    func picture(of item: ResourceReference, side: CGFloat) -> AnyView? { PhotoThumbnail(identifier: item.identifier, side: side).erased }
    func original(_ item: Resource, close: @escaping () -> Void) -> AnyView? { PhotoOriginal(resource: item).erased }
}

struct PhotoThumbnail: View {
    let identifier: String
    var side: CGFloat = 44
    /// Fills the width it gets, as a square.
    var isFlexible = false
    /// Fills whatever it gets.
    var fills = false
    @Environment(\.displayScale) private var scale
    @State private var image: CGImage?

    var body: some View {
        Rectangle().fill(.group)
            .overlay {
                if let image {
                    Image(decorative: image, scale: scale).resizable().scaledToFill()
                } else {
                    Image(systemName: "photo").foregroundStyle(.secondaryText)
                }
            }
            .modifier(ThumbnailSize(side: side, isFlexible: isFlexible, fills: fills))
            .clipped()
            .task(id: identifier) {
                guard let asset = PhotoSource.assets([identifier]).first else { return }
                image = await PhotoSource.image(asset, side: side * scale)
            }
    }
}

private struct ThumbnailSize: ViewModifier {
    let side: CGFloat
    let isFlexible: Bool
    let fills: Bool

    func body(content: Content) -> some View {
        if fills { content.frame(maxWidth: .infinity, maxHeight: .infinity) }
        else if isFlexible { content.frame(maxWidth: .infinity).aspectRatio(1, contentMode: .fit) }
        else { content.frame(width: side, height: side) }
    }
}

struct PhotoOriginal: View {
    @Environment(Services.self) private var services
    let resource: Resource
    @State private var similar: [Resource] = []
    @State private var image: CGImage?
    @State private var isMissing = false

    var body: some View {
        VStack(alignment: .leading) {
            if let image {
                Image(decorative: image, scale: 1).resizable().scaledToFit()
                    .accessibilityElement()
                    .accessibilityLabel("\(resource.kind.name), \(resource.when)")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if isMissing {
                EmptyNote(symbol: "photo", title: "Not available", detail: "It was deleted or can’t be downloaded.").padding(20).frame(maxHeight: .infinity)
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            Text([resource.when, resource.details["albums"]].compactMap(\.self).joined(separator: ", "))
                .font(.subheadline).foregroundStyle(.secondaryText).padding(.horizontal, 20).padding(.vertical, 12)
            if !similar.isEmpty {
                Text("Similar photos").font(.subheadline.weight(.semibold)).padding(.horizontal, 20)
                ScrollView(.horizontal) {
                    LazyHStack(spacing: 6) {
                        ForEach(similar) { photo in
                            NavigationLink { PhotoOriginal(resource: photo) } label: {
                                PhotoThumbnail(identifier: photo.reference.identifier, side: 84).clipShape(.rect(cornerRadius: 16))
                            }
                            .accessibilityLabel("\(photo.kind.name), \(photo.when)")
                        }
                    }
                    .padding(.horizontal, 20)
                }
                .frame(height: 90)
                .scrollIndicators(.hidden)
            }
        }
        .task { similar = await services.photos(similarTo: resource.reference) }
        .task {
            // The user opened this one, so getting it from iCloud is what they asked for.
            if let asset = PhotoSource.assets([resource.reference.identifier]).first {
                image = await PhotoSource.image(asset, side: 2_048, allowsNetwork: true)
            }
            isMissing = image == nil
        }
    }
}

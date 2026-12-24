import AIThingCore
import SwiftUI

/// Choosing which photos to delete: groups of copies with a tag each, or a grid in which the
/// ones to delete are checked.
struct DeletionReview: View {
    @Environment(\.dynamicTypeSize) private var size
    let context: ElementContext
    @Binding var draft: ActionDraft
    @State private var photos: [ResourceReference: Resource]?
    @State private var review = PhotoReview([], among: [])
    @State private var sharpest: [PhotoReview.Group.ID: ResourceReference] = [:]
    /// Said when a photo can't be selected, because it is the last of its group.
    @State private var hasToStay = false

    init(context: ElementContext, draft: Binding<ActionDraft>) {
        self.context = context
        _draft = draft
    }

    private var isGrouped: Bool { [.duplicatePhotos, .similarPhotos].contains(context.offer?.feature) }
    private var items: [ResourceReference] { context.items.filter { photos?[$0] != nil } }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            if photos == nil {
                LoadingRow("Loading")
            } else if isGrouped ? review.groups.isEmpty : items.isEmpty {
                EmptyNote(symbol: "checkmark", title: "Nothing left to look at", detail: "The others are gone already.")
            } else {
                if let size = OfferContext(items: photos ?? [:]).size(draft.targets) {
                    Text("Frees about \(size).").font(.subheadline).foregroundStyle(.secondaryText).contentTransition(.numericText())
                }
                if isGrouped {
                    ForEach(review.groups) { group in
                        VStack(alignment: .leading, spacing: 8) {
                            if group.isExact || review.groups.count > 1 {
                                Text(title(group)).font(.subheadline.weight(.semibold)).accessibilityAddTraits(.isHeader)
                            }
                            grid(group.photos, group)
                        }
                    }
                    if hasToStay { Text("One of each group stays.").font(.subheadline).foregroundStyle(.secondaryText) }
                } else { grid(items, nil) }
                shortcuts
            }
        }
        .task { await load() }
        .sensoryFeedback(.selection, trigger: draft.targets)
    }

    private func grid(_ photos: [ResourceReference], _ group: PhotoReview.Group?) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: size.isAccessibilitySize ? 2 : 3), spacing: 8) {
            ForEach(photos, id: \.self) { photo in
                let isSelected = draft.targets.contains(photo)
                PhotoTile(
                    photo: photo, label: self.photos?[photo].map { "\($0.kind.name), \($0.when)" } ?? "Photo", isSelected: isSelected,
                    tag: group?.isExact == true ? (isSelected ? "Delete" : "Keep") : group.flatMap { sharpest[$0.id] } == photo && !isSelected ? "Sharpest" : nil
                ) { toggle(photo) }
            }
        }
    }

    @ViewBuilder private var shortcuts: some View {
        if !sharpest.isEmpty {
            Button("Select all but the sharpest") { Usage.tap("all_but_sharpest", on: "photo_review"); select(review.allButSharpest(sharpest, draft.targets)) }.buttonStyle(.soft)
        } else if !isGrouped {
            Button(draft.targets.count == items.count ? "Select none" : "Select all") { select(draft.targets.count == items.count ? [] : items) }.buttonStyle(.soft)
        }
    }

    private func title(_ group: PhotoReview.Group) -> String {
        let period = OfferContext(items: photos ?? [:]).period(Array(group.photos.prefix(1))) ?? "No date"
        return "\(period), \(group.photos.count) \(group.isExact ? "copies" : "photos")"
    }

    private func toggle(_ photo: ResourceReference) {
        guard isGrouped else {
            return select(items.filter { $0 == photo ? !draft.targets.contains($0) : draft.targets.contains($0) })
        }
        let next = review.toggling(photo, in: draft.targets)
        hasToStay = next == nil
        if let next { select(next) }
    }

    private func select(_ photos: [ResourceReference]) { draft = draft.setting(targets: photos, in: "photos") }

    private func load() async {
        let there = await context.data.resources(context.data.existing(context.items))
        review = PhotoReview(context.offer?.suggestions ?? [], among: Set(there.map(\.reference)))
        for group in review.groups where !group.isExact {
            sharpest[group.id] = Sharpness.best(there.filter { group.photos.contains($0.reference) })
        }
        photos = Dictionary(there.map { ($0.reference, $0) }, uniquingKeysWith: { $1 })
        // What was deleted elsewhere since may have been the one to keep.
        let valid = isGrouped ? review.valid(draft.targets) : items.filter(draft.targets.contains)
        if valid != draft.targets { select(valid) }
    }
}

/// The photos of a new album or an addition to one. Tapping one leaves it out.
struct AlbumReview: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var size
    let context: ElementContext
    @Binding var draft: ActionDraft
    @State private var photos: [ResourceReference] = []
    @State private var showsAll = false

    init(context: ElementContext, draft: Binding<ActionDraft>) {
        self.context = context
        _draft = draft
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if draft.call.tool == .createAlbum {
                TextField("Album name", text: Binding(get: { draft.text("name") }, set: { draft = draft.setting("name", to: .string($0)) }))
                    .submitLabel(.done).field()
            }
            Text("\(draft.targets.count) \(draft.targets.count == 1 ? "photo" : "photos"). Tap one to leave it out.")
                .font(.subheadline).foregroundStyle(.secondaryText).contentTransition(.numericText()).padding(.horizontal, 2)
            let hidden = showsAll || photos.count <= 16 ? 0 : photos.count - 15
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: size.isAccessibilitySize ? 3 : 4), spacing: 6) {
                ForEach(photos.dropLast(hidden), id: \.self) { photo in cell(photo) }
                if hidden > 0 {
                    Button { showsAll = true } label: {
                        Text("\(hidden)\nmore").font(.subheadline.weight(.semibold)).multilineTextAlignment(.center).foregroundStyle(.ink)
                            .frame(maxWidth: .infinity, maxHeight: .infinity).aspectRatio(1, contentMode: .fit).background(.group, in: .rect(cornerRadius: 14))
                    }
                    .buttonStyle(.row).accessibilityLabel("Show \(hidden) more")
                }
            }
        }
        .task {
            photos = context.data.existing(context.items)
            let there = Set(photos), left = draft.targets.filter(there.contains)
            if left != draft.targets { draft = draft.setting(targets: left, in: "photos") }
        }
    }

    private func cell(_ photo: ResourceReference) -> some View {
        let isIn = draft.targets.contains(photo)
        return Button {
            draft = draft.setting(targets: photos.filter { $0 == photo ? !isIn : draft.targets.contains($0) }, in: "photos")
        } label: {
            PhotoThumbnail(identifier: photo.identifier, side: 96, isFlexible: true).clipShape(.rect(cornerRadius: 14, style: .continuous))
                .opacity(isIn ? 1 : 0.28).scaleEffect(isIn ? 1 : 0.9)
                .animation(reduceMotion ? nil : .spring(duration: 0.3), value: isIn)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Photo \((photos.firstIndex(of: photo) ?? 0) + 1)").accessibilityValue(isIn ? "In the album" : "Left out")
        .accessibilityAddTraits(isIn ? .isSelected : [])
    }
}

private struct PhotoReviewPreview: View {
    let title: String
    @State var draft: ActionDraft
    var body: some View {
        SheetPage(title: title, detail: "Tap the ones to delete.") {
            let context = ElementContext(place: .review, data: PreviewData.data(.photos), offer: PreviewData.offers[0], items: PreviewData.photos, draft: $draft)
            if draft.call.tool == .deletePhotos { DeletionReview(context: context, draft: $draft) } else { AlbumReview(context: context, draft: $draft) }
        } bottom: { Button("Continue") {}.buttonStyle(.main) }
    }
}

#Preview("Delete") { PhotoReviewPreview(title: "9 look alike", draft: .deletePhotos([])).previewed() }
#Preview("Album") { PhotoReviewPreview(title: "New album", draft: .createAlbum(named: "Dolomites", photos: PreviewData.photos)).previewed() }
#Preview("Album, dark") { PhotoReviewPreview(title: "New album", draft: .createAlbum(named: "Dolomites", photos: PreviewData.photos)).previewed().preferredColorScheme(.dark) }

import AIThingCore
import SwiftUI

extension PhotoReview.Scope {
    var title: String {
        switch self {
        case .recent: "Recent Photos"
        case .duplicates: "All Duplicates"
        case .similar: "All Similar Photos"
        }
    }

    var explanation: String {
        switch self {
        case .recent: "Copies and look-alikes among photos you added since your last review. The first time, that’s the last 30 days."
        case .duplicates: "Identical copies. The oldest of each is kept unless you pick another."
        case .similar: "Taken close together, and they look alike. Nothing is selected in advance."
        }
    }
}

/// Rows on Home that lead into a review, with how much is waiting there.
struct PhotoReviewLinks: View {
    @Environment(Services.self) private var services
    let suggestions: [Suggestion]
    @State private var recent = 0

    var body: some View {
        let groups = suggestions.filter(\.kind.isReviewedInGroups)
        Group {
            if recent > 0 { link(.recent, recent) }
            let copies = groups.count { $0.kind == .duplicatePhotos }, alike = groups.count { $0.kind == .similarPhotos }
            if copies > 0 { link(.duplicates, copies) }
            if alike > 0 { link(.similar, alike) }
        }
        .task(id: groups.map(\.id)) { recent = (try? await services.photoReview(.recent).groups.count) ?? 0 }
    }

    private func link(_ scope: PhotoReview.Scope, _ count: Int) -> some View {
        NavigationLink { PhotoReviewView(scope: scope) } label: {
            Label {
                LabeledContent(scope.title, value: count == 1 ? "1 group" : "\(count) groups")
            } icon: { Image(systemName: scope == .recent ? "clock" : scope == .duplicates ? "photo.on.rectangle.angled" : "photo.stack") }
        }
    }
}

struct PhotoReviewView: View {
    @Environment(Services.self) private var services
    @Environment(\.dismiss) private var dismiss
    let scope: PhotoReview.Scope
    @State private var review: PhotoReview?
    @State private var problem: String?
    @State private var draft: ActionDraft?
    @State private var shown: ResourceReference?
    @State private var opened = Date.now

    var body: some View {
        List {
            Section { Text(scope.explanation).foregroundStyle(.secondary) }
                .listRowBackground(Color.clear)
            ForEach(review?.groups ?? []) { group in
                Section {
                    grid(group)
                    Button("Keep All") { keepAll(group.id) }
                } header: {
                    Text(group.isExact ? "\(group.photos.count) identical copies" : "\(group.photos.count) similar photos")
                } footer: {
                    let count = group.photos.count { review?.selected.contains($0) == true }
                    Text(count == 0 ? "None selected" : "\(count) selected, \(group.photos.count - count) kept")
                }
            }
        }
        .overlay {
            if let problem {
                ContentUnavailableView("Couldn’t Load Photos", systemImage: "exclamationmark.triangle", description: Text(problem))
            } else if review?.groups.isEmpty == true {
                ContentUnavailableView("All Done", systemImage: "checkmark.circle", description: Text("There’s nothing left to review here."))
            } else if review == nil {
                ProgressView()
            }
        }
        .navigationTitle(scope.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if scope == .recent, review != nil {
                Button("Finish") {
                    Task {
                        await services.finishRecentPhotoReview(startedAt: opened)
                        dismiss()
                    }
                }
            }
        }
        .safeAreaBar(edge: .bottom) {
            if let review, !review.deletions.isEmpty {
                Button { draft = .deletePhotos(review.deletions) } label: {
                    Text(review.deletions.count == 1 ? "Review 1 Deletion" : "Review \(review.deletions.count) Deletions").frame(maxWidth: .infinity)
                }
                .buttonStyle(.glassProminent).controlSize(.large).padding()
            }
        }
        .task {
            guard review == nil else { return }
            do { review = try await services.photoReview(scope) } catch { problem = error.localizedDescription }
        }
        .sheet(item: $draft) { draft in
            ApprovalView(title: "Delete Photos", draft: draft, photos: draft.targets) { await removeDeleted(draft.targets) }
        }
        .sheet(item: Binding(get: { shown.map(Shown.init) }, set: { shown = $0?.photo })) { PhotoPreview(photo: $0.photo) }
    }

    private struct Shown: Identifiable {
        let photo: ResourceReference
        var id: ResourceReference { photo }
    }

    private func grid(_ group: PhotoReview.Group) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 8)], spacing: 8) {
            ForEach(Array(group.photos.enumerated()), id: \.element) { index, photo in
                let isSelected = review?.selected.contains(photo) == true
                Button { review?.toggle(photo) } label: {
                    PhotoThumbnail(identifier: photo.identifier, side: 96)
                        .overlay(alignment: .bottomTrailing) {
                            Image(systemName: isSelected ? "trash.circle.fill" : "circle")
                                .font(.title3)
                                .symbolRenderingMode(.palette)
                                .foregroundStyle(.white, isSelected ? AnyShapeStyle(.red) : AnyShapeStyle(.black.opacity(0.35)))
                                .padding(4)
                        }
                        .opacity(isSelected ? 0.6 : 1)
                }
                .buttonStyle(.plain)
                .contextMenu {
                    Button("View", systemImage: "eye") { shown = photo }
                    Button("Keep Only This", systemImage: "checkmark") { review?.keepOnly(photo) }
                }
                .accessibilityLabel("Photo \(index + 1) of \(group.photos.count)")
                .accessibilityValue(isSelected ? "Will be deleted" : "Kept")
                .accessibilityAction(named: "View") { shown = photo }
                .accessibilityAction(named: "Keep Only This") { review?.keepOnly(photo) }
            }
        }
        .padding(.vertical, 4)
    }

    private func keepAll(_ id: PhotoReview.Group.ID) {
        review?.keepAll(id)
        Task { await services.settle([id], as: .kept) }
    }

    /// Goes by what is really gone, because iOS can delete only some of them.
    private func removeDeleted(_ photos: [ResourceReference]) async {
        let left = Set(PhotoSource.assets(photos.map(\.identifier)).map(\.localIdentifier))
        let settled = review?.remove(Set(photos.filter { !left.contains($0.identifier) })) ?? []
        await services.settle(settled, as: .accepted)
    }
}

/// One photo, large enough to tell it from its look-alikes.
private struct PhotoPreview: View {
    @Environment(\.dismiss) private var dismiss
    let photo: ResourceReference
    @State private var image: CGImage?

    var body: some View {
        NavigationStack {
            Group {
                if let image { Image(decorative: image, scale: 1).resizable().scaledToFit() } else { ProgressView() }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .task {
            if let asset = PhotoSource.assets([photo.identifier]).first {
                image = await PhotoSource.image(asset, side: 2_048, allowsNetwork: true)
            }
        }
    }
}

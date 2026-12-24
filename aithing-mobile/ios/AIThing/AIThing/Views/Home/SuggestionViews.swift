import AIThingCore
import SwiftUI

/// Suggestions listed under the Thing they come from: the best few, and the rest a tap away.
struct SuggestionSections: View {
    @Environment(AppModel.self) private var model
    @Environment(Services.self) private var services
    @Binding var opened: Suggestion?

    var body: some View {
        ForEach(ThingContract.builtIn.filter { model.isEnabled($0) }) { thing in
            let all = services.suggestions.filter { $0.kind.thing == thing.id }
            let single = all.filter { !$0.kind.isReviewedInGroups }
            let hasMail = thing.id == .mail && model.scope.readableSources.contains(.gmail)
            let hasPhotos = thing.id == .photos && services.recentPhotoGroups > 0
            if !all.isEmpty || hasMail || hasPhotos {
                Section(thing.name) {
                    if thing.id == .photos { PhotoReviewLinks(suggestions: all) }
                    if hasMail { MailCheckLink() }
                    ForEach(single.prefix(3)) { SuggestionButton(suggestion: $0, opened: $opened) }
                    if single.count > 3 {
                        NavigationLink("See All \(single.count)") { SuggestionList(title: thing.name, thing: thing.id) }
                    }
                }
            }
        }
        let own = services.suggestions.filter { $0.kind.thing == nil }
        if !own.isEmpty {
            Section("Suggestions") { ForEach(own) { SuggestionButton(suggestion: $0, opened: $opened) } }
        }
    }
}

private struct SuggestionButton: View {
    @Environment(Services.self) private var services
    let suggestion: Suggestion
    @Binding var opened: Suggestion?

    var body: some View {
        Button { opened = suggestion } label: { SuggestionRow(suggestion: suggestion) }
            .tint(.primary)
            .tipSpot(.homeSuggestion)
            .swipeActions { Button("Dismiss") { Task { await services.dismiss(suggestion) } } }
    }
}

private struct SuggestionList: View {
    @Environment(Services.self) private var services
    let title: String
    let thing: ThingID
    @State private var opened: Suggestion?

    var body: some View {
        ThemedList {
            ForEach(services.suggestions.filter { $0.kind.thing == thing && !$0.kind.isReviewedInGroups }) {
                SuggestionButton(suggestion: $0, opened: $opened)
            }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $opened) { SuggestionView(suggestion: $0) }
        .safeAreaBar(edge: .bottom) { UndoBar() }
    }
}

/// Right after a dismissal.
struct UndoBar: View {
    @Environment(Services.self) private var services

    var body: some View {
        if let suggestion = services.lastDismissed {
            HStack {
                Text("Suggestion dismissed")
                Spacer()
                Button("Undo") { Task { await services.restore(suggestion) } }.fontWeight(.semibold)
            }
            .padding(.horizontal, 20).padding(.vertical, 14)
            .glassEffect()
            .padding(.horizontal).padding(.bottom, 8)
            .accessibilityElement(children: .contain)
        }
    }
}

/// Everything the user turned down, for a change of mind later.
struct DismissedSuggestionsView: View {
    @Environment(Services.self) private var services
    @State private var suggestions: [Suggestion]?

    var body: some View {
        ThemedList {
            ForEach(suggestions ?? []) { suggestion in
                VStack(alignment: .leading, spacing: 8) {
                    SuggestionRow(suggestion: suggestion)
                    Button("Bring Back") {
                        Task {
                            await services.restore(suggestion)
                            suggestions = await services.dismissedSuggestions()
                        }
                    }
                    .buttonStyle(.bordered).controlSize(.small)
                }
            }
        }
        .overlay {
            if suggestions?.isEmpty == true {
                ContentUnavailableView("Nothing Dismissed", systemImage: "tray", description: Text("Suggestions you dismiss are listed here."))
            }
        }
        .navigationTitle("Dismissed Suggestions")
        .navigationBarTitleDisplayMode(.inline)
        .task { suggestions = await services.dismissedSuggestions() }
    }
}

extension SuggestionKind {
    /// Gone through together in a photo review, not one by one.
    var isReviewedInGroups: Bool { self == .duplicatePhotos || self == .similarPhotos }
}

struct SuggestionRow: View {
    let suggestion: Suggestion

    var body: some View {
        Label {
            VStack(alignment: .leading, spacing: 2) {
                Text(suggestion.title)
                Text(suggestion.reason).font(.subheadline).foregroundStyle(.secondaryText).lineLimit(3)
            }
        } icon: { Image(systemName: suggestion.kind.symbol) }
            .accessibilityElement(children: .combine)
    }
}

extension SuggestionKind {
    var symbol: String {
        switch self {
        case .duplicatePhotos, .similarPhotos: "photo.stack"
        case .blurryPhotos: "camera.metering.unknown"
        case .album: "rectangle.stack.badge.plus"
        case .screenshots: "camera.viewfinder"
        case .duplicateFiles: "doc.on.doc"
        case .fileName: "pencil"
        case .fileGroup: "folder.badge.plus"
        case .conflict: "calendar.badge.exclamationmark"
        case .newEvent: "calendar.badge.plus"
        case .preparation: "checklist"
        case .custom: "sparkle.magnifyingglass"
        }
    }
}

struct SuggestionView: View {
    @Environment(Services.self) private var services
    @Environment(\.dismiss) private var dismiss
    let suggestion: Suggestion
    @State private var draft: ActionDraft?
    @State private var isDone = false

    var body: some View {
        NavigationStack {
            ThemedList {
                Section {
                    Text(suggestion.reason)
                    LabeledContent("Confidence", value: suggestion.confidence.label)
                }
                if isAboutPhotos {
                    Section {
                        PhotoStrip(photos: suggestion.evidence.filter { $0.source == .photos })
                    }
                }
                Section(isAboutPhotos ? "Photos" : "Based on") {
                    EvidenceList(references: Array(suggestion.evidence.prefix(isAboutPhotos ? 8 : 20)))
                }
                Section {
                    if let action = proposedAction {
                        Button("Review Change") { draft = action }
                    }
                    Button("Not Interested") {
                        Task {
                            await services.dismiss(suggestion)
                            dismiss()
                        }
                    }
                }
            }
            .navigationTitle(suggestion.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
            .sheet(item: $draft, onDismiss: { if isDone { dismiss() } }) { draft in
                ApprovalView(
                    title: suggestion.title, reason: suggestion.reason, draft: draft,
                    photos: draft.call.tool.isAboutPhotos
                        ? suggestion.evidence.filter { $0.source == .photos } : []
                ) {
                    isDone = true
                    await services.accept(suggestion)
                }
            }
        }
    }

    private var isAboutPhotos: Bool {
        suggestion.kind.thing == .photos
    }

    /// Similar, blurry and old photos have no preselected change: nothing is chosen for
    /// deletion unless the user picks it.
    private var proposedAction: ActionDraft? {
        if let action = suggestion.action { return action }
        return [.similarPhotos, .blurryPhotos, .screenshots].contains(suggestion.kind) ? .deletePhotos([]) : nil
    }
}

extension ActionDraft: @retroactive Identifiable {
    public var id: Self { self }
}

private struct PhotoStrip: View {
    let photos: [ResourceReference]

    var body: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 6) {
                ForEach(photos, id: \.self) { PhotoThumbnail(identifier: $0.identifier, side: 120) }
            }
        }
        .scrollIndicators(.hidden)
        .accessibilityHidden(true)
    }
}

extension Confidence {
    var label: String {
        switch self {
        case .possible: "Possible"
        case .likely: "Likely"
        case .certain: "Certain"
        }
    }
}

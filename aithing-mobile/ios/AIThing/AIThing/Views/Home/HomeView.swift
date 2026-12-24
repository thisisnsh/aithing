import AIThingCore
import SwiftUI

struct HomeView: View {
    @Environment(AppModel.self) private var model
    @Environment(Services.self) private var services
    let openAsk: () -> Void
    let openIntelligence: () -> Void
    @State private var opened: Suggestion?

    private var enabled: [ThingContract] {
        ThingContract.builtIn.filter { $0.isAvailable && model.isEnabled($0) }
    }

    var body: some View {
        NavigationStack {
            Group {
                if enabled.isEmpty {
                    ContentUnavailableView {
                        Label("Nothing Turned On", systemImage: "square.stack.3d.up")
                    } description: {
                        Text("Turn on Photos, Files or Calendar to get started.")
                    } actions: {
                        Button("Choose Things", action: openIntelligence).buttonStyle(.borderedProminent)
                    }
                } else {
                    feed
                }
            }
            .navigationTitle("Home")
            .thingDestinations()
            .toolbar { Button("Ask", systemImage: "text.bubble", action: openAsk) }
            .sheet(item: $opened) { SuggestionView(suggestion: $0) }
        }
    }

    private var feed: some View {
        List {
            NeedsAccessSection()
            if let briefing = services.briefing {
                if model.scope.readableSources.contains(.nativeCalendar) {
                    Section("Today") {
                        if briefing.today.isEmpty {
                            Text("Nothing else on your calendar today.").foregroundStyle(.secondary)
                        }
                        EvidenceList(references: briefing.today.map(\.reference))
                    }
                }
                ForEach(briefing.preparations) { item in
                    Section {
                        EvidenceList(references: item.related.map(\.id))
                    } header: {
                        Text("For \(item.event.title)")
                    } footer: {
                        Text("\(item.event.when). These items may be related.")
                    }
                }
            }
            if !services.suggestions.isEmpty {
                Section("Suggestions") {
                    ForEach(services.suggestions) { suggestion in
                        Button { opened = suggestion } label: { SuggestionRow(suggestion: suggestion) }
                            .tint(.primary)
                            .swipeActions {
                                Button("Dismiss") { Task { await services.dismiss(suggestion) } }
                            }
                    }
                }
            }
            let ran = services.customThings.filter { $0.isEnabled && $0.lastRun != nil }
            if !ran.isEmpty {
                Section("Your Things") {
                    ForEach(ran) { thing in
                        NavigationLink {
                            CustomThingView(id: thing.id)
                        } label: {
                            Label {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(thing.name)
                                    Text(thing.lastRun?.failure ?? thing.lastRun?.text ?? "")
                                        .font(.subheadline).foregroundStyle(.secondary).lineLimit(3)
                                }
                            } icon: { Image(systemName: thing.symbol) }
                        }
                    }
                }
            }
            AnalysisSection()
            Section("Sources") {
                ForEach(enabled) { thing in
                    NavigationLink(value: thing.id) { ThingRow(thing: thing, status: model.status(of: thing)) }
                }
            }
        }
        .refreshable { services.analyze(.requested) }
    }
}

private struct NeedsAccessSection: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let waiting = ThingContract.builtIn.filter {
            model.isEnabled($0) && [.needsAccess, .blocked].contains(model.status(of: $0))
        }
        if !waiting.isEmpty {
            Section {
                ForEach(waiting) { thing in
                    NavigationLink(value: thing.id) {
                        Label("\(thing.name) needs access", systemImage: "exclamationmark.circle")
                            .foregroundStyle(.orange)
                    }
                }
            }
        }
    }
}

/// What has been read so far, so partial results are never mistaken for all of them.
struct AnalysisSection: View {
    @Environment(AppModel.self) private var model
    @Environment(Services.self) private var services

    var body: some View {
        let indexer = services.indexer
        Section {
            if let progress = indexer.progress {
                VStack(alignment: .leading, spacing: 6) {
                    Text(progress.isEmbedding ? "Learning what’s in \(progress.source.name)" : "Reading \(progress.source.name)")
                    if progress.total > 0 {
                        ProgressView(value: Double(min(progress.done, progress.total)), total: Double(progress.total))
                        Text("\(progress.done) of \(progress.total)")
                            .font(.subheadline).foregroundStyle(.secondary).monospacedDigit()
                    } else {
                        ProgressView()
                    }
                }
                Button("Stop") { indexer.stop() }
            } else {
                Button("Analyze Now") { services.analyze(.requested) }
                    .disabled(model.scope.readableSources.isEmpty)
            }
            ForEach(indexer.failures, id: \.self) { failure in
                Label(failure.message, systemImage: "exclamationmark.triangle")
                    .font(.subheadline).foregroundStyle(.orange)
            }
        } header: {
            Text("Analysis")
        } footer: {
            VStack(alignment: .leading, spacing: 4) {
                if let reason = indexer.pauseReason { Text(reason) }
                Text(coverage)
                if services.models.embedding == nil {
                    Text("Search uses words only until you install the search model in Intelligence.")
                }
            }
        }
    }

    private var coverage: String {
        let indexer = services.indexer
        let items = indexer.counts.values.reduce(0) { $0 + $1.items }
        guard items > 0 else { return "Nothing has been read yet." }
        var text = "\(items.formatted()) items read."
        if indexer.awaitingEmbedding > 0 { text += " \(indexer.awaitingEmbedding.formatted()) can only be found by their words so far." }
        if indexer.unreadable > 0 { text += " \(indexer.unreadable.formatted()) files couldn’t be opened and are listed by name." }
        if let finished = indexer.lastFinished {
            text += " Last finished \(finished.formatted(.relative(presentation: .named)))."
        }
        return text
    }
}

private struct SuggestionRow: View {
    let suggestion: Suggestion

    var body: some View {
        Label {
            VStack(alignment: .leading, spacing: 2) {
                Text(suggestion.title)
                Text(suggestion.reason).font(.subheadline).foregroundStyle(.secondary).lineLimit(3)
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
            List {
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
                    photos: [.deletePhotos, .createAlbum, .addToAlbum].contains(draft.call.tool)
                        ? suggestion.evidence.filter { $0.source == .photos } : []
                ) {
                    isDone = true
                    await services.accept(suggestion)
                }
            }
        }
    }

    private var isAboutPhotos: Bool {
        [.duplicatePhotos, .similarPhotos, .blurryPhotos, .album].contains(suggestion.kind)
    }

    /// Similar and blurry photos have no preselected change: nothing is chosen for
    /// deletion unless the user picks it.
    private var proposedAction: ActionDraft? {
        if let action = suggestion.action { return action }
        return [.similarPhotos, .blurryPhotos].contains(suggestion.kind) ? .deletePhotos([]) : nil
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

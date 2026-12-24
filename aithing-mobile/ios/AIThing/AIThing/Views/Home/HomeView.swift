import AIThingCore
import SwiftUI

struct HomeView: View {
    @Environment(AppModel.self) private var model
    @Environment(Services.self) private var services
    @Environment(Router.self) private var router
    @State private var opened: Suggestion?

    private var enabled: [ThingContract] {
        Things.registry.contracts.filter(model.isEnabled)
    }

    var body: some View {
        Group {
            Group {
                if enabled.isEmpty {
                    ContentUnavailableView {
                        Label("Nothing Turned On", systemImage: "square.stack.3d.up")
                    } description: {
                        Text("Turn on Photos, Files, Calendar or Mail to get started.")
                    } actions: {
                        Button("Choose Things", action: { router.isMenuOpen = true }).prominentButton()
                    }
                } else {
                    feed
                }
            }
            .themed()
            .navigationTitle("Home")
            
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Menu", systemImage: "line.3.horizontal") { router.isMenuOpen = true } }
                ToolbarItem(placement: .topBarTrailing) { Button("New Chat", systemImage: "square.and.pencil") { router.showNewChat() }.tipSpot(.homeAsk) }
            }
            .sheet(item: $opened) { SuggestionView(suggestion: $0) }
            .safeAreaBar(edge: .bottom) { UndoBar() }
        }
        .tips(.home, isAvailable: opened == nil)
        .task(id: model.destination) {
            guard let destination = model.destination else { return }
            if case .suggestion(let id) = destination {
                if !services.suggestions.contains(where: { $0.id == id }) { await services.refreshHome() }
                opened = services.suggestions.first { $0.id == id }
            }
            model.destination = nil
        }
    }

    private var feed: some View {
        ThemedList {
            NeedsAccessSection()
            if let briefing = services.briefing {
                if model.scope.readableSources.contains(where: \.isCalendar) {
                    Section("Today") {
                        if briefing.today.isEmpty {
                            Text("Nothing else on your calendar today.").foregroundStyle(.secondaryText)
                        }
                        EvidenceList(references: briefing.today.map(\.reference))
                    }
                }
                if !briefing.preparations.isEmpty {
                    Section("Get Ready") {
                        ForEach(briefing.preparations) { item in
                            NavigationLink { PreparationView(preparation: item) } label: {
                                Label {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(item.event.title)
                                        Text("\(item.event.when) · \(item.related.count) related")
                                            .font(.subheadline).foregroundStyle(.secondaryText)
                                    }
                                } icon: { Image(systemName: SuggestionKind.preparation.symbol) }
                            }
                        }
                    }
                }
            }
            SuggestionSections(opened: $opened)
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
                                        .font(.subheadline).foregroundStyle(.secondaryText).lineLimit(3)
                                }
                            } icon: { Image(systemName: thing.symbol) }
                        }
                    }
                }
            }
            AnalysisSection()
            Section("Sources") {
                ForEach(enabled) { thing in
                    NavigationLink(value: Route.thing(thing.id)) { ThingRow(thing: thing, status: model.status(of: thing)) }
                }
            }
            Section { NavigationLink("Dismissed Suggestions") { DismissedSuggestionsView() } }
        }
        .refreshable { services.analyze(.requested) }
    }
}

private struct NeedsAccessSection: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let waiting = Things.registry.contracts.filter {
            model.isEnabled($0) && [.needsAccess, .blocked].contains(model.status(of: $0))
        }
        if !waiting.isEmpty {
            Section {
                ForEach(waiting) { thing in
                    NavigationLink(value: Route.thing(thing.id)) {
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
                    Text(progress.title)
                    if progress.total > 0 {
                        ProgressView(value: Double(min(progress.done, progress.total)), total: Double(progress.total))
                        Text("\(progress.done) of \(progress.total)")
                            .font(.subheadline).foregroundStyle(.secondaryText).monospacedDigit()
                    } else {
                        ProgressView()
                    }
                }
                Button("Stop") { indexer.stop() }
            } else {
                Button("Analyze Now") { services.analyze(.requested) }
                    .tipSpot(.homeAnalyze)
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
                if let progress = indexer.progress, progress.total >= ContinuedWork.worthwhile {
                    Text(ContinuedWork.canUseGPU
                        ? "You can leave the app. iOS shows how it’s going."
                        : "The first time takes a while. Keep AI Thing open, best while charging. If you leave, reading goes on for as long as iOS allows, and the rest continues when you’re back.")
                }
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

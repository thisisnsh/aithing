import AIThingCore
import SwiftUI

extension CustomThing.Problem {
    @MainActor var message: String {
        func name(_ id: FeatureID) -> String { Things.registry.feature(id)?.feature.name ?? "a feature" }
        return switch self {
        case .missingName: "Give it a name."
        case .missingInstructions: "Say what you want to know."
        case .noFeatures: "Add at least one feature."
        case .tooManyFeatures: "Use up to six features."
        case .unsupportedVersion: "This was made with a newer version of AI Thing."
        case .needsWords(let feature):
            Things.registry.feature(feature)?.feature.settings.contains(.words(isOptional: true)) == true ? "Choose a period or type some words for “\(name(feature))”." : "Say what “\(name(feature))” should look for."
        case .needsSource(let feature): "Choose where “\(name(feature))” looks."
        case .needsManualRun(let source): "\(source.name) can only be read when you run a Thing yourself."
        case .neverLeaves(let source): "\(source.name) content never leaves this iPhone. Remove that feature, or use a model on this iPhone."
        case .needsPerson: "A model that isn’t on this iPhone needs your review each time, so this only runs by hand."
        case .needsFeature(let change, let source):
            "To suggest “\(Things.registry.change(change)?.name ?? "this")”, add a feature that looks in \(source.name)."
        }
    }
}

/// Puts together one of the user's own Things. Describing it fills in the rest, and every part
/// can be set by hand.
struct ThingEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(Services.self) private var services
    @Environment(Router.self) private var router
    @Environment(\.dismiss) private var dismiss
    @State private var thing: CustomThing
    @State private var saved: CustomThing
    @State private var problem: String?
    @State private var isDrafting = false
    @State private var isPicking = false
    @State private var isChoosingSymbol = false
    @State private var isLeaving = false
    @State private var isDeleting = false

    init(thing: CustomThing) {
        _thing = State(initialValue: thing)
        _saved = State(initialValue: thing)
    }

    private var isNew: Bool { !services.customThings.contains { $0.id == thing.id } }
    private var remote: Services.RemoteChoice? { thing.model.flatMap(services.remote) }
    private var sources: Set<SourceKind> { thing.sources(in: Things.registry) }
    private var liveSource: SourceKind? { SourceKind.allCases.first { sources.contains($0) && $0.isLive } }

    var body: some View {
        Page(title: isNew ? "New Thing" : thing.name.isEmpty ? "Edit" : thing.name) {
            describe
            nameAndSymbol.padding(.top, 20)
            features
            GroupTitle("What it writes")
            TextField("Instructions", text: $thing.instructions, prompt: Text("List what I spent, by shop").foregroundStyle(.secondaryText), axis: .vertical)
                .lineLimit(2...8).padding(.horizontal, 18).padding(.vertical, 14).background(.group, in: .rect(cornerRadius: 24))
                .tipSpot(.thingInstructions)
            changes
            answeredBy
            runs
            if !isNew { Button("Delete This Thing") { isDeleting = true }.buttonStyle(.softDelete).padding(.top, 28) }
        } bottom: {
            if let problem { Problem(problem).frame(maxWidth: .infinity, alignment: .leading) }
        }
        .toolbar {
            if thing != saved {
                ToolbarItem(placement: .topBarLeading) { Button("Back", systemImage: "chevron.left") { isLeaving = true } }
            }
            ToolbarItem(placement: .confirmationAction) { Button("Save", action: save).disabled(isDrafting) }
        }
        // Going back would throw the changes away without a word.
        .navigationBarBackButtonHidden(thing != saved)
        .confirmationDialog("Leave without saving?", isPresented: $isLeaving, titleVisibility: .visible) {
            Button("Discard Changes", role: .destructive) { Usage.tap("discard", on: "own_thing_editor"); dismiss() }
        }
        .confirmationDialog("Delete “\(saved.name)”?", isPresented: $isDeleting, titleVisibility: .visible) {
            Button("Delete", role: .destructive, action: delete)
        } message: { Text("Its last result goes too. Your own items stay as they are.") }
        .sheet(isPresented: $isPicking) { FeaturePicker(add: add) }
        .onChange(of: thing) {
            problem = nil
            settle()
        }
        .tips(.thing, isAvailable: router.isClear && !isDrafting && !isPicking)
    }

    // MARK: Describing it

    private var describe: some View {
        VStack(alignment: .leading, spacing: 0) {
            TextField(
                "Description", text: $thing.purpose, prompt: Text("Find receipts in my photos and files, and tell me what I spent.").foregroundStyle(.secondaryText), axis: .vertical)
                .font(.title3).lineLimit(3...8)
                .padding(18).background(.group, in: .rect(cornerRadius: 24))
                .tipSpot(.thingDescribe)
            if services.localModel(.chat) == nil {
                Note("With a language model on this iPhone, a description fills in the rest. Without one, choose the parts below.")
            } else if !thing.purpose.allSatisfy(\.isWhitespace), thing.purpose != saved.purpose || isNew {
                if isDrafting { LoadingRow("Filling in the rest").padding(.top, 8) }
                else { Button("Fill In the Rest", action: draft).buttonStyle(.soft).padding(.top, 12) }
            }
        }
    }

    private func draft() {
        Usage.tap("fill_in", on: "own_thing_editor")
        isDrafting = true
        problem = nil
        Task {
            defer { isDrafting = false }
            do {
                guard let draft = try await services.draftThing(from: thing.purpose) else {
                    problem = "That didn’t work out. Try other words, or choose the parts below."
                    return
                }
                // Keeps its identity and what the draft doesn't cover.
                thing.name = draft.name
                thing.symbol = draft.symbol
                thing.instructions = draft.instructions
                thing.features = draft.features
                thing.proposals = draft.proposals
                thing.trigger = remote == nil ? draft.trigger : .manual
            } catch { problem = error.localizedDescription }
        }
    }

    private var nameAndSymbol: some View {
        CardGroup {
            HStack(spacing: 13) {
                Button { withAnimation { isChoosingSymbol.toggle() } } label: { IconTile(symbol: thing.symbol) }
                    .buttonStyle(.row).frame(minWidth: 44, minHeight: 44).accessibilityLabel("Change the icon")
                TextField("Name", text: $thing.name, prompt: Text("Name").foregroundStyle(.secondaryText)).font(.body.weight(.semibold))
            }
            .frame(minHeight: 66)
            if isChoosingSymbol {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 44), spacing: 6)], spacing: 6) {
                    ForEach(Engine.thingSymbols, id: \.self) { symbol in
                        let isChosen = thing.symbol == symbol
                        Button { thing.symbol = symbol } label: {
                            Image(systemName: symbol).font(.title3).foregroundStyle(isChosen ? .onTint : .ink)
                                .frame(width: 44, height: 44).background(isChosen ? .themeTint : .screen, in: .circle)
                        }
                        .buttonStyle(.row).accessibilityLabel(symbol.replacingOccurrences(of: ".", with: " ")).accessibilityAddTraits(isChosen ? .isSelected : [])
                    }
                }
                .padding(.vertical, 12)
            }
        }
    }

    // MARK: Features

    @ViewBuilder private var features: some View {
        GroupTitle("Features")
        ForEach($thing.features) { $picked in
            let index = thing.features.firstIndex { $0.id == picked.id } ?? 0
            FeatureCard(picked: $picked, isFirst: index == 0, isLast: index == thing.features.count - 1) { move(picked, by: $0) } remove: {
                withAnimation { thing.features.removeAll { $0.id == picked.id } }
            }
            .padding(.bottom, 22)
        }
        if thing.features.count < CustomThing.mostFeatures {
            Button { isPicking = true } label: { Label("Add a Feature", systemImage: "plus") }.buttonStyle(.soft).tipSpot(.thingSearches)
        } else { Text("Six is the most.").font(.footnote).foregroundStyle(.secondaryText) }
    }

    private func move(_ picked: CustomThing.Feature, by step: Int) {
        guard let index = thing.features.firstIndex(where: { $0.id == picked.id }), thing.features.indices.contains(index + step) else { return }
        withAnimation { thing.features.swapAt(index, index + step) }
    }

    private func add(_ feature: ThingFeature) {
        Usage.tap("add_feature", on: "own_thing_editor")
        // Google needs a run by hand, so it's a choice and not where a feature starts.
        let readable = feature.sources.intersection(model.scope.readableSources), local = feature.sources.filter { !$0.isLive }
        let start = readable.filter { !$0.isLive }.isEmpty ? (readable.isEmpty ? (local.isEmpty ? feature.sources : local) : readable) : readable.filter { !$0.isLive }
        let isAhead = start.contains(where: \.isCalendar) && feature.settings.contains(.period)
        withAnimation { thing.features.append(.init(feature.id, days: isAhead ? 7 : nil, sources: feature.sources.count > 1 ? start : nil)) }
        settle()
    }

    /// A schedule isn't possible with everything.
    private func settle() {
        if remote != nil || liveSource != nil { thing.trigger = .manual }
    }

    // MARK: The rest

    @ViewBuilder private var changes: some View {
        let possible = thing.possibleChanges(in: Things.registry)
        if !possible.isEmpty {
            GroupTitle("Can suggest")
            CardGroup {
                ForEach(possible) { change in
                    SwitchRow(title: change.name, isOn: Binding(
                        get: { thing.proposals.contains(change.id) },
                        set: { if $0 { thing.proposals.insert(change.id) } else { thing.proposals.remove(change.id) } }))
                }
            }
            Note("You approve each change first. A model on this iPhone works them out, and none of them deletes anything.")
        }
    }

    @ViewBuilder private var answeredBy: some View {
        GroupTitle("Answered by")
        CardGroup {
            let automatic = services.localModel(.workflow)?.descriptor.name
            choice(nil, "On this iPhone", automatic.map { "\($0). Works offline." } ?? "Needs a language model to write something.", "iphone")
            if services.models.languages.count > 1 { ForEach(services.models.languages) { choice($0.id, $0.name, "On this iPhone.", "iphone") } }
            ForEach(model.settings.providers.filter(\.isEnabled)) { provider in
                ForEach(provider.models) { remote in
                    choice(
                        provider.modelID(remote), provider.models.count == 1 ? provider.name : remote.name,
                        provider.environment == .cloud ? "You approve each message." : "Your server. You approve each message.", provider.environment.symbol)
                }
            }
            if let picked = thing.model, remote == nil, !services.models.languages.contains(where: { $0.id == picked }) {
                choice(picked, "Not available", "The model this Thing used is gone.", "questionmark")
            }
            if remote?.model.capabilities.contains(.webSearch) == true {
                SwitchRow(title: "Search the web", detail: "\(remote?.provider.name ?? "It") may look things up.", isOn: $thing.usesWebSearch)
            }
        }
        if remote != nil, let private_ = SourceKind.allCases.first(where: { sources.contains($0) && !$0.isSearchableForOthers }) {
            Problem(CustomThing.Problem.neverLeaves(private_).message).padding(.top, 12)
        }
    }

    private func choice(_ id: ModelID?, _ title: String, _ detail: String, _ symbol: String) -> some View {
        Button { choose(id) } label: {
            ItemRow(title: title, detail: detail, leading: RowSymbol(symbol)) { ChoiceMark(isOn: thing.model == id) }
        }
        .buttonStyle(.row).accessibilityAddTraits(thing.model == id ? .isSelected : [])
    }

    private func choose(_ id: ModelID?) {
        thing.model = id
        let choice = id.flatMap(services.remote)
        thing.environment = choice?.provider.environment ?? .onDevice
        if choice?.model.capabilities.contains(.webSearch) != true { thing.usesWebSearch = false }
        if choice != nil { thing.notifies = false }
        settle()
    }

    @ViewBuilder private var runs: some View {
        GroupTitle("Runs")
        let isManual = remote != nil || liveSource != nil
        Segments(label: "Runs", selection: $thing.trigger, choices: [
            .init(value: .manual, name: "By hand"), .init(value: .sourceChange, name: "On change", isEnabled: !isManual), .init(value: .daily, name: "Daily", isEnabled: !isManual),
        ])
        .tipSpot(.thingRun)
        if remote != nil { Note("You check what is sent before every run, so it only runs by hand.") }
        else if let liveSource { Note("\(liveSource.name) is only read when you ask, so it only runs by hand.") }
        else if thing.trigger != .manual { Note("iOS decides when apps may work, so times aren’t exact. Written answers are made while the app is open.") }
        if remote == nil {
            CardGroup { SwitchRow(title: "Notifications", detail: "When it finds something new", isOn: $thing.notifies) }.padding(.top, 20)
        }
    }

    // MARK: Saving

    private func save() {
        var thing = thing
        // A description says enough on its own.
        if thing.instructions.allSatisfy(\.isWhitespace) { thing.instructions = thing.purpose }
        let possible = Set(thing.possibleChanges(in: Things.registry).map(\.id))
        thing.proposals = thing.proposals.filter { possible.contains($0) || Things.registry.change($0) == nil }
        if liveSource != nil || thing.environment != .onDevice { thing.trigger = .manual }
        do { try thing.validate(things: Things.registry) } catch {
            problem = error.message
            return
        }
        // It may have run while it was edited.
        thing.lastRun = services.customThings.first { $0.id == thing.id }?.lastRun
        let next = thing, wasNew = isNew
        Task {
            do {
                if next.notifies, !model.settings.notifies { await model.setNotifications(true) }
                try await services.save(next)
                if wasNew { router.path = Array(router.path.dropLast()) + [.ownThing(next.id)] } else { dismiss() }
            } catch { problem = error.localizedDescription }
        }
    }

    private func delete() {
        Task {
            do { try await services.delete(saved) } catch { return model.fail(error) }
            router.path.removeAll { if case .editor(let thing) = $0 { thing.id == saved.id } else { $0 == .ownThing(saved.id) } }
        }
    }
}

#Preview("Editor") { NavigationStack { ThingEditor(thing: PreviewData.receipts) }.previewed() }
#Preview("New Thing, dark") { NavigationStack { ThingEditor(thing: CustomThing()) }.previewed().preferredColorScheme(.dark) }

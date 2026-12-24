import AIThingCore
import SwiftUI

extension CustomThing.Trigger {
    var label: String {
        switch self {
        case .manual: "When I run it"
        case .sourceChange: "After my items change"
        case .daily: "About once a day"
        }
    }
}

extension CustomThing.Problem {
    var message: String {
        switch self {
        case .missingName: "Give it a name."
        case .missingInstructions: "Say what you want to know."
        case .noSteps: "Add at least one search."
        case .tooManySteps: "Use up to six searches."
        case .unsupportedVersion: "This was made with a newer version of AI Thing."
        case .emptyQuery(let source): "Say what to look for in \(source.name)."
        case .needsManualRun(let source): "\(source.name) can only be read when you run a Thing yourself. Set Run to “When I run it”."
        case .neverLeaves(let source): "\(source.name) content never leaves this iPhone. Remove that search, or use a model on this iPhone."
        case .needsPerson: "A model that isn’t on this iPhone needs your review each time. Set Run to “When I run it”."
        case .needsSearch(let proposal, let source): "To suggest “\(proposal.label)”, add a search of \(source.name)."
        }
    }
}

extension CustomThing.Proposal {
    var label: String {
        switch self {
        case .newAlbum: "New album"
        case .addToAlbum: "Add to an album"
        case .renameFile: "Rename a file"
        case .moveFile: "Move files to a folder"
        case .addEvent: "Add an event"
        }
    }
}

struct CustomThingView: View {
    @Environment(AppModel.self) private var model
    @Environment(Services.self) private var services
    @Environment(\.dismiss) private var dismiss
    let id: CustomThing.ID
    @State private var isEditing = false
    @State private var isConfirmingDelete = false
    @State private var review: Services.RemoteRun?
    @State private var isPreparing = false
    @State private var change: CustomThing.Change?

    var body: some View {
        if let thing = services.customThings.first(where: { $0.id == id }) {
            ThemedList {
                Section {
                    if !thing.purpose.isEmpty { Text(thing.purpose) }
                    Toggle("On", isOn: Binding(
                        get: { thing.isEnabled },
                        set: { value in
                            var changed = thing
                            changed.isEnabled = value
                            save(changed)
                        }))
                    LabeledContent("Runs", value: thing.trigger.label)
                    if thing.environment != .onDevice {
                        LabeledContent("Model", value: thing.model.flatMap(services.remote).map { "\($0.model.name) · \($0.provider.name)" } ?? "Not available")
                    }
                    Button(services.runningThings.contains(id) ? "Running" : "Run Now") { run(thing) }
                        .disabled(services.runningThings.contains(id) || isPreparing)
                } footer: {
                    if thing.environment != .onDevice { Text("You see exactly what is sent, and to whom, before every run.") }
                }
                let blocked = Set(thing.steps.map(\.source)).subtracting(model.scope.readableSources)
                if !blocked.isEmpty {
                    Section {
                        Label(
                            "Needs access to \(blocked.map(\.name).sorted().formatted(.list(type: .and))).",
                            systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
                    }
                }
                if let run = thing.lastRun {
                    Section {
                        if let failure = run.failure {
                            Label(failure, systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
                        } else {
                            Text(run.text).textSelection(.enabled)
                        }
                    } header: { Text("Last Result") } footer: { Text(run.date.formatted(.relative(presentation: .named))) }
                    if let changes = run.changes, !changes.isEmpty {
                        Section {
                            ForEach(changes) { change in
                                Button { self.change = change } label: { Label(change.title, systemImage: change.draft.call.tool.symbol) }
                                    .tint(.primary)
                                    .swipeActions { Button("Dismiss") { Task { await services.settle(change, of: id) } } }
                            }
                        } header: { Text("Suggested Changes") } footer: { Text("Nothing changes until you approve it.") }
                    }
                    if !run.evidence.isEmpty { Section("Based On") { EvidenceList(references: Array(run.evidence.prefix(20))) } }
                }
                Section("What It Reads") {
                    if thing.steps.isEmpty { Text("Nothing. It works from your instructions.").foregroundStyle(.secondaryText) }
                    ForEach(Array(thing.steps.enumerated()), id: \.offset) { _, step in
                        LabeledContent(step.source.name, value: step.query)
                    }
                }
                Section { Button("Delete", role: .destructive) { isConfirmingDelete = true } }
            }
            .navigationTitle(thing.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Edit") { isEditing = true } }
            .sheet(isPresented: $isEditing) { CustomThingEditor(thing: thing) }
            .sheet(item: $review) { run in
                DisclosureReview(request: run.request) { items in Task { await services.run(run, sending: items) } }
            }
            .sheet(item: $change) { change in
                ApprovalView(
                    title: change.title, reason: "Suggested by “\(thing.name)”. Check it before you approve it.", draft: change.draft,
                    photos: change.draft.call.tool.isAboutPhotos ? change.draft.targets : []
                ) { await services.settle(change, of: id) }
            }
            .confirmationDialog("Delete “\(thing.name)”?", isPresented: $isConfirmingDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    Task {
                        try? await services.delete(thing)
                        dismiss()
                    }
                }
            }
        }
    }

    private func run(_ thing: CustomThing) {
        Task {
            guard thing.environment != .onDevice else {
                await services.run(thing)
                return
            }
            isPreparing = true
            defer { isPreparing = false }
            do { review = try await services.prepare(thing) } catch { model.alert = error.localizedDescription }
        }
    }

    private func save(_ thing: CustomThing) {
        Task { do { try await services.save(thing) } catch { model.alert = error.localizedDescription } }
    }
}

struct CustomThingEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(Services.self) private var services
    @Environment(\.dismiss) private var dismiss
    @State var thing: CustomThing
    @State private var problem: String?
    @State private var description = ""
    @State private var isDrafting = false

    private var isNew: Bool { !services.customThings.contains { $0.id == thing.id } }
    private var remote: Services.RemoteChoice? { thing.model.flatMap(services.remote) }

    var body: some View {
        NavigationStack {
            ThemedForm {
                if isNew { describe }
                Section {
                    TextField("Name", text: $thing.name)
                    TextField("What it’s for", text: $thing.purpose, axis: .vertical)
                    ScrollView(.horizontal) {
                        HStack(spacing: 14) {
                            ForEach(Engine.thingSymbols, id: \.self) { symbol in
                                Button { thing.symbol = symbol } label: {
                                    Image(systemName: symbol).frame(width: 36, height: 36)
                                        .background(thing.symbol == symbol ? AnyShapeStyle(.tint.opacity(0.2)) : AnyShapeStyle(.clear), in: .circle)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(symbol.replacingOccurrences(of: ".", with: " "))
                                .accessibilityAddTraits(thing.symbol == symbol ? .isSelected : [])
                            }
                        }
                    }
                    .scrollIndicators(.hidden)
                }
                Section {
                    ForEach($thing.steps.indices, id: \.self) { index in step($thing.steps[index]) }
                        .onDelete { thing.steps.remove(atOffsets: $0) }
                    addSearch.tipSpot(.thingSearches)
                } header: { Text("Look For") } footer: { Text("It can read only these sources, and only while they’re turned on.") }
                Section {
                    TextField("Summarize what’s coming up and what I still need", text: $thing.instructions, axis: .vertical)
                        .lineLimit(3...8)
                        .tipSpot(.thingInstructions)
                } header: { Text("Then") } footer: {
                    Text(remote == nil
                        ? "A model on this iPhone follows these instructions using what was found."
                        : "\(remote!.provider.name) follows these instructions. A search is optional.")
                }
                Section {
                    ForEach(CustomThing.Proposal.allCases, id: \.self) { proposal in
                        Toggle(proposal.label, isOn: Binding(
                            get: { thing.proposals.contains(proposal) },
                            set: { if $0 { thing.proposals.insert(proposal) } else { thing.proposals.remove(proposal) } }))
                    }
                } header: { Text("May Suggest") } footer: {
                    Text("You approve each change separately. Suggestions are worked out by a model on this iPhone. A Thing can never delete anything.")
                }
                Section {
                    Picker("Run", selection: $thing.trigger) {
                        ForEach(CustomThing.Trigger.allCases, id: \.self) { Text($0.label).tag($0) }
                    }
                    .tipSpot(.thingRun)
                    modelPicker
                    if remote?.model.capabilities.contains(.webSearch) == true { Toggle("Web Search", isOn: $thing.usesWebSearch) }
                    if remote == nil { Toggle("Notify me about new results", isOn: $thing.notifies) }
                } footer: {
                    Text(remote != nil ? "You review what is sent before every run, so it only runs when you start it. Content from Google is never sent."
                        : thing.trigger == .manual ? "" : "iOS decides when apps may work, so times aren’t exact. Written answers are made while the app is open.")
                }
                if let problem { Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(.orange) }
            }
            .navigationTitle(thing.name.isEmpty ? "New Thing" : thing.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save", action: save) }
            }
        }
        .tips(.thing, isAvailable: !isDrafting)
    }

    private var describe: some View {
        Section {
            TextField("Every morning, list today’s events and the documents I need", text: $description, axis: .vertical)
                .lineLimit(2...6)
                .tipSpot(.thingDescribe)
            Button(isDrafting ? "Filling In" : "Fill In the Rest", systemImage: "wand.and.sparkles", action: draft)
                .disabled(isDrafting || description.allSatisfy(\.isWhitespace) || services.localModel(.chat) == nil)
        } header: { Text("Describe It") } footer: {
            Text(services.localModel(.chat) == nil
                ? "Install a language model to have this filled in for you, or fill in the parts below yourself."
                : "A model on this iPhone fills in the parts below. Check them before you save.")
        }
    }

    private func draft() {
        isDrafting = true
        problem = nil
        Task {
            defer { isDrafting = false }
            do {
                guard var draft = try await services.draftThing(from: description) else {
                    problem = "That didn’t work out. Try other words, or fill in the parts below."
                    return
                }
                // Keeps its identity and what the draft doesn't cover.
                draft = CustomThing(
                    id: thing.id, name: draft.name, symbol: draft.symbol, purpose: draft.purpose, instructions: draft.instructions,
                    steps: draft.steps, trigger: draft.trigger, notifies: thing.notifies).with(draft.proposals)
                thing = draft
            } catch { problem = error.localizedDescription }
        }
    }

    private var modelPicker: some View {
        Picker("Model", selection: Binding(get: { thing.model }, set: choose)) {
            Text("Automatic, on This iPhone").tag(ModelID?.none)
            ForEach(services.models.languages) { Text($0.name).tag(Optional($0.id)) }
            ForEach(model.settings.providers.filter(\.isEnabled)) { provider in
                Section(provider.name) {
                    ForEach(provider.models) { Text("\($0.name) · \(provider.name)").tag(Optional(provider.modelID($0))) }
                }
            }
        }
    }

    private func choose(_ id: ModelID?) {
        thing.model = id
        let choice = id.flatMap(services.remote)
        thing.environment = choice?.provider.environment ?? .onDevice
        if choice?.model.capabilities.contains(.webSearch) != true { thing.usesWebSearch = false }
        guard choice != nil else { return }
        thing.trigger = .manual
        thing.notifies = false
    }

    private var addSearch: some View {
        Menu("Add Search", systemImage: "plus") {
            ForEach(SourceKind.allCases, id: \.self) { source in
                Button(source.name) { thing.steps.append(.init(source: source, query: "", days: source.isCalendar ? 14 : nil)) }
            }
        }
    }

    private func step(_ step: Binding<CustomThing.Step>) -> some View {
        VStack(alignment: .leading) {
            Text(step.wrappedValue.source.name).font(.subheadline).foregroundStyle(.secondaryText)
            TextField("Passport, boarding pass", text: step.query)
            Picker("From", selection: step.days) {
                Text("Any time").tag(Int?.none)
                ForEach(Engine.thingPeriods, id: \.self) { days in
                    Text(step.wrappedValue.source.isCalendar ? "Next \(days) days" : "Last \(days) days").tag(Optional(days))
                }
            }
        }
    }

    private func save() {
        do { try thing.validate() } catch {
            problem = error.message
            return
        }
        Task {
            do {
                if thing.notifies, !model.settings.notifies { await model.setNotifications(true) }
                try await services.save(thing)
                dismiss()
            } catch { problem = error.localizedDescription }
        }
    }
}

private extension CustomThing {
    func with(_ proposals: Set<Proposal>) -> CustomThing {
        var thing = self
        thing.proposals = proposals
        return thing
    }
}

extension ToolID {
    var isAboutPhotos: Bool { [.createAlbum, .addToAlbum, .deletePhotos].contains(self) }

    var symbol: String {
        switch self {
        case .createAlbum, .addToAlbum: "rectangle.stack.badge.plus"
        case .deletePhotos: "trash"
        case .renameFile: "pencil"
        case .moveFile, .moveFiles: "folder"
        default: "calendar.badge.plus"
        }
    }
}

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

    var body: some View {
        if let thing = services.customThings.first(where: { $0.id == id }) {
            List {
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
                    Button(services.runningThings.contains(id) ? "Running" : "Run Now") { Task { await services.run(thing) } }
                        .disabled(services.runningThings.contains(id))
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
                    if !run.evidence.isEmpty { Section("Based On") { EvidenceList(references: run.evidence) } }
                }
                Section("What It Reads") {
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

    private let symbols = [
        "sparkle.magnifyingglass", "airplane", "house", "cart", "heart", "briefcase", "graduationcap",
        "fork.knife", "creditcard", "figure.run", "pawprint", "book", "gift", "car",
    ]

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $thing.name)
                    TextField("What it’s for", text: $thing.purpose, axis: .vertical)
                    ScrollView(.horizontal) {
                        HStack(spacing: 14) {
                            ForEach(symbols, id: \.self) { symbol in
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
                    Text("A model on this iPhone follows these instructions using what was found. It can’t change anything.")
                }
                Section {
                    Picker("Run", selection: $thing.trigger) {
                        ForEach(CustomThing.Trigger.allCases, id: \.self) { Text($0.label).tag($0) }
                    }
                    .tipSpot(.thingRun)
                    if services.models.languages.count > 1 {
                        Picker("Model", selection: $thing.model) {
                            Text("Automatic").tag(ModelID?.none)
                            ForEach(services.models.languages) { Text($0.name).tag(Optional($0.id)) }
                        }
                    }
                    Toggle("Notify me about new results", isOn: $thing.notifies)
                } footer: {
                    Text(thing.trigger == .manual ? "" : "iOS decides when apps may work, so times aren’t exact. Written answers are made while the app is open.")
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
        .tips(.thing)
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
            Text(step.wrappedValue.source.name).font(.subheadline).foregroundStyle(.secondary)
            TextField("Passport, boarding pass", text: step.query)
            Picker("From", selection: step.days) {
                Text("Any time").tag(Int?.none)
                ForEach([1, 7, 14, 30, 90, 365], id: \.self) { days in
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

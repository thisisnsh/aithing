import AIThingCore
import SwiftUI

struct MemoriesView: View {
    @Environment(AppModel.self) private var model
    @Environment(Services.self) private var services
    @State private var memories: [Memory] = []
    @State private var editing: Memory?
    @State private var isConfirmingReset = false

    var body: some View {
        ThemedList {
            Section {
                Toggle("Personalize", isOn: Binding(
                    get: { model.settings.usesPersonalization },
                    set: { value in
                        model.update { $0.usesPersonalization = value }
                        Task { await services.refreshHome() }
                    }))
            } footer: {
                Text("Uses the facts below in answers, and what you accept or dismiss to order suggestions. It stays on this iPhone and is never sent to a server.")
            }
            Section {
                ForEach(memories.filter { $0.person == nil || $0.kind == .confirmed }) { memory in
                    Button { editing = memory } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(memory.text)
                            Text(memory.kind == .confirmed ? "You added this" : "A guess from your choices")
                                .font(.subheadline).foregroundStyle(.secondaryText)
                        }
                    }
                    .tint(.primary)
                    .swipeActions {
                        Button("Delete", role: .destructive) { change { try await services.library.deleteMemory(memory.id) } }
                    }
                }
                Button("Add a Fact", systemImage: "plus") { editing = Memory(kind: .confirmed, text: "") }
            } header: { Text("Facts") }
            let people = memories.filter { $0.person != nil && $0.kind == .inferred }
            if !people.isEmpty {
                Section {
                    ForEach(people) { memory in
                        NavigationLink {
                            PersonView(memory: memory, edit: { editing = memory }, forget: {
                                change { try await services.library.deleteMemory(memory.id) }
                            })
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(memory.person ?? "")
                                Text(memory.text).font(.subheadline).foregroundStyle(.secondaryText)
                            }
                        }
                        .swipeActions {
                            Button("Forget", role: .destructive) { change { try await services.library.deleteMemory(memory.id) } }
                        }
                    }
                } header: { Text("People") } footer: {
                    Text("Guesses from events on this iPhone that you share with someone. Used in an answer only when you mention them.")
                }
            }
            Section {
                Button("Forget What It Learned", role: .destructive) { isConfirmingReset = true }
                    .confirmationDialog("Forget everything it learned about you?", isPresented: $isConfirmingReset, titleVisibility: .visible) {
                        Button("Forget", role: .destructive) {
                            change {
                                try await services.library.deleteAllMemories()
                                try await services.library.resetFeedback()
                            }
                        }
                    } message: { Text("This deletes everything above and the record of suggestions you accepted or dismissed. People can come back from your calendar, unless you turn off Personalize.") }
            }
        }
        .navigationTitle("What AI Thing Knows")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .sheet(item: $editing) { memory in
            MemoryEditor(memory: memory) { saved in change { try await services.library.save(saved) } }
        }
    }

    private func load() async { memories = (try? await services.library.memories()) ?? [] }

    private func change(_ action: @escaping () async throws -> Void) {
        Task {
            do { try await action() } catch { model.alert = error.localizedDescription }
            await load()
            await services.refreshHome()
        }
    }
}

private struct PersonView: View {
    @Environment(\.dismiss) private var dismiss
    let memory: Memory
    let edit: () -> Void
    let forget: () -> Void

    var body: some View {
        ThemedList {
            Section {
                Text(memory.text)
                Button("Correct This", action: edit)
            } footer: { Text(memory.confidence == .possible ? "A guess with little to go by." : "A guess.") }
            Section("Based On") { EvidenceList(references: memory.evidence) }
            Section {
                Button("Forget This Person", role: .destructive) {
                    forget()
                    dismiss()
                }
            } footer: { Text("They won’t be suggested here again. Your events and files stay as they are.") }
        }
        .navigationTitle(memory.person ?? "")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct MemoryEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State var memory: Memory
    let save: (Memory) -> Void

    var body: some View {
        NavigationStack {
            ThemedForm {
                Section {
                    TextField("I’m vegetarian", text: $memory.text, axis: .vertical).lineLimit(2...6)
                } footer: { Text("Saving makes this a fact you confirmed.") }
            }
            .navigationTitle("Fact").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        memory.kind = .confirmed
                        memory.confidence = .certain
                        memory.updated = .now
                        save(memory)
                        dismiss()
                    }
                    .disabled(memory.text.allSatisfy(\.isWhitespace))
                }
            }
        }
    }
}

struct ActivityView: View {
    @Environment(Services.self) private var services
    @State private var entries: [ActivityEntry] = []

    var body: some View {
        ThemedList {
            ForEach(entries) { entry in
                VStack(alignment: .leading, spacing: 2) {
                    Label(entry.summary, systemImage: symbol(entry))
                    if let detail = entry.detail { Text(detail).font(.subheadline).foregroundStyle(.secondaryText) }
                    Text(([entry.created.formatted(date: .abbreviated, time: .shortened), entry.model] + entry.sources.map { Optional($0.name) })
                        .compactMap(\.self).joined(separator: " · "))
                        .font(.caption).foregroundStyle(.secondaryText)
                }
            }
            if !entries.isEmpty {
                Button("Clear Activity", role: .destructive) {
                    Task {
                        try? await services.library.deleteActivity()
                        entries = []
                    }
                }
            }
        }
        .overlay {
            if entries.isEmpty {
                ContentUnavailableView(
                    "No Activity", systemImage: "list.bullet.rectangle",
                    description: Text("Changes to your items and anything you share with a server are listed here."))
            }
        }
        .navigationTitle("Activity")
        .navigationBarTitleDisplayMode(.inline)
        .task { entries = (try? await services.library.activity()) ?? [] }
    }

    private func symbol(_ entry: ActivityEntry) -> String {
        if entry.outcome == .failed { return "exclamationmark.triangle" }
        return switch entry.kind {
        case .action: "checkmark.circle"
        case .disclosure: "arrow.up.forward.circle"
        case .workflow: "play.circle"
        }
    }
}

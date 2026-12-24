import AIThingCore
import CoreTransferable
import SwiftUI
import UniformTypeIdentifiers

struct MemoriesView: View {
    @Environment(AppModel.self) private var model
    @Environment(Services.self) private var services
    @State private var memories: [Memory] = []
    @State private var editing: Memory?
    @State private var isConfirmingReset = false

    var body: some View {
        List {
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
                ForEach(memories) { memory in
                    Button { editing = memory } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(memory.text)
                            Text(memory.kind == .confirmed ? "You added this" : "A guess from your choices")
                                .font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                    .tint(.primary)
                    .swipeActions {
                        Button("Delete", role: .destructive) { change { try await services.library.deleteMemory(memory.id) } }
                    }
                }
                Button("Add a Fact", systemImage: "plus") { editing = Memory(kind: .confirmed, text: "") }
            } header: { Text("Facts") }
            Section {
                Button("Forget What It Learned", role: .destructive) { isConfirmingReset = true }
                    .confirmationDialog("Forget everything it learned about you?", isPresented: $isConfirmingReset, titleVisibility: .visible) {
                        Button("Forget", role: .destructive) {
                            change {
                                try await services.library.deleteAllMemories()
                                try await services.library.resetFeedback()
                            }
                        }
                    } message: { Text("This deletes the facts above and the record of suggestions you accepted or dismissed.") }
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

private struct MemoryEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State var memory: Memory
    let save: (Memory) -> Void

    var body: some View {
        NavigationStack {
            Form {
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
        List {
            ForEach(entries) { entry in
                VStack(alignment: .leading, spacing: 2) {
                    Label(entry.summary, systemImage: symbol(entry))
                    if let detail = entry.detail { Text(detail).font(.subheadline).foregroundStyle(.secondary) }
                    Text(([entry.created.formatted(date: .abbreviated, time: .shortened), entry.model] + entry.sources.map { Optional($0.name) })
                        .compactMap(\.self).joined(separator: " · "))
                        .font(.caption).foregroundStyle(.secondary)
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

struct DataView: View {
    @Environment(AppModel.self) private var model
    @Environment(Services.self) private var services
    @State private var storage = 0
    @State private var isConfirmingErase = false
    @State private var isConfirmingReindex = false
    @State private var isConfirmingHistory = false

    var body: some View {
        List {
            Section {
                Picker("Changes", selection: Binding(
                    get: { model.settings.autonomy }, set: { value in model.update { $0.autonomy = value } })
                ) {
                    Text("Never").tag(Autonomy.observe)
                    Text("Suggest only").tag(Autonomy.suggest)
                    Text("Ask me each time").tag(Autonomy.approveAndAct)
                }
            } footer: { Text("Whether AI Thing may change your photos, files and calendar. It never does so without asking.") }
            Section {
                Toggle("Work in the Background", isOn: Binding(
                    get: { model.settings.analyzesInBackground }, set: { value in model.update { $0.analyzesInBackground = value } }))
                Toggle("Notifications", isOn: Binding(
                    get: { model.settings.notifies }, set: { value in Task { await model.setNotifications(value) } }))
            } footer: { Text("Background work happens while charging, when iOS allows it. Models run only while the app is open. Notifications don’t show personal details.") }
            Section("Storage") {
                LabeledContent("Index and history", value: storage.formatted(.byteCount(style: .file)))
                LabeledContent("Models", value: services.models.installed.reduce(0) { $0 + $1.size }.formatted(.byteCount(style: .file)))
                Button("Rebuild Index") { isConfirmingReindex = true }
                    .confirmationDialog("Rebuild the index?", isPresented: $isConfirmingReindex, titleVisibility: .visible) {
                        Button("Rebuild") { reindex() }
                    } message: { Text("Everything is read again. This can take a while with a large library.") }
            }
            Section {
                Picker("Keep History", selection: Binding(
                    get: { model.settings.historyDays },
                    set: { value in
                        model.update { $0.historyDays = value }
                        Task { try? await services.library.pruneHistory(olderThan: value) }
                    })
                ) {
                    Text("Until I delete it").tag(Int?.none)
                    ForEach([7, 30, 90, 365], id: \.self) { Text("\($0) days").tag(Optional($0)) }
                }
                Button("Delete All Conversations", role: .destructive) { isConfirmingHistory = true }
                    .confirmationDialog("Delete all conversations?", isPresented: $isConfirmingHistory, titleVisibility: .visible) {
                        Button("Delete", role: .destructive) { Task { try? await services.library.deleteAllConversations() } }
                    }
                ShareLink(item: PersonalExport(library: services.library), preview: SharePreview("AI Thing Data")) { Text("Export My Data") }
            } header: { Text("History") } footer: {
                Text("The export is a file with your facts, conversations and Things. It isn’t encrypted, so keep it somewhere safe.")
            }
            Section {
                Button("Erase All App Data", role: .destructive) { isConfirmingErase = true }
                    .confirmationDialog("Erase all app data?", isPresented: $isConfirmingErase, titleVisibility: .visible) {
                        Button("Erase", role: .destructive) { Task { await model.eraseAll() } }
                    } message: {
                        Text("This removes the index, history, facts, models, connections and your choices. Your photos, files and events aren’t touched.")
                    }
            } footer: { Text("Permissions stay as they are. You can change them in Settings.") }
        }
        .navigationTitle("Privacy and Data")
        .navigationBarTitleDisplayMode(.inline)
        .task { storage = await services.library.storageBytes() }
    }

    private func reindex() {
        Task {
            services.indexer.stop()
            await services.indexer.waitUntilStopped()
            for source in SourceKind.allCases { try? await services.library.remove(source: source) }
            await services.indexer.refreshCounts()
            services.analyze(.requested)
        }
    }
}

private struct PersonalExport: Transferable {
    let library: Library

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .json) { try await $0.library.exportPersonalData() }
            .suggestedFileName("AI Thing Data.json")
    }
}

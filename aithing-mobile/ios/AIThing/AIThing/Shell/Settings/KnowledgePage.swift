import AIThingCore
import SwiftUI

/// Facts the user added, and guesses, always told apart.
struct KnowledgePage: View {
    @Environment(AppModel.self) private var model
    @Environment(Services.self) private var services
    @Environment(Router.self) private var router
    @State private var memories: [Memory]?
    @State private var editing: Memory?
    @State private var isForgetting = false

    var body: some View {
        Page(title: "What it knows", detail: "It stays on this iPhone and is never sent to a connected model.") {
            VStack(alignment: .leading, spacing: 0) {
                CardGroup {
                    SwitchRow(title: "Personalize", detail: "Use these in answers and suggestions", isOn: Binding(
                        get: { model.settings.usesPersonalization },
                        set: { value in
                            model.update { $0.usesPersonalization = value }
                            Task { await services.refreshHome() }
                        }))
                }
                if let memories {
                    KnowledgeList(memories: memories) { editing = $0 } open: { router.push(.person($0)) }
                    Button("Forget what it learned") { isForgetting = true }.buttonStyle(.softDelete).padding(.top, 20)
                } else { LoadingRow("Loading").padding(.top, 20) }
            }
            .task(id: router.path.count) { await load() }
        }
        .sheet(item: $editing) { memory in
            FactEditor(memory: memory, isNew: memories?.contains { $0.id == memory.id } != true) { saved in change { try await services.library.save(saved) } }
                delete: { change { try await services.library.deleteMemory(memory.id) } }
        }
        .confirmationDialog("Forget everything it learned about you?", isPresented: $isForgetting, titleVisibility: .visible) {
            Button("Forget", role: .destructive) {
                Usage.log(.dataDeleted("everything_learned"))
                change {
                    try await services.library.deleteAllMemories()
                    try await services.library.resetFeedback()
                }
            }
        } message: {
            Text("This deletes the facts, people and the record of suggestions you accepted or turned down. People can come back from your calendar, unless you turn off Personalize.")
        }
    }

    private func load() async { memories = (try? await services.library.memories()) ?? [] }

    private func change(_ action: @escaping () async throws -> Void) {
        Task {
            do { try await action() } catch { model.fail(error) }
            await load()
            await services.refreshHome()
        }
    }
}

private struct KnowledgeList: View {
    let memories: [Memory]
    let edit: (Memory) -> Void
    let open: (Memory) -> Void

    var body: some View {
        let people = memories.filter { $0.person != nil && $0.kind == .inferred }
        GroupTitle("Facts")
        CardGroup {
            ForEach(memories.filter { $0.person == nil || $0.kind == .confirmed }) { memory in
                Button { edit(memory) } label: {
                    ItemRow(title: memory.text, detail: memory.kind == .confirmed ? "You added this" : "A guess from your choices") { Chevron() }
                }
                .buttonStyle(.row).accessibilityHint("Change or delete it")
            }
            Button { edit(Memory(kind: .confirmed, text: "")) } label: { LinkRow(title: "Add a Fact", symbol: "plus", isStrong: true, hasChevron: false) }.buttonStyle(.row)
        }
        if !people.isEmpty {
            GroupTitle("People")
            CardGroup {
                ForEach(people) { memory in
                    Button { open(memory) } label: { ItemRow(title: memory.person ?? "", detail: memory.text) { Chevron() } }.buttonStyle(.row)
                }
            }
            Note("Guesses from events you share with someone. An answer uses them only when you mention that person.")
        }
    }
}

/// What it thinks about someone, and from which events.
struct KnownPersonPage: View {
    @Environment(AppModel.self) private var model
    @Environment(Services.self) private var services
    @Environment(\.dismiss) private var dismiss
    let memory: Memory
    @State private var isEditing = false

    var body: some View {
        Page(title: memory.person ?? "Someone", detail: memory.confidence == .possible ? "A guess with little to go by." : "A guess.") {
            Text(memory.text).font(.title3).padding(.bottom, 16)
            HStack(spacing: 8) {
                Button("Correct This") { Usage.tap("correct_guess", on: "known_person"); isEditing = true }.buttonStyle(.soft)
                Button("Forget") { Usage.log(.dataDeleted("person")); act { try await services.library.deleteMemory(memory.id) } }.buttonStyle(.softDelete)
            }
            Note("After Forget, they aren’t suggested here again. Your events and files stay as they are.")
            GroupTitle("Based on")
            ItemList(references: memory.evidence)
        }
        .sheet(isPresented: $isEditing) {
            FactEditor(memory: memory, isNew: false) { saved in act { try await services.library.save(saved) } } delete: { act { try await services.library.deleteMemory(memory.id) } }
        }
    }

    private func act(_ action: @escaping () async throws -> Void) {
        Task {
            do {
                try await action()
                await services.refreshHome()
                dismiss()
            } catch { model.fail(error) }
        }
    }
}

private struct FactEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State var memory: Memory
    let isNew: Bool
    let save: (Memory) -> Void
    let delete: () -> Void
    @FocusState private var isFocused: Bool

    var body: some View {
        SheetPage(title: isNew ? "Add a fact" : "Change this fact", detail: memory.kind == .inferred ? "This is a guess. Saving it makes it a fact you confirmed." : nil) {
            TextField("Fact", text: $memory.text, prompt: Text("I’m vegetarian").foregroundStyle(.secondaryText), axis: .vertical)
                .font(.title3).lineLimit(2...6).focused($isFocused)
                .padding(18).background(.group, in: .rect(cornerRadius: 24))
            if !isNew {
                Button("Delete") {
                    Usage.log(.dataDeleted("fact"))
                    delete()
                    dismiss()
                }
                .buttonStyle(.softDelete).padding(.top, 16)
            }
        } bottom: {
            Button("Save") {
                Usage.tap(isNew ? "add_fact" : "change_fact", on: "knowledge")
                memory.kind = .confirmed
                memory.confidence = .certain
                memory.updated = .now
                save(memory)
                dismiss()
            }
            .buttonStyle(.main).disabled(memory.text.allSatisfy(\.isWhitespace))
        }
        .onAppear { isFocused = isNew }
    }
}

private struct KnowledgePreview: View {
    var body: some View {
        Page(title: "What it knows", detail: "It stays on this iPhone and is never sent to a connected model.") {
            KnowledgeList(memories: PreviewData.memories) { _ in } open: { _ in }
        }
        .previewed()
    }
}

#Preview("Facts") { KnowledgePreview() }
#Preview("Facts, dark") { KnowledgePreview().preferredColorScheme(.dark) }
#Preview("Fact") { FactEditor(memory: PreviewData.memories[0], isNew: false) { _ in } delete: {} }

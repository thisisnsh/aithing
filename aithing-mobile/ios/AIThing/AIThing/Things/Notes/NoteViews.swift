import AIThingCore
import SwiftUI

struct RecentNotes: View {
    @Environment(Router.self) private var router
    let data: ThingData
    @State private var notes: [Resource]?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            GroupTitle("Changed last")
            if let notes {
                NoteRows(notes: Array(notes.prefix(6))) { router.item = $0 }
                if notes.count > 6 { Button("All Notes") { router.push(.part(.notes, NotesInterface.all)) }.buttonStyle(.soft).padding(.top, 10) }
            } else { LoadingRow("Reading your notes") }
        }
        .task(id: data.count(.notes)) { notes = await NoteRows.latest(data) }
    }
}

struct NoteRows: View {
    let notes: [Resource]
    let open: (Resource) -> Void

    static func latest(_ data: ThingData) async -> [Resource] {
        await data.items(SearchFilter(sources: [.notes])).sorted { ($0.modified ?? .distantPast) > ($1.modified ?? .distantPast) }
    }

    var body: some View {
        if notes.isEmpty { Text("No notes found.").font(.subheadline).foregroundStyle(.secondaryText).padding(.vertical, 8) }
        ForEach(notes) { note in
            Button { open(note) } label: {
                ItemRow(title: note.title, detail: note.modified?.formatted(date: .abbreviated, time: .omitted), leading: IconTile(symbol: "note.text")) { Chevron() }
            }
            .buttonStyle(.row)
        }
    }
}

struct AllNotesPage: View {
    @Environment(Router.self) private var router
    let data: ThingData
    @State private var notes: [Resource]?
    @State private var text = ""

    var body: some View {
        Page(title: "All notes", detail: "Copies on this iPhone") {
            SearchField(prompt: "Find by title", text: $text).padding(.bottom, 8).task { notes = await NoteRows.latest(data) }
            if let notes { NoteRows(notes: text.isEmpty ? notes : notes.filter { $0.title.localizedStandardContains(text) }) { router.item = $0 } } else { LoadingRow("Reading your notes") }
        }
    }
}

/// The open to-dos of one note, and the note itself.
struct ToDoNote: View {
    @Environment(Router.self) private var router
    let item: ResourceReference
    let data: ThingData
    @State private var open: [String]?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let open {
                CardGroup { ForEach(Array(open.enumerated()), id: \.offset) { ItemRow(title: $0.element) } }
                Button("Open Note") { Task { router.item = await data.resources([item]).first } }.buttonStyle(.soft).padding(.top, 14)
                Note("This is a copy. Tick things off in Notes, and they leave here after the shortcut has run again.")
            } else { LoadingRow("Reading the note") }
        }
        .task { open = NotesThing.toDos(in: await data.text(of: item, limit: 8_000)) }
    }
}

struct NoteCard: View {
    let note: Resource
    let data: ThingData
    @State private var text = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(note.title).font(.subheadline.weight(.semibold)).foregroundStyle(.ink).lineLimit(2)
            Text(text).font(.caption).foregroundStyle(.secondaryText)
        }
        .padding(14).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .task { text = String(await data.text(of: note.reference, limit: 400).dropFirst(note.title.count).trimmingCharacters(in: .whitespacesAndNewlines)) }
    }
}

struct NotePage: View {
    @Environment(AppModel.self) private var model
    let note: NoteCopy
    let close: () -> Void
    @State private var isDeleting = false

    var body: some View {
        Page(title: note.title, detail: note.created == nil ? "A copy of your note" : "Changed \(note.modified.formatted(date: .long, time: .omitted))") {
            Text(note.text).font(.body).foregroundStyle(.ink).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 8)
            Button("Delete Copy") { isDeleting = true }.buttonStyle(.softDelete).padding(.top, 24)
            if note.origin == .shortcut { Note("The note itself stays in Notes, and the shortcut brings a copy back when it runs again.") }
        }
        .confirmationDialog("Delete this copy?", isPresented: $isDeleting, titleVisibility: .visible) {
            Button("Delete Copy", role: .destructive) {
                model.deleteNotes([note.id])
                close()
            }
        }
    }
}

struct NotesOptions: View {
    @Environment(AppModel.self) private var model
    let count: Int
    @State private var isSettingUp = false
    @State private var isDeleting = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            GroupTitle("Copies")
            CardGroup {
                Button { isSettingUp = true } label: { LinkRow(title: "How the shortcut works") }.buttonStyle(.row)
                Button("Delete All Copies") { isDeleting = true }.foregroundStyle(.red).frame(minHeight: 54)
            }
            Note("\(count == 1 ? "1 copy is" : "\(count) copies are") on this iPhone. AI Thing can’t change your notes. Locked notes aren’t included.")
        }
        .sheet(isPresented: $isSettingUp) { NotesSetup() }
        .confirmationDialog("Delete all copies?", isPresented: $isDeleting, titleVisibility: .visible) {
            Button("Delete All Copies", role: .destructive) { model.deleteNotes(nil) }
        } message: { Text("Your notes stay in Notes. If the shortcut runs again, it brings copies back.") }
    }
}

/// How notes get here. The app can't do these steps for the user.
struct NotesSetup: View {
    @Environment(\.openURL) private var openURL

    var body: some View {
        SheetPage(title: "Bring in your notes", detail: "A shortcut gives AI Thing copies of your notes. They stay on this iPhone.") {
            GroupTitle("Make the shortcut")
            steps(AppLinks.notesShortcut == nil ? [
                "Open Shortcuts and make a new shortcut.",
                "Add “Find Notes”. Leave it at all notes.",
                "Add “Give Notes to AI Thing”. It takes the notes from the step before.",
                "Run it once, and allow what iOS asks.",
            ] : ["Add the shortcut with the button below.", "Run it once, and allow what iOS asks."])
            GroupTitle("Keep it up to date")
            steps(["In Shortcuts, open Automation and add “Time of Day”.", "Choose Daily and Run Immediately, then pick the shortcut."])
            GroupTitle("Only one note")
            Note("In any app, share a text and choose AI Thing.")
        } bottom: {
            if let link = AppLinks.notesShortcut { Button("Add the Shortcut") {
                Usage.tap("add_shortcut", on: "notes_setup")
                openURL(link)
            }.buttonStyle(.main) } else {
                Button("Open Shortcuts") {
                    Usage.tap("open_shortcuts", on: "notes_setup")
                    openURL(URL(string: "shortcuts://create-shortcut")!)
                }.buttonStyle(.main)
            }
        }
    }

    private func steps(_ texts: [String]) -> some View {
        CardGroup { ForEach(Array(texts.enumerated()), id: \.offset) { index, text in ItemRow(title: "\(index + 1). \(text)") } }
    }
}

#Preview("Set up") { NotesSetup().previewed() }
#Preview("Set up, dark") { NotesSetup().previewed().preferredColorScheme(.dark) }
#Preview("Set up, large text") { NotesSetup().previewed().dynamicTypeSize(.accessibility2) }
#Preview("A note") { NavigationStack { NotePage(note: PreviewData.note) {} }.previewed() }

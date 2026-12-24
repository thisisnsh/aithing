import Foundation
import Testing
@testable import AIThingCore

/// Everything here is made up.
struct NotesTests {
    private func store() -> NoteStore { NoteStore(directory: FileManager.default.temporaryDirectory.appending(path: "notes-\(UUID().uuidString)")) }
    private func new(_ text: String, _ created: Double? = nil) -> NoteStore.Incoming { .init(text, created: created.map(Date.init(timeIntervalSince1970:))) }

    @Test func keepsUpWithNotes() throws {
        let store = store()
        #expect(try store.take([new("Lisbon\nPack the camera"), new("Recipes\nTwo eggs"), new("  \n")], isAll: true) == .init(added: 2, changed: 0, removed: 0, total: 2))
        let ids = Set(store.identifiers())
        // The same notes again, one of them longer. It stays the same note.
        #expect(try store.take([new("Lisbon\nPack the camera\nBuy a ticket"), new("Recipes\nTwo eggs")], isAll: true) == .init(added: 0, changed: 1, removed: 0, total: 2))
        #expect(Set(store.identifiers()) == ids)
        // One is gone. Without knowing that these are all, it stays.
        #expect(try store.take([new("Recipes\nTwo eggs")], isAll: false).total == 2)
        #expect(try store.take([new("Recipes\nTwo eggs")], isAll: true) == .init(added: 0, changed: 0, removed: 1, total: 1))
        // Nothing at all means that the shortcut failed.
        #expect(try store.take([], isAll: true).total == 1)
        try store.removeAll()
        #expect(store.isEmpty)
    }

    @Test func recognizesANoteWithANewTitle() throws {
        let store = store()
        try store.take([new("Trip\nPack the camera\nBuy a ticket\nCall the hotel"), new("Old name\nx", 1_000)], isAll: true)
        let ids = Set(store.identifiers())
        let change = try store.take([new("Lisbon trip\nPack the camera\nBuy a ticket\nCall the hotel"), new("New name\ny", 1_000)], isAll: true)
        #expect(change.changed == 2 && change.added == 0 && Set(store.identifiers()) == ids)
        #expect(Set(store.all().map(\.title)) == ["Lisbon trip", "New name"])
    }

    @Test func sharedNotesOutliveTheShortcut() throws {
        let store = store()
        try store.save(NoteCopy(id: "shared", text: "From the share sheet", origin: .shared))
        try store.take([new("One")], isAll: true)
        try store.take([new("Two\nother")], isAll: true)
        #expect(Set(store.all().map(\.title)) == ["From the share sheet", "Two"])
        // An identifier never leads out of the folder.
        #expect(store.note("../secret") == nil)
        try store.remove("../secret")
    }

    @Test func thousandsOfNotesAreQuick() throws {
        let store = store(), notes = (0..<2_000).map { new("Note \($0)\nLine one of \($0)\nLine two of \($0)", Double($0) * 100) }
        try store.take(notes, isAll: true)
        let start = Date.now
        #expect(try store.take(notes, isAll: true) == .init(added: 0, changed: 0, removed: 0, total: 2_000))
        #expect(Date.now.timeIntervalSince(start) < 5)
        try store.removeAll()
    }

    @Test func findsWhatIsOpen() {
        let text = "Flat\n- [ ] Call the plumber\n- [x] Pay the deposit\n☐ Measure the window\nTo do: book a van\nThe to do list is long\n[ ] Keys"
        #expect(NotesThing.toDos(in: text) == ["Call the plumber", "Measure the window", "book a van", "Keys"])
        #expect(NotesThing.toDos(in: "Nothing to do here").isEmpty)
    }

    @Test func suggestsAndLinks() async throws {
        let library = try Library(url: nil), notes = NotesThing()
        let scope = AccessScope(enabledThings: [.notes, .calendar], authorizations: [.notes: .granted, .nativeCalendar: .granted])
        for note in [
            NoteCopy(id: "a", text: "Flat\n- [ ] Call the plumber\n- [ ] Buy paint", origin: .shortcut, created: .now),
            NoteCopy(id: "b", text: "Trip\nBooking reference: K7QX2M", origin: .shortcut),
            NoteCopy(id: "c", text: "Old\n- [ ] Forgotten", origin: .shortcut, created: .distantPast, modified: .now.addingTimeInterval(-100 * 86_400)),
        ] {
            let (item, chunks) = NotesThing.resource(note)
            try await library.index(item, chunks: chunks, space: nil)
        }
        let context = SuggestionContext(library: library, scope: scope)
        let found = try await notes.suggestions(from: context)
        #expect(found.map(\.title) == ["2 to-dos in “Flat”"] && found[0].reason == "Call the plumber, and 1 more.")
        #expect(notes.offers(from: found, in: OfferContext()).first?.opens == .page)
        let clues = try #require(try await notes.clues(from: context))
        #expect(Set(clues.map(\.title)) == ["Flat", "Trip"])
        #expect(clues.first { $0.title == "Trip" }?.codes == ["K7QX2M"] && clues.first { $0.title == "Trip" }?.made == nil)
    }

    @Test func aQuestionAboutNotesSearchesThem() async throws {
        let library = try Library(url: nil)
        let (item, chunks) = NotesThing.resource(NoteCopy(id: "wifi", text: "Cabin\nThe wifi password is on the fridge", origin: .shared))
        try await library.index(item, chunks: chunks, space: nil)
        let engine = Engine(library: library)
        let scope = AccessScope(enabledThings: [.notes], authorizations: [.notes: .granted])
        var hits: [SearchHit] = []
        for try await event in engine.ask("Where is the wifi password in my notes?", scope: scope, model: nil, embedder: nil, usesMemory: false) {
            if case .evidence(let found) = event { hits = found }
        }
        #expect(hits.map(\.id.identifier) == ["wifi"])
    }
}

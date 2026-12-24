import AIThingCore
import SwiftUI

struct NotesInterface: ThingInterface {
    let module: any ThingModule = NotesThing()
    let examples = ["What did I note about the flat?", "Find my packing list"]

    func summary(_ data: ThingData) -> String? {
        let count = data.count(.notes)
        return count == 0 ? nil : count == 1 ? "1 note" : "\(count.formatted()) notes"
    }

    func element(_ context: ElementContext) -> AnyView? {
        switch context.place {
        case .page: RecentNotes(data: context.data).erased
        case .detail: context.offer?.items.first.map { ToDoNote(item: $0, data: context.data).erased }
        case .source: context.resources.first.map { NoteCard(note: $0, data: context.data).erased }
        default: nil
        }
    }

    func part(_ name: String, _ data: ThingData) -> AnyView? { name == Self.all ? AllNotesPage(data: data).erased : nil }

    static let all = "all"
}

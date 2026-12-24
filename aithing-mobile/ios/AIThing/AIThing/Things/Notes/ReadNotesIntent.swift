import AIThingCore
import AppIntents

/// The action that a shortcut gives notes to. It only saves copies: reading them follows when
/// the app is open, or at the next check in the background.
struct ReadNotesIntent: AppIntent {
    static let title: LocalizedStringResource = "Give Notes to AI Thing"
    static let description = IntentDescription("Keeps copies of your notes on this iPhone, so AI Thing can find them. Your notes stay as they are.")

    @Parameter(title: "Notes") var notes: [String]
    @Parameter(title: "Creation Dates", description: "Optional, in the same order as the notes") var created: [Date]?
    @Parameter(title: "Modification Dates", description: "Optional, in the same order as the notes") var modified: [Date]?
    @Parameter(title: "These Are All My Notes", description: "Copies of notes that aren’t included are deleted", default: true) var isAll: Bool

    static var parameterSummary: some ParameterSummary {
        Summary("Give \(\.$notes) to AI Thing") {
            \.$created
            \.$modified
            \.$isAll
        }
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let model = AppModel.shared
        guard model.settings.enabledThings.contains(.notes) else { throw Problem.isOff }
        // Dates that don't line up would end up at the wrong note.
        let created = created?.count == notes.count ? created : nil, modified = modified?.count == notes.count ? modified : nil
        let incoming = notes.indices.map { NoteStore.Incoming(notes[$0], created: created?[$0], modified: modified?[$0]) }
        let store = model.notes, isAll = isAll
        let change = try await Task.detached { try store.take(incoming, isAll: isAll) }.value
        Usage.log(.notesReceived(new: change.added, total: change.total))
        model.notesChanged()
        let news = [(change.added, "new"), (change.changed, "changed"), (change.removed, "gone")].filter { $0.0 > 0 }.map { "\($0.0) \($0.1)" }
        return .result(dialog: "AI Thing has \(change.total) notes\(news.isEmpty ? ", nothing new" : ": \(news.joined(separator: ", "))").")
    }

    enum Problem: Error, CustomLocalizedStringResourceConvertible {
        case isOff
        var localizedStringResource: LocalizedStringResource { "Turn on Notes in AI Thing first." }
    }
}

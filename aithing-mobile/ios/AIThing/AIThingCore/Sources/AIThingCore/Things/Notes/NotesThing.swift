import Foundation

extension ThingID {
    public static let notes = ThingID(rawValue: "builtin.notes")
}

extension FeatureID {
    public static let findNotes = FeatureID(rawValue: "notes.find")
    public static let toDos = FeatureID(rawValue: "notes.todos")
}

extension ToolID {
    public static let searchNotes = ToolID(rawValue: "notes.search")
}

extension SuggestionKind {
    public static let toDos = SuggestionKind(rawValue: "noteToDos")
}

extension ClueKind {
    public static let note = ClueKind(rawValue: "note")
}

/// Works with copies of notes. The notes themselves are never changed, because there is no way to.
public struct NotesThing: ThingModule {
    public init() {}

    public let contract = ThingContract(
        id: .notes, name: "Notes", symbol: "note.text", purpose: "Find what you wrote down, and bring it up when it matters.",
        summary: "Your notes, through a shortcut", sources: [.notes])

    public let features = [
        ThingFeature(id: .findNotes, name: "Find notes", symbol: "magnifyingglass", sources: [.notes], work: .search),
        ThingFeature(
            id: .toDos, name: "To-dos in notes", symbol: "checklist", sources: [.notes], work: .suggestions([.toDos]), importance: 1.2,
            subject: "to-dos in notes", joinsLinks: .all, phrases: #"\b(to-?dos?|checklists?)\b"#),
    ]

    public let tools = [ToolDefinition(id: .searchNotes, thing: .notes, source: .notes, effect: .read, parameters: ToolDefinition.search)]

    public static func resource(_ note: NoteCopy) -> (Resource, [IndexedChunk]) {
        (
            Resource(
                reference: ResourceReference(source: .notes, identifier: note.id), revision: note.revision, kind: .note, title: note.title,
                created: note.created ?? note.modified, modified: note.modified,
                details: note.created == nil ? ["origin": note.origin.rawValue, "undated": "true"] : ["origin": note.origin.rawValue]),
            Array(Chunker.split(note.text).prefix(200)))
    }

    private static let open = try! NSRegularExpression(
        pattern: #"^\s*(?:(?:[-*•]\s*)?\[\s?\]|[☐◻◯○]|(?:[-*•]\s*)?(?:to[- ]?do\s*:|(?:don[’']t forget(?: to)?|remember to)\b:?))\s*(\S.{2,})$"#, options: [.caseInsensitive, .anchorsMatchLines])

    /// Lines with an empty box in front of them, or that start with "To do".
    public static func toDos(in text: String) -> [String] {
        open.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { Range($0.range(at: 1), in: text).map { String(text[$0]).trimmingCharacters(in: .whitespaces) } }
    }

    static let daysBack = 45.0

    /// Notes with something open, if they were changed lately. An old list is often forgotten on purpose.
    public func suggestions(from context: SuggestionContext) async throws -> [Suggestion] {
        var found: [Suggestion] = []
        let notes = try await context.resources(.notes).filter { ($0.modified ?? .distantPast) > context.now.addingTimeInterval(-Self.daysBack * 86_400) }
        for note in notes.sorted(by: { ($0.modified ?? .distantPast) > ($1.modified ?? .distantPast) }).prefix(300) {
            try Task.checkCancellation()
            let open = Self.toDos(in: try await context.text(of: note, limit: 8_000))
            guard let first = open.first else { continue }
            found.append(Suggestion(
                // More to do in the same note is something new.
                key: "todos|\(note.reference.identifier)|\(open.count)", kind: .toDos, title: open.count == 1 ? "1 to-do in “\(note.title)”" : "\(open.count) to-dos in “\(note.title)”",
                reason: open.count == 1 ? "\(first)." : "\(first), and \(open.count - 1) more.", confidence: .likely, evidence: [note.reference]))
            if found.count == 5 { break }
        }
        return found
    }

    public func offers(from suggestions: [Suggestion], in context: OfferContext) -> [Offer] {
        suggestions.map { suggestion in
            Offer(
                id: suggestion.id.uuidString, thing: id, feature: .toDos, title: suggestion.title, detail: "\(contract.name), \(suggestion.reason.lowercasingFirst().dropLast())",
                reason: suggestion.reason, items: suggestion.evidence, suggestions: [suggestion], opens: .page)
        }
    }

    public func clues(from context: SuggestionContext) async throws -> [Clue]? {
        let start = context.now.addingTimeInterval(-Clue.daysBack * 86_400)
        var clues: [Clue] = []
        for note in try await context.resources(.notes).sorted(by: { ($0.modified ?? .distantPast) > ($1.modified ?? .distantPast) }).prefix(600) {
            try Task.checkCancellation()
            let details = try await context.details(of: note), isDated = note.details["undated"] == nil
            let isAhead = max(details.period?.end ?? .distantPast, details.due ?? .distantPast) > context.now
            // Without a date of its own, it counts by what is in it.
            guard isAhead || (isDated ? (note.modified ?? .distantPast) > start : !details.isEmpty || !details.names.isEmpty) else { continue }
            var clue = Clue(id: "note|\(note.reference.identifier)", thing: id, kind: .note, title: note.title, items: [note.reference], found: context.now)
            if isDated { clue.made = note.modified }
            // The user wrote it, but often about more than one thing.
            clue.confidence = .likely
            clue.add(details)
            clues.append(clue)
        }
        return clues
    }
}

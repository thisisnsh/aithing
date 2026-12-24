import Foundation

extension ClueKind {
    public static let document = ClueKind(rawValue: "document")
}

extension FilesThing {
    /// Files of the last months, and older ones about something that is still ahead.
    public func clues(from context: SuggestionContext) async throws -> [Clue]? {
        let start = context.now.addingTimeInterval(-Clue.daysBack * 86_400)
        let files = try await context.resources(.files).filter { $0.kind == .document }
            .sorted { ($0.modified ?? .distantPast) > ($1.modified ?? .distantPast) }
        var clues: [Clue] = []
        for file in files.prefix(600) {
            try Task.checkCancellation()
            let details = try await context.details(of: file)
            let isAhead = max(details.period?.end ?? .distantPast, details.due ?? .distantPast) > context.now
            guard isAhead || (file.modified ?? file.created ?? .distantPast) > start else { continue }
            var clue = Clue(
                id: "file|\(file.reference.account)|\(file.reference.identifier)", thing: id, kind: details.isReceipt ? .receipt : .document,
                title: URL(filePath: file.title).deletingPathExtension().lastPathComponent, items: [file.reference], found: context.now)
            clue.made = file.modified ?? file.created
            clue.add(details)
            clues.append(clue)
        }
        return clues
    }

    /// A folder for files that belong together and are in different places.
    public func additions(to group: LinkedGroup, in context: SuggestionContext) async throws -> [CustomThing.Change] {
        guard await context.canRead(.files) else { return [] }
        let files = group.items.filter { $0.source == .files }
        let places = Set(files.map { FileMoves.directory(of: $0.identifier) }), name = Organizer.sanitizedFileName(group.name ?? group.plainName)
        // One approval covers one folder that the user added. Files that share a subfolder are fine there.
        guard files.count > 1, Set(files.map(\.account)).count == 1, places.count > 1 || places == [""], !name.isEmpty else { return [] }
        let moving = files.filter { FileMoves.directory(of: $0.identifier) != name }
        return [.init(title: "Put \(moving.count == 1 ? "1 file" : "\(moving.count) files") in “\(name)”", detail: "a folder for what belongs together", draft: .move(moving, together: name))]
    }
}

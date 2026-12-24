import Foundation

extension Organizer {
    public static func duplicateFiles(_ files: [Resource]) -> [Suggestion] {
        exactGroups(files).map { group in
            Suggestion(
                key: key("duplicate-files", group.map(\.reference)), kind: .duplicateFiles,
                title: "\(group.count) copies of “\(group[0].title)”",
                reason: "The contents are identical. AI Thing doesn’t delete files, so remove extras in Files.",
                confidence: .certain, evidence: group.map(\.reference))
        }
    }

    /// Names a file from its first line when the current name says nothing.
    public static func fileName(for file: Resource, text: String) -> Suggestion? {
        let url = URL(filePath: file.title)
        let stem = url.deletingPathExtension().lastPathComponent
        guard isUninformative(stem) else { return nil }
        let line = text.split(whereSeparator: \.isNewline).lazy
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .first { $0.count >= 6 && $0.filter(\.isLetter).count * 2 > $0.count }
        guard let line else { return nil }
        let name = sanitizedFileName(line) + (url.pathExtension.isEmpty ? "" : ".\(url.pathExtension)")
        guard name != file.title else { return nil }
        return Suggestion(
            key: "file-name|\(file.reference.account)|\(file.reference.identifier)", kind: .fileName,
            title: "Rename “\(file.title)”", reason: "The new name, “\(name)”, comes from its first line.",
            confidence: .possible, evidence: [file.reference], action: .rename(file.reference, to: name))
    }

    static func isUninformative(_ stem: String) -> Bool {
        let pattern = /(?i)^(img|image|scan|scanned|document|doc|untitled|download|file|new document|export|output)?[\s_\-.()]*[0-9\s_\-.()]*$/
        let hash = /(?i)^[0-9a-f]{8}(-?[0-9a-f]{4}){3}-?[0-9a-f]{12}$|^[0-9a-f]{24,}$/
        return stem.wholeMatch(of: pattern) != nil || stem.wholeMatch(of: hash) != nil
    }

    /// Safe as a single path component on any file provider.
    public static func sanitizedFileName(_ text: String) -> String {
        let cleaned = text.components(separatedBy: CharacterSet(charactersIn: "/\\:*?\"<>|").union(.controlCharacters))
            .joined(separator: " ")
            .split(separator: " ").joined(separator: " ")
        var name = String(cleaned.prefix(60)).trimmingCharacters(in: .whitespaces)
        while name.hasPrefix(".") { name.removeFirst() }
        return name.isEmpty ? "Document" : name
    }
}

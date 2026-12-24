import Foundation

extension Organizer {
    /// Files lying next to each other that share a word in their names, or are about the
    /// same thing, and could go into a folder of their own.
    public static func fileGroups(
        _ files: [Resource], vectors: [ResourceReference: [Float]] = [:], minimum: Int = 3
    ) -> [Suggestion] {
        struct Place: Hashable { let account, directory: String }
        let places = Dictionary(grouping: files) {
            Place(account: $0.reference.account, directory: FileMoves.directory(of: $0.reference.identifier))
        }
        let folders = Dictionary(grouping: files, by: \.reference.account).mapValues { files in
            files.reduce(into: Set<String>()) { found, file in
                var path = FileMoves.directory(of: file.reference.identifier)
                while !path.isEmpty {
                    found.insert(path)
                    path = FileMoves.directory(of: path)
                }
            }
        }
        var found: [Suggestion] = []
        for (place, files) in places.sorted(by: { ($0.key.account, $0.key.directory) < ($1.key.account, $1.key.directory) }) {
            // A folder that is mostly about one thing is already sorted.
            guard files.count >= minimum + 2 else { continue }
            var left = files.sorted { $0.title < $1.title }
            func suggest(_ group: [Resource], _ word: String, _ why: String, _ confidence: Confidence) {
                let existing = folders[place.account]?.first {
                    FileMoves.directory(of: $0) == place.directory
                        && $0.split(separator: "/").last.map { singular($0.lowercased()) == singular(word) } == true
                }
                let name = existing?.split(separator: "/").last.map(String.init) ?? word.prefix(1).uppercased() + word.dropFirst()
                let directory = place.directory.isEmpty ? name : "\(place.directory)/\(name)"
                let references = group.map(\.reference)
                found.append(Suggestion(
                    key: "file-group|\(place.account)|\(directory)|\(existing == nil ? "new" : String(group.count))", kind: .fileGroup,
                    title: "Put \(group.count) files in “\(name)”",
                    reason: why + (existing == nil ? "" : " That folder already exists."), confidence: confidence,
                    evidence: references, action: .move(references, together: directory)))
                left.removeAll { file in group.contains { $0.id == file.id } }
            }

            // The word most of them share goes first. It must not be in nearly all names.
            while true {
                var byWord: [String: [Resource]] = [:]
                for file in left { for word in Set(words(in: file.title)) { byWord[word, default: []].append(file) } }
                let limit = max(minimum, files.count * 7 / 10)
                guard let best = byWord.filter({ $0.value.count >= minimum && $0.value.count <= limit })
                    .max(by: { ($0.value.count, $0.key.count, $1.key) < ($1.value.count, $1.key.count, $0.key) }) else { break }
                suggest(best.value, best.key, "They have “\(best.key)” in their names.", .likely)
            }

            let read = left.filter { vectors[$0.reference] != nil }
            for group in clusters(read.map { vectors[$0.reference]! }, threshold: 0.82, minimum: minimum + 1).prefix(2)
            where group.count <= max(minimum + 1, files.count * 7 / 10) {
                suggest(group.map { read[$0] }, "Related Documents", "Their contents are about the same thing. Give the folder a name that fits.", .possible)
            }
        }
        return found
    }

    /// Words that say something about what a file is.
    static func words(in name: String) -> [String] {
        let stem = URL(filePath: name).deletingPathExtension().lastPathComponent
        // "TaxReturn2024" is three words.
        let spaced = stem.replacingOccurrences(of: "([a-z])([A-Z])", with: "$1 $2", options: .regularExpression)
        return spaced.lowercased().components(separatedBy: CharacterSet.letters.inverted)
            .filter { $0.count >= 4 && !vague.contains($0) }.map(singular)
    }

    private static let vague: Set<String> = [
        "copy", "final", "draft", "version", "scan", "scanned", "document", "documents", "file", "files", "image", "photo", "screenshot",
        "untitled", "download", "downloads", "export", "output", "with", "from", "this", "that", "your", "page", "pages", "part",
        "january", "february", "march", "april", "june", "july", "august", "september", "october", "november", "december", "sept",
        "signed", "updated", "revised", "notes",
    ]

    private static func singular(_ word: String) -> String {
        word.count > 4 && word.hasSuffix("s") && !word.hasSuffix("ss") ? String(word.dropLast()) : word
    }
}

/// Moving several files with one approval: where each goes, and an honest account of
/// what happened when only some could be moved.
public struct FileMoves: Equatable, Sendable {
    public struct Move: Equatable, Sendable {
        public let from: String
        public let to: String
    }

    public enum Problem: Error, Equatable, LocalizedError {
        case nothingToMove
        case sameNameAsNow
        case sameName(String)

        public var errorDescription: String? {
            switch self {
            case .nothingToMove: "That’s where it is now."
            case .sameNameAsNow: "That’s its name now."
            case .sameName(let name): "Two of the files are named “\(name)”."
            }
        }
    }

    public let moves: [Move]
    public private(set) var moved: [Move] = []
    public private(set) var failures: [(name: String, reason: String)] = []

    public init(_ paths: [String], to directory: String) throws(Problem) {
        moves = paths.map { Move(from: $0, to: Self.path(directory, Self.name(of: $0))) }.filter { $0.from != $0.to }
        guard !moves.isEmpty else { throw .nothingToMove }
        var seen: Set<String> = []
        for move in moves where !seen.insert(move.to.lowercased()).inserted { throw .sameName(Self.name(of: move.to)) }
    }

    public mutating func record(_ move: Move, _ error: (any Error)?) {
        if let error { failures.append((Self.name(of: move.from), error.localizedDescription)) } else { moved.append(move) }
    }

    /// Every move, one per line, for the approval.
    public func effect(in folder: String) -> String {
        "Move \(moves.count == 1 ? "1 file" : "\(moves.count) files") in “\(folder)”:\n"
            + moves.map { "• \($0.from) → \($0.to)" }.joined(separator: "\n")
    }

    public var message: String {
        let count = moved.count == 1 ? "1 file" : "\(moved.count) files"
        guard !failures.isEmpty else { return "Moved \(count)." }
        return (moved.isEmpty ? "No file was moved." : "Moved \(count) of \(moves.count).")
            + "\n" + failures.map { "“\($0.name)”: \($0.reason)" }.joined(separator: "\n")
    }

    public var outcome: ActivityEntry.Outcome { failures.isEmpty ? .succeeded : moved.isEmpty ? .failed : .partial }

    public static func == (a: FileMoves, b: FileMoves) -> Bool {
        a.moves == b.moves && a.moved == b.moved && a.failures.map(\.name) == b.failures.map(\.name)
    }

    public static func directory(of path: String) -> String { path.split(separator: "/").dropLast().joined(separator: "/") }
    static func name(of path: String) -> String { path.split(separator: "/").last.map(String.init) ?? path }
    static func path(_ directory: String, _ name: String) -> String { directory.isEmpty ? name : "\(directory)/\(name)" }
}

import Foundation

extension FeatureID {
    public static let findFiles = FeatureID(rawValue: "files.find")
    public static let duplicateFiles = FeatureID(rawValue: "files.duplicates")
    public static let fileNames = FeatureID(rawValue: "files.names")
    public static let fileFolders = FeatureID(rawValue: "files.folders")
}

extension SuggestionKind {
    public static let duplicateFiles = SuggestionKind(rawValue: "duplicateFiles")
    public static let fileName = SuggestionKind(rawValue: "fileName")
    public static let fileGroup = SuggestionKind(rawValue: "fileGroup")
}

public struct FilesThing: ThingModule {
    public init() {}

    public let contract = ThingContract(
        id: .files, name: "Files", symbol: "folder", purpose: "Search and organize documents in folders you choose, and search Google Drive.",
        summary: "Folders you choose", sources: [.files, .googleDrive])

    /// Drive can only be searched. The rest needs a folder on the iPhone.
    public let features = [
        ThingFeature(id: .findFiles, name: "Find files", symbol: "magnifyingglass", sources: [.files, .googleDrive], work: .search),
        ThingFeature(
            id: .duplicateFiles, name: "Identical files", symbol: "doc.on.doc", sources: [.files], work: .suggestions([.duplicateFiles]),
            phrases: #"\b(duplicate|identical)\b.{0,30}\b(file|document|pdf)s?\b|\b(file|document|pdf)s?\b.{0,30}\b(duplicates?|copies)\b"#),
        ThingFeature(
            id: .fileNames, name: "Better names", symbol: "pencil", sources: [.files], work: .suggestions([.fileName]),
            subject: "clearer file names"),
        ThingFeature(
            id: .fileFolders, name: "Folders for related files", symbol: "folder.badge.plus", sources: [.files],
            work: .suggestions([.fileGroup])),
    ]

    /// None of these deletes a file.
    public let tools = [
        ToolDefinition(id: .searchFiles, thing: .files, source: .files, effect: .read, parameters: ToolDefinition.search),
        ToolDefinition(id: .searchDrive, thing: .files, source: .googleDrive, effect: .read, parameters: ToolDefinition.search),
        ToolDefinition(id: .renameFile, thing: .files, source: .files, effect: .modify,
                       parameters: ["folder": .init(.string), "file": .init(.string), "name": .init(.string)], approval: "Rename"),
        ToolDefinition(id: .moveFile, thing: .files, source: .files, effect: .modify,
                       parameters: ["folder": .init(.string), "file": .init(.string), "directory": .init(.string)], approval: "Move"),
        ToolDefinition(id: .moveFiles, thing: .files, source: .files, effect: .modify,
                       parameters: ["folder": .init(.string), "files": .init(.strings), "directory": .init(.string)],
                       approval: ApprovalLabel { $0 == 1 ? "Move 1 File" : "Move \($0) Files" }),
    ]

    public func suggestions(from context: SuggestionContext) async throws -> [Suggestion] {
        let files = try await context.resources(.files)
        guard !files.isEmpty else { return [] }
        var names: [Suggestion] = []
        // Any text shows whether the name could be better, before the real one is read.
        for file in files where file.kind == .document && Organizer.fileName(for: file, text: "Example text") != nil {
            if let better = Organizer.fileName(for: file, text: try await context.text(of: file, limit: 1_000)) { names.append(better) }
        }
        return Organizer.duplicateFiles(files) + Organizer.fileGroups(files, vectors: try await context.vectors(.files)) + names
    }

    public let changes = [
        ThingChange(
            id: .renameFile, name: "Rename files", tool: .renameFile, source: .files,
            rule: { _ in
                "Give files a clearer name, one change for each file. \"name\" is the new name and \"items\" the number of the file. "
                    + CustomThing.Proposal.renameFile.example(#""name":"Phone Bill May","items":[1]"#)
            },
            draft: { idea, material in
                let files = files(idea, material)
                guard files.count == 1, let file = files.first else { return nil }
                let type = URL(filePath: file.title).pathExtension
                var stem = Organizer.sanitizedFileName(idea.name)
                if !type.isEmpty, stem.lowercased().hasSuffix(".\(type.lowercased())") { stem = String(stem.dropLast(type.count + 1)) }
                let new = type.isEmpty ? stem : "\(stem).\(type)"
                guard !stem.isEmpty, new != file.title else { return nil }
                return .init(title: "Rename “\(file.title)” to “\(new)”", draft: .rename(file.reference, to: new))
            },
            isAskedFor: { ThingChange.matches(#"\brenam\w*|\b(clear|better|good|useful|new)(er)? (file ?)?names?\b"#, $0) }),
        ThingChange(
            id: .moveFile, name: "Move files to a folder", tool: .moveFiles, source: .files,
            rule: { _ in
                "Move files that belong together into a folder. \"name\" is the folder and \"items\" the numbers of the files. "
                    + CustomThing.Proposal.moveFile.example(#""name":"Bills","items":[1,3]"#)
            },
            draft: { idea, material in
                let files = files(idea, material)
                let directory = idea.name.split(separator: "/").prefix(3).map { Organizer.sanitizedFileName(String($0)) }.joined(separator: "/")
                guard let account = files.first?.reference.account, !directory.isEmpty else { return nil }
                // One approval covers one folder that the user added.
                let moving = files.map(\.reference).filter { $0.account == account && FileMoves.directory(of: $0.identifier) != directory }
                guard !moving.isEmpty else { return nil }
                return .init(
                    title: "Move \(moving.count == 1 ? "“\(files[0].title)”" : "\(moving.count) files") to “\(directory)”",
                    draft: .move(moving, together: directory))
            },
            isAskedFor: { ThingChange.matches(#"\b(move|sort|put|organi[sz]e|file) .*\bfolders?\b"#, $0) }),
    ]

    private static func files(_ idea: ThingChange.Idea, _ material: ThingChange.Material) -> [Resource] {
        material.items(idea).filter { $0.reference.source == .files }
    }
}

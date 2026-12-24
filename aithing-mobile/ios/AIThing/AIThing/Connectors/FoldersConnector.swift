import AIThingCore
import Foundation

/// Folders the user picked.
struct FoldersConnector: Connector {
    let source = SourceKind.files
    let folders: @MainActor () -> [FolderAccess.Entry]

    /// There is no system permission: it follows from whether each folder still opens.
    func authorization() -> SourceAuthorization {
        let folders = folders()
        return .folders(reachable: folders.count(where: \.isReachable), total: folders.count)
    }

    /// Access comes from picking a folder, so there is nothing to ask for.
    func request() async -> SourceAuthorization { authorization() }

    func read(_ pass: ReadingPass) async throws -> Bool {
        var didChange = false
        for folder in folders().filter(\.isReachable).map(\.folder) {
            do {
                try await FileSource.withAccess(folder) { root in
                    let current = await Task.detached { FileSource.revisions(in: root) }.value
                    let didChangeHere = try await IndexPass.run(
                        pass.library, source: .files, account: folder.id.uuidString, current: current,
                        order: { $0.sorted { current[$0]! > current[$1]! } },
                        checkpoint: pass.checkpoint, progress: pass.progress,
                        read: { path in
                            await FileSource.analyze(path, revision: current[path]!, folder: folder, root: root)
                        })
                    didChange = didChange || didChangeHere
                }
            } catch let problem as FileSource.Problem {
                // One missing folder shouldn't stop the others. What was learned from it
                // stays out of reach until it is back, or is removed with the folder.
                pass.problem("“\(folder.name)”: \(problem.localizedDescription)")
            }
        }
        return didChange
    }

    func unreadable(_ library: Library) async throws -> Int {
        try await library.resources(SearchFilter(sources: [.files])).count { $0.details["problem"] != nil }
    }

    /// Folders inside the one the user added, which also comes first.
    func places(for item: ResourceReference) async -> [String] {
        guard let folder = folders().first(where: { $0.id.uuidString == item.account })?.folder else { return [] }
        return (try? await FileSource.withAccess(folder) { root in await Task.detached { FileSource.directories(in: root) }.value }) ?? []
    }

    // MARK: Changing

    func describe(_ draft: ActionDraft) async throws -> ChangeDescription {
        let arguments = draft.call.arguments, folder = try folder(arguments)
        let effect: String, revision: String
        switch draft.call.tool {
        case .renameFile, .moveFile:
            let path = arguments.string("file"), destination = try destination(draft.call)
            guard destination != path else { throw draft.call.tool == .renameFile ? FileMoves.Problem.sameNameAsNow : .nothingToMove }
            revision = try await FileSource.withAccess(folder) { root in
                let url = try FileSource.file(path, in: root)
                _ = try FileSource.file(destination, in: root)
                guard let revision = FileSource.revision(url) else { throw FileSource.Problem.missing(url.lastPathComponent) }
                return revision
            }
            let name = URL(filePath: path).lastPathComponent
            effect = draft.call.tool == .renameFile
                ? "Rename “\(name)” to “\(URL(filePath: destination).lastPathComponent)” in “\(folder.name)”."
                : "Move “\(name)” to “\(([folder.name] + arguments.string("directory").split(separator: "/").map(String.init)).joined(separator: "/"))”."
        case .moveFiles:
            let moves = try moves(arguments)
            revision = try await FileSource.withAccess(folder) { root in
                try moves.moves.map { move in
                    let url = try FileSource.file(move.from, in: root), destination = try FileSource.file(move.to, in: root)
                    guard let revision = FileSource.revision(url) else { throw FileSource.Problem.missing(url.lastPathComponent) }
                    guard !FileManager.default.fileExists(atPath: destination.path(percentEncoded: false)) else {
                        throw FileSource.Problem.alreadyExists(destination.lastPathComponent)
                    }
                    return revision
                }.joined(separator: ",")
            }
            effect = moves.effect(in: folder.name)
        default: throw ActionRefusal.invalid(.unknownTool(draft.call.tool))
        }
        return ChangeDescription(call: draft.call, targets: draft.targets.map(\.identifier), effect: effect, revision: revision)
    }

    func perform(_ proposal: ActionProposal, _ library: Library) async throws -> ActionRunner.Outcome {
        let arguments = proposal.call.arguments, folder = try folder(arguments)
        func reference(_ path: String) -> ResourceReference {
            ResourceReference(source: .files, account: folder.id.uuidString, identifier: path)
        }
        switch proposal.call.tool {
        case .renameFile, .moveFile:
            let path = arguments.string("file"), destination = try destination(proposal.call)
            try await FileSource.withAccess(folder) { root in
                try FileSource.move(try FileSource.file(path, in: root), to: try FileSource.file(destination, in: root))
            }
            try await library.remove([reference(path)])
            let isRename = proposal.call.tool == .renameFile
            return .init(
                message: isRename
                    ? "Renamed to “\(URL(filePath: destination).lastPathComponent)”." : "Moved “\(URL(filePath: path).lastPathComponent)”.",
                outcome: .succeeded,
                undo: isRename
                    ? .rename(reference(destination), to: URL(filePath: path).lastPathComponent)
                    : .move(reference(destination), to: FileMoves.directory(of: path)))
        case .moveFiles:
            var moves = try moves(arguments)
            try await FileSource.withAccess(folder) { root in
                for move in moves.moves {
                    do {
                        try FileSource.move(try FileSource.file(move.from, in: root), to: try FileSource.file(move.to, in: root))
                        moves.record(move, nil)
                    } catch { moves.record(move, error) }
                }
            }
            try await library.remove(moves.moved.map { reference($0.from) })
            // One undo can bring files back to one folder only.
            let origins = Set(moves.moved.map { FileMoves.directory(of: $0.from) })
            return .init(
                message: moves.message, outcome: moves.outcome,
                undo: origins.count == 1 ? .move(moves.moved.map { reference($0.to) }, together: origins.first!) : nil)
        default: throw ActionRefusal.invalid(.unknownTool(proposal.call.tool))
        }
    }

    private func folder(_ arguments: [String: ArgumentValue]) throws -> AuthorizedFolder {
        guard let folder = folders().first(where: { $0.id.uuidString == arguments.string("folder") })?.folder else {
            throw FileSource.Problem.folderUnavailable
        }
        return folder
    }

    private func directory(_ arguments: [String: ArgumentValue]) throws -> [String] {
        let parts = arguments.string("directory").split(separator: "/").map(String.init)
        guard !parts.contains(where: { $0.hasPrefix(".") }) else { throw FileSource.Problem.outsideFolder }
        return parts
    }

    private func moves(_ arguments: [String: ArgumentValue]) throws -> FileMoves {
        try FileMoves(arguments.strings("files"), to: try directory(arguments).joined(separator: "/"))
    }

    private func destination(_ call: ToolCall) throws -> String {
        let path = call.arguments.string("file")
        if call.tool == .renameFile {
            let name = call.arguments.string("name")
            guard !name.isEmpty, !name.contains("/"), !name.hasPrefix(".") else { throw FileSource.Problem.outsideFolder }
            let directory = FileMoves.directory(of: path)
            return directory.isEmpty ? name : "\(directory)/\(name)"
        }
        return (try directory(call.arguments) + [URL(filePath: path).lastPathComponent]).joined(separator: "/")
    }
}

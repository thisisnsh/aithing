import AIThingCore
import CoreGraphics
import Foundation
import PDFKit
import UIKit

/// Reads and renames documents inside folders the user added.
enum FileSource {
    enum Problem: Error, LocalizedError {
        case folderUnavailable, outsideFolder, alreadyExists(String), missing(String)

        var errorDescription: String? {
            switch self {
            case .folderUnavailable: "The folder can’t be opened. Add it again in Intelligence."
            case .outsideFolder: "That location is outside the folder you added."
            case .alreadyExists(let name): "“\(name)” already exists there."
            case .missing(let name): "“\(name)” has moved or been deleted."
            }
        }
    }

    static let supported: Set<String> = ["pdf", "txt", "md", "markdown", "csv", "json", "rtf", "docx"]
    static let maximumSize = 100_000_000
    static let maximumFiles = 20_000

    /// Runs work while the folder's access is open.
    nonisolated(nonsending) static func withAccess<T>(
        _ folder: AuthorizedFolder, _ body: nonisolated(nonsending) (URL) async throws -> T
    ) async throws -> T {
        guard let url = FolderAccess.resolve([folder]).first?.url else { throw Problem.folderUnavailable }
        let isScoped = url.startAccessingSecurityScopedResource()
        defer { if isScoped { url.stopAccessingSecurityScopedResource() } }
        return try await body(url)
    }

    /// Resolves a path and refuses anything that leads out of the folder, including
    /// through a symbolic link.
    static func file(_ path: String, in folder: URL) throws -> URL {
        let root = folder.resolvingSymlinksInPath().standardizedFileURL.path(percentEncoded: false)
        let url = folder.appending(path: path).resolvingSymlinksInPath().standardizedFileURL
        let prefix = root.hasSuffix("/") ? root : root + "/"
        guard url.path(percentEncoded: false).hasPrefix(prefix) else { throw Problem.outsideFolder }
        return url
    }

    static func revisions(in folder: URL) -> [String: String] {
        let keys: [URLResourceKey] = [.isRegularFileKey, .contentModificationDateKey, .fileSizeKey]
        guard let files = FileManager.default.enumerator(
            at: folder, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles, .skipsPackageDescendants])
        else { return [:] }
        let root = folder.standardizedFileURL.pathComponents.count
        var found: [String: String] = [:]
        while found.count < maximumFiles, let url = files.nextObject() as? URL {
            guard let values = try? url.resourceValues(forKeys: Set(keys)), values.isRegularFile == true else { continue }
            let path = url.standardizedFileURL.pathComponents.dropFirst(root).joined(separator: "/")
            found[path] = "\(Int(values.contentModificationDate?.timeIntervalSince1970 ?? 0))-\(values.fileSize ?? 0)"
        }
        return found
    }

    static func revision(_ url: URL) -> String? {
        guard let values = try? url.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey]) else { return nil }
        return "\(Int(values.contentModificationDate?.timeIntervalSince1970 ?? 0))-\(values.fileSize ?? 0)"
    }

    static func analyze(_ path: String, revision: String, folder: AuthorizedFolder, root: URL) async -> (Resource, [IndexedChunk]) {
        let url = root.appending(path: path)
        let values = try? url.resourceValues(forKeys: [
            .creationDateKey, .contentModificationDateKey, .fileSizeKey, .ubiquitousItemDownloadingStatusKey])
        var details = ["path": path, "folder": folder.name]
        var text = "", hash: String?
        // Reading would make iCloud download it, so it is indexed by name (FI-03).
        let isInCloud = values?.ubiquitousItemDownloadingStatus.map { $0 != .current } ?? false
        if isInCloud {
            details["cloudOnly"] = "true"
        } else {
            do {
                text = try await self.text(of: url, size: values?.fileSize ?? 0)
            } catch {
                details["problem"] = error.localizedDescription
            }
            if (values?.fileSize ?? 0) > 0, (values?.fileSize ?? 0) <= maximumSize { hash = try? ModelFiles.sha256(of: url) }
        }
        return (
            Resource(
                reference: ResourceReference(source: .files, account: folder.id.uuidString, identifier: path),
                revision: revision, kind: .document, title: url.lastPathComponent,
                created: values?.creationDate, modified: values?.contentModificationDate,
                contentHash: hash, details: details),
            Array(Chunker.split(String(text.prefix(400_000))).prefix(400)))
    }

    static func directories(in folder: URL) -> [String] {
        guard let found = FileManager.default.enumerator(
            at: folder, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles, .skipsPackageDescendants])
        else { return [""] }
        let root = folder.standardizedFileURL.pathComponents.count
        var directories = [""]
        while directories.count < 500, let url = found.nextObject() as? URL {
            guard (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true else { continue }
            directories.append(url.standardizedFileURL.pathComponents.dropFirst(root).joined(separator: "/"))
        }
        return directories.sorted()
    }

    static func text(of url: URL) async throws -> String {
        try await text(of: url, size: (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0)
    }

    private static func text(of url: URL, size: Int) async throws -> String {
        let type = url.pathExtension.lowercased()
        guard supported.contains(type) else { throw ExtractionError.unsupported(type) }
        guard size <= maximumSize else { throw ExtractionError.tooLarge }
        switch type {
        case "pdf": return try await pdfText(url)
        case "docx": return try WordDocument.text(from: Data(contentsOf: url))
        case "rtf":
            return try NSAttributedString(
                url: url, options: [.documentType: NSAttributedString.DocumentType.rtf], documentAttributes: nil).string
        default:
            let data = try Data(contentsOf: url)
            guard let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .utf16) else {
                throw ExtractionError.unreadable
            }
            return text
        }
    }

    private static func pdfText(_ url: URL) async throws -> String {
        guard let document = PDFDocument(url: url), !document.isLocked else { throw ExtractionError.unreadable }
        var pages: [String] = []
        var scanned = 0
        for index in 0..<min(document.pageCount, 300) {
            try Task.checkCancellation()
            guard let page = document.page(at: index) else { continue }
            var text = page.string ?? ""
            // A page with almost no text is probably a scan. Recognition is slow, so
            // only the first pages of a long scan are read.
            if text.filter({ !$0.isWhitespace }).count < 20, scanned < 25 {
                scanned += 1
                if let image = page.thumbnail(of: CGSize(width: 1_600, height: 1_600), for: .mediaBox).cgImage {
                    text = await ImageAnalysis.text(in: image, isAccurate: true)
                }
            }
            pages.append(text)
        }
        return pages.joined(separator: "\n\n")
    }

    /// Moves or renames through a file coordinator, so the file's own provider and
    /// other apps see the change. Never replaces an existing file (FI-11).
    static func move(_ source: URL, to destination: URL) throws {
        guard FileManager.default.fileExists(atPath: source.path(percentEncoded: false)) else {
            throw Problem.missing(source.lastPathComponent)
        }
        // A change of capitalization alone looks like a collision but isn't one.
        let isSameFile = source.path(percentEncoded: false).lowercased() == destination.path(percentEncoded: false).lowercased()
        guard isSameFile || !FileManager.default.fileExists(atPath: destination.path(percentEncoded: false)) else {
            throw Problem.alreadyExists(destination.lastPathComponent)
        }
        var coordinatorError: NSError?
        var result: Result<Void, any Error> = .failure(CocoaError(.fileWriteUnknown))
        let coordinator = NSFileCoordinator()
        coordinator.coordinate(
            writingItemAt: source, options: .forMoving, writingItemAt: destination, options: [], error: &coordinatorError
        ) { from, to in
            result = Result {
                try FileManager.default.createDirectory(at: to.deletingLastPathComponent(), withIntermediateDirectories: true)
                try FileManager.default.moveItem(at: from, to: to)
                coordinator.item(at: from, didMoveTo: to)
            }
        }
        if let coordinatorError { throw coordinatorError }
        try result.get()
    }
}

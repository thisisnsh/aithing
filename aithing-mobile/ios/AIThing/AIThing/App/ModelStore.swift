import AIThingCore
import AIThingRuntime
import Foundation
import Observation

/// Installed models, downloads and imports.
@MainActor @Observable
final class ModelStore {
    struct Installed: Identifiable, Hashable, Codable {
        let id: ModelID
        let name: String
        let capabilities: Set<ModelCapability>
        let size: Int
        let isImported: Bool

        var descriptor: ModelDescriptor {
            // The catalog may have learned more about a model since it was installed.
            ModelDescriptor(
                id: id, name: name, environment: .onDevice,
                capabilities: CatalogModel.all.first { $0.id == id }?.capabilities ?? capabilities, isAvailable: true)
        }
    }

    enum Download: Equatable {
        case running(Double)
        case paused(Double)
        case checking
        case failed(String)
    }

    private(set) var installed: [Installed] = []
    private(set) var downloads: [ModelID: Download] = [:]
    let runtime: ModelRuntime
    /// Called when a model becomes usable.
    @ObservationIgnored var onInstalled: (@MainActor () -> Void)?
    private let root: URL
    private let transfers: ModelTransfers

    init(directory: URL, runtime: ModelRuntime) {
        root = directory
        self.runtime = runtime
        transfers = ModelTransfers(staging: directory.appending(path: "Incoming"))
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        var folder = root
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? folder.setResourceValues(values)
        refresh()
        transfers.onChange = { [weak self] id in
            Task { @MainActor in await self?.update(id) }
        }
        Task { await restore() }
    }

    func directory(_ id: ModelID) -> URL { root.appending(path: id.rawValue) }

    var embedding: Installed? { installed.first { $0.id == CatalogModel.embedding.id } }
    var languages: [Installed] { installed.filter { $0.capabilities.contains(.textGeneration) } }

    private func refresh() {
        let folders = (try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []
        installed = folders.compactMap { folder in
            (try? Data(contentsOf: folder.appending(path: "installed.json")))
                .flatMap { try? JSONDecoder().decode(Installed.self, from: $0) }
        }.sorted { $0.name < $1.name }
    }

    // MARK: Downloading

    func download(_ model: CatalogModel) {
        let free = (try? URL.homeDirectory.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]))?
            .volumeAvailableCapacityForImportantUsage ?? 0
        guard free > Int64(model.downloadSize) + 500_000_000 else {
            downloads[model.id] = .failed("Not enough storage. Free up \(model.downloadSize.formatted(.byteCount(style: .file))) and try again.")
            return
        }
        downloads[model.id] = .running(0)
        Usage.log(.model(UsageWord(model.id), "started"))
        Task {
            await transfers.start(model)
            await update(model.id)
        }
    }

    func pause(_ id: ModelID) {
        guard let model = CatalogModel.all.first(where: { $0.id == id }) else { return }
        Task {
            await transfers.pause(id)
            Usage.log(.model(UsageWord(id), "paused"))
            downloads[id] = .paused(transfers.progress(of: model))
        }
    }

    func cancel(_ id: ModelID) {
        Task {
            await transfers.discard(id)
            downloads[id] = nil
        }
    }

    private func restore() async {
        for model in CatalogModel.all where !installed.contains(where: { $0.id == model.id }) {
            if await transfers.isActive(model.id) {
                downloads[model.id] = .running(transfers.progress(of: model))
            } else if transfers.hasPartial(model.id) {
                downloads[model.id] = .paused(transfers.progress(of: model))
            }
            if transfers.isComplete(model) { await finish(model) }
        }
    }

    private func update(_ id: ModelID) async {
        guard let model = CatalogModel.all.first(where: { $0.id == id }), downloads[id] != .checking,
              !installed.contains(where: { $0.id == id }) else { return }
        if case .paused = downloads[id] { return }
        if let problem = transfers.takeProblem(id) {
            await transfers.pause(id)
            downloads[id] = .failed(problem)
            Usage.log(.model(UsageWord(id), "failed"))
        } else if transfers.isComplete(model) {
            await finish(model)
        } else if downloads[id] != nil {
            downloads[id] = .running(transfers.progress(of: model))
        }
    }

    /// Checks every file against the catalog before the model can be used.
    private func finish(_ model: CatalogModel) async {
        guard downloads[model.id] != .checking else { return }
        downloads[model.id] = .checking
        let staged = transfers.folder(model.id)
        do {
            try await Task.detached(priority: .utility) {
                for file in model.files { try ModelFiles.verify(file, at: staged.appending(path: file.path)) }
            }.value
            try install(staged, Installed(
                id: model.id, name: model.name, capabilities: model.capabilities, size: model.downloadSize, isImported: false))
            downloads[model.id] = nil
        } catch {
            await transfers.discard(model.id)
            downloads[model.id] = .failed(error.localizedDescription)
            Usage.log(.model(UsageWord(model.id), "failed"))
            Usage.log(.problem("model_check", UsageWord(error)))
        }
    }

    private func install(_ folder: URL, _ record: Installed) throws {
        try JSONEncoder().encode(record).write(to: folder.appending(path: "installed.json"))
        let destination = directory(record.id)
        if FileManager.default.fileExists(atPath: destination.path(percentEncoded: false)) {
            try FileManager.default.removeItem(at: destination)
        }
        try FileManager.default.moveItem(at: folder, to: destination)
        refresh()
        Usage.log(.model(UsageWord(record.id), "installed"))
        onInstalled?()
    }

    // MARK: Importing and removing

    func importModel(from folder: URL) async throws {
        let staged = root.appending(path: "Incoming/import-\(UUID().uuidString)")
        let name = folder.lastPathComponent
        do {
            let (size, capabilities) = try await Task.detached {
                let isScoped = folder.startAccessingSecurityScopedResource()
                defer { if isScoped { folder.stopAccessingSecurityScopedResource() } }
                _ = try ModelFiles.validateImport(folder)
                try FileManager.default.createDirectory(at: staged.deletingLastPathComponent(), withIntermediateDirectories: true)
                try FileManager.default.copyItem(at: folder, to: staged)
                let size = try FileManager.default.contentsOfDirectory(at: staged, includingPropertiesForKeys: [.fileSizeKey])
                    .reduce(0) { $0 + ((try? $1.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0) }
                return (size, ModelFiles.capabilities(of: staged))
            }.value
            try install(staged, Installed(
                id: ModelID(rawValue: "imported-\(Organizer.sanitizedFileName(name))"), name: name,
                capabilities: capabilities, size: size, isImported: true))
        } catch {
            try? FileManager.default.removeItem(at: staged)
            throw error
        }
    }

    func remove(_ id: ModelID) async throws {
        await runtime.unload()
        try FileManager.default.removeItem(at: directory(id))
        Usage.log(.model(UsageWord(id), "removed"))
        refresh()
    }

    func removeAll() async {
        for id in downloads.keys { await transfers.discard(id) }
        downloads = [:]
        for model in installed { try? await remove(model.id) }
    }

    // MARK: Using

    func language(_ id: ModelID, _ priority: ModelRuntime.Priority = .interactive) -> LocalLanguageModel? {
        languages.first { $0.id == id }.map {
            LocalLanguageModel(descriptor: $0.descriptor, directory: directory(id), runtime: runtime, priority: priority)
        }
    }

    func embedder(_ priority: ModelRuntime.Priority = .interactive) -> LocalEmbedder? {
        guard ModelRuntime.isSupported, let embedding else { return nil }
        return LocalEmbedder(id: embedding.id, directory: directory(embedding.id), runtime: runtime, priority: priority)
    }
}

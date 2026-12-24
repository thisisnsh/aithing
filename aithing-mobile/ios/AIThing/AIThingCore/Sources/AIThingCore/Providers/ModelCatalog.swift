import CryptoKit
import Foundation

/// A downloadable model, pinned to one revision with a checksum for every file.
public struct CatalogModel: Identifiable, Hashable, Codable, Sendable {
    public struct File: Hashable, Codable, Sendable {
        public let path: String
        public let size: Int
        public let sha256: String
    }

    public let id: ModelID
    public let name: String
    public let maker: String
    public let license: String
    public let parameters: String
    public let quantization: String
    public let summary: String
    public let repository: String
    public let revision: String
    public let capabilities: Set<ModelCapability>
    public let roles: [ModelRole]
    /// Estimated memory while running, before measurement on a given iPhone.
    public let estimatedMemory: Int
    public let files: [File]

    public var downloadSize: Int { files.reduce(0) { $0 + $1.size } }

    public func url(for file: File) -> URL {
        URL(string: "https://huggingface.co/\(repository)/resolve/\(revision)")!.appending(path: file.path)
    }

    public static let all: [CatalogModel] = {
        let url = Bundle.module.url(forResource: "catalog", withExtension: "json")!
        return try! JSONDecoder().decode([CatalogModel].self, from: Data(contentsOf: url))
    }()

    public static let embedding = all.first { $0.roles.contains(.embedding) }!

    /// The largest language model that fits, or nil to suggest search only.
    public static func recommended(available: Int) -> CatalogModel? {
        all.filter { $0.roles.contains(.chat) && $0.estimatedMemory * 3 / 2 < available }
            // The biggest one is a choice for the user, not a default.
            .filter { $0.estimatedMemory < 3_000_000_000 }
            .max { $0.estimatedMemory < $1.estimatedMemory }
    }
}

public enum ModelFiles {
    public enum Problem: Error, Equatable, LocalizedError {
        case checksum(String)
        case unsupportedArchitecture(String)
        case missingFile(String)
        case unsafeFile(String)

        public var errorDescription: String? {
            switch self {
            case .checksum(let file): "“\(file)” was damaged in transit. Download the model again."
            case .unsupportedArchitecture(let type): "Models of type “\(type)” aren’t supported."
            case .missingFile(let file): "The model folder is missing “\(file)”."
            case .unsafeFile(let file): "The model folder contains “\(file)”, which isn’t allowed."
            }
        }
    }

    public static func sha256(of url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hash = SHA256()
        while let data = try handle.read(upToCount: 4 << 20), !data.isEmpty { hash.update(data: data) }
        return hash.finalize().map { String(format: "%02x", $0) }.joined()
    }

    public static func verify(_ file: CatalogModel.File, at url: URL) throws {
        guard try sha256(of: url) == file.sha256 else { throw Problem.checksum(file.path) }
    }

    /// Architectures the bundled runtime has been tried with.
    public static let importableTypes: Set<String> = ["qwen3_5", "qwen3_5_text", "gemma4", "gemma4_text"]
    static let allowedExtensions: Set<String> = ["json", "safetensors", "jinja", "txt", "model", "md", ""]

    /// Checks a folder the user wants to import. It has to be plain weights and
    /// configuration: scripts and pickled files are refused (MP-14).
    public static func validateImport(_ folder: URL) throws -> String {
        struct Config: Decodable { let model_type: String }
        let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        for file in files where !allowedExtensions.contains(file.pathExtension.lowercased()) {
            throw Problem.unsafeFile(file.lastPathComponent)
        }
        for name in ["config.json", "tokenizer.json"] where !files.contains(where: { $0.lastPathComponent == name }) {
            throw Problem.missingFile(name)
        }
        guard files.contains(where: { $0.pathExtension == "safetensors" }) else { throw Problem.missingFile("model.safetensors") }
        let config = try JSONDecoder().decode(
            Config.self, from: Data(contentsOf: folder.appending(path: "config.json")))
        guard importableTypes.contains(config.model_type) else { throw Problem.unsupportedArchitecture(config.model_type) }
        return config.model_type
    }

    /// What an imported model can do. Images only with the type that was tried with them.
    public static func capabilities(of folder: URL) -> Set<ModelCapability> {
        struct Config: Decodable {
            struct Vision: Decodable {}
            let model_type: String
            let vision_config: Vision?
        }
        let config = (try? Data(contentsOf: folder.appending(path: "config.json"))).flatMap { try? JSONDecoder().decode(Config.self, from: $0) }
        return config?.model_type == "qwen3_5" && config?.vision_config != nil ? [.textGeneration, .vision] : [.textGeneration]
    }
}

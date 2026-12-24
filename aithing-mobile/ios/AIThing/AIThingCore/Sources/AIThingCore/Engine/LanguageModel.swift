import Foundation

public struct PromptMessage: Hashable, Codable, Sendable {
    public enum Role: String, Codable, Sendable { case system, user, assistant }
    public let role: Role
    public let text: String
    /// JPEG data. Only for models that declare the vision capability.
    public let images: [Data]

    public init(_ role: Role, _ text: String, images: [Data] = []) {
        self.role = role
        self.text = text
        self.images = images
    }
}

public struct GenerationOptions: Sendable {
    public var maxTokens: Int
    public var temperature: Double
    /// Ignored unless the model declares the webSearch capability.
    public var usesWebSearch: Bool

    public init(maxTokens: Int = 800, temperature: Double = 0.3, usesWebSearch: Bool = false) {
        self.maxTokens = maxTokens
        self.temperature = temperature
        self.usesWebSearch = usesWebSearch
    }
}

/// A model that writes text, wherever it runs.
public protocol LanguageModel: Sendable {
    var descriptor: ModelDescriptor { get }
    func stream(_ messages: [PromptMessage], options: GenerationOptions) -> AsyncThrowingStream<String, any Error>
    /// Returns JSON meant to match the schema. Callers still validate it.
    func json(_ messages: [PromptMessage], schema: String, maxTokens: Int) async throws -> Data
}

extension LanguageModel {
    public func json(_ messages: [PromptMessage], schema: String, maxTokens: Int) async throws -> Data {
        var text = ""
        let request = messages + [PromptMessage(.user, "Reply with only JSON that matches this schema:\n\(schema)")]
        for try await part in stream(request, options: GenerationOptions(maxTokens: maxTokens, temperature: 0)) {
            text += part
        }
        guard let start = text.firstIndex(of: "{"), let end = text.lastIndex(of: "}"), start < end else {
            throw ProviderError.invalidResponse
        }
        return Data(text[start...end].utf8)
    }
}

/// Turns text and images into vectors that can be compared with each other.
public protocol Embedder: Sendable {
    var space: EmbeddingSpace { get }
    /// Weakest similarity worth showing, by source. Depends on the model.
    var minimumSimilarity: [SourceKind: Double] { get }
    func embed(query: String) async throws -> [Float]
    func embed(documents: [(title: String, text: String)]) async throws -> [[Float]]
    /// Takes encoded image data, such as JPEG.
    func embed(images: [Data]) async throws -> [[Float]]
}

public enum MemoryBudget {
    /// Whether a model can be loaded with room to spare for generation. `available`
    /// is what iOS says this process may still allocate, not the size of the RAM
    /// (PF-05).
    public static func canLoad(weights: Int, available: Int, reserve: Int = 600_000_000) -> Bool {
        available > weights + reserve
    }
}

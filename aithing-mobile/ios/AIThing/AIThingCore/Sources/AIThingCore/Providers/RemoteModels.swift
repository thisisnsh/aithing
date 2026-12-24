import Foundation

/// Ollama and other servers with an OpenAI-style chat API.
public struct CompatibleClient: Sendable {
    let provider: Provider
    let key: String?
    let transport: any HTTPTransport

    public init(provider: Provider, key: String?, transport: any HTTPTransport = SecureTransport()) {
        self.provider = provider
        self.key = key
        self.transport = transport
    }

    func request(_ path: String, body: Data? = nil) throws -> URLRequest {
        _ = try EndpointPolicy.check(provider.baseURL)
        // People paste addresses with and without the version.
        let base = provider.baseURL
        let root = base.pathComponents.contains("v1") ? base : base.appending(path: "v1")
        var request = URLRequest(url: root.appending(path: path), timeoutInterval: provider.timeout)
        if let key, !key.isEmpty { request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization") }
        if let body {
            request.httpMethod = "POST"
            request.httpBody = body
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        return request
    }

    /// Lists models. Only text generation is assumed, because the list doesn't say
    /// what each model can do (MP-06).
    public func models() async throws -> [Provider.RemoteModel] {
        struct List: Decodable {
            struct Item: Decodable { let id: String }
            let data: [Item]
        }
        let reply = try await transport.data(for: try request("models"))
        guard (200..<300).contains(reply.status) else { throw reply.error }
        guard let list = try? JSONDecoder().decode(List.self, from: reply.body) else { throw ProviderError.invalidResponse }
        return list.data.map { Provider.RemoteModel(id: $0.id) }.sorted { $0.id < $1.id }
    }
}

public struct CompatibleModel: LanguageModel {
    public let descriptor: ModelDescriptor
    let client: CompatibleClient
    let model: String

    public init(client: CompatibleClient, model: Provider.RemoteModel) {
        self.client = client
        self.model = model.id
        descriptor = client.provider.descriptor(model)
    }

    struct Request: Encodable {
        struct Message: Encodable {
            struct Part: Encodable {
                struct Image: Encodable { let url: String }
                let type: String
                var text: String?
                var image_url: Image?
            }
            let message: PromptMessage

            private enum CodingKeys: CodingKey { case role, content }

            func encode(to encoder: any Encoder) throws {
                var container = encoder.container(keyedBy: CodingKeys.self)
                try container.encode(message.role.rawValue, forKey: .role)
                // Many servers accept only plain text, so parts are used only for images.
                guard !message.images.isEmpty else { return try container.encode(message.text, forKey: .content) }
                try container.encode(
                    [Part(type: "text", text: message.text)]
                        + message.images.map { Part(type: "image_url", image_url: .init(url: $0.jpegURL)) },
                    forKey: .content)
            }
        }
        let model: String
        let messages: [Message]
        let stream = true
        let max_tokens: Int
        let temperature: Double
    }

    private struct Chunk: Decodable {
        struct Choice: Decodable {
            struct Delta: Decodable { let content: String? }
            let delta: Delta?
            let finish_reason: String?
        }
        struct Failure: Decodable { let message: String? }
        let choices: [Choice]?
        let error: Failure?
    }

    public func stream(_ messages: [PromptMessage], options: GenerationOptions) -> AsyncThrowingStream<String, any Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    let body = Request(
                        model: model, messages: messages.map(Request.Message.init),
                        max_tokens: options.maxTokens, temperature: options.temperature)
                    let (failure, lines) = try await client.transport.lines(
                        for: try client.request("chat/completions", body: JSONEncoder().encode(body)))
                    if let failure { throw failure.error }
                    var isFinished = false
                    for try await line in lines {
                        guard let payload = ServerEvents.payload(line) else { continue }
                        if payload == "[DONE]" { isFinished = true; break }
                        guard let chunk = try? JSONDecoder().decode(Chunk.self, from: Data(payload.utf8)) else {
                            throw ProviderError.invalidResponse
                        }
                        if let error = chunk.error { throw ProviderError.server(200, error.message.map { String($0.prefix(300)) }) }
                        if let text = chunk.choices?.first?.delta?.content, !text.isEmpty { continuation.yield(text) }
                        if chunk.choices?.first?.finish_reason != nil { isFinished = true }
                    }
                    try Task.checkCancellation()
                    guard isFinished else { throw ProviderError.interrupted }
                    continuation.finish()
                } catch { continuation.finish(throwing: error) }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}

extension Data {
    var jpegURL: String { "data:image/jpeg;base64,\(base64EncodedString())" }
}

enum ServerEvents {
    /// The value of a "data:" line. Other lines carry nothing these APIs need.
    static func payload(_ line: String) -> String? {
        guard line.hasPrefix("data:") else { return nil }
        return line.dropFirst(5).trimmingCharacters(in: .whitespaces)
    }
}

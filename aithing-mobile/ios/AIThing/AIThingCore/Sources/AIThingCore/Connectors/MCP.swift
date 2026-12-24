import Foundation

public enum MCPError: Error, Equatable, LocalizedError {
    /// The server's own explanation, shortened. Shown, but never logged.
    case refused(String)

    public var errorDescription: String? {
        switch self {
        case .refused(let message): message
        }
    }
}

/// Calls tools on a remote MCP server over Streamable HTTP. Made for servers that keep
/// no session, as Google's do. The tools to call are fixed in code: what the server
/// advertises is never given to a model.
actor MCPClient {
    private let endpoint: URL
    private let transport: any HTTPTransport
    /// Gives an access token. True asks for a new one, because the last was turned down.
    private let token: @Sendable (Bool) async throws -> String
    private var greeting: Task<String, any Error>?
    private var lastID = 0

    init(endpoint: URL, transport: any HTTPTransport, token: @escaping @Sendable (Bool) async throws -> String) {
        self.endpoint = endpoint
        self.transport = transport
        self.token = token
    }

    func call<Arguments: Encodable & Sendable, Reply: Decodable & Sendable>(
        _ tool: String, _ arguments: Arguments, as reply: Reply.Type = Reply.self
    ) async throws -> Reply {
        let version = try await greet()
        let result: Wire.ToolResult<Reply> = try await send("tools/call", Wire.ToolCall(name: tool, arguments: arguments), version: version)
        let text = result.content?.compactMap(\.text).joined() ?? ""
        if result.isError == true { throw MCPError.refused(Self.shortened(text)) }
        if let value = result.structuredContent { return value }
        guard let value = try? JSONDecoder().decode(Reply.self, from: Data(text.utf8)) else {
            throw ProviderError.invalidResponse
        }
        return value
    }

    /// Agrees on a protocol version once. A failure is tried again next time.
    private func greet() async throws -> String {
        if let greeting { return try await greeting.value }
        let task = Task { () throws -> String in
            struct Params: Encodable {
                struct Client: Encodable { let name = "AI Thing", version = "1" }
                let protocolVersion = "2025-06-18"
                let capabilities: [String: String] = [:]
                let clientInfo = Client()
            }
            struct Result: Decodable { let protocolVersion: String }
            let result: Result = try await send("initialize", Params(), version: nil)
            _ = try await transport.data(for: request(
                try JSONEncoder().encode(["jsonrpc": "2.0", "method": "notifications/initialized"]),
                version: result.protocolVersion, token: try await token(false)))
            return result.protocolVersion
        }
        greeting = task
        do { return try await task.value } catch {
            greeting = nil
            throw error
        }
    }

    private func send<Params: Encodable, Result: Decodable>(
        _ method: String, _ params: Params, version: String?
    ) async throws -> Result {
        lastID += 1
        let id = lastID
        let body = try JSONEncoder().encode(Wire.Call(id: id, method: method, params: params))
        var reply = try await transport.data(for: request(body, version: version, token: try await token(false)))
        if reply.status == 401 {
            reply = try await transport.data(for: request(body, version: version, token: try await token(true)))
        }
        if reply.status == 401 { throw ProviderError.unauthorized }
        let envelope = Self.messages(in: reply.body).lazy
            .compactMap { try? JSONDecoder().decode(Wire.Envelope<Result>.self, from: $0) }.first { $0.id == id }
        if let failure = envelope?.error { throw MCPError.refused(Self.shortened(failure.message)) }
        if let result = envelope?.result { return result }
        throw (200..<300).contains(reply.status) ? ProviderError.invalidResponse : reply.error
    }

    private func request(_ body: Data, version: String?, token: String) -> URLRequest {
        var request = URLRequest(url: endpoint, timeoutInterval: 20)
        request.httpMethod = "POST"
        request.httpBody = body
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json, text/event-stream", forHTTPHeaderField: "Accept")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        if let version { request.setValue(version, forHTTPHeaderField: "MCP-Protocol-Version") }
        return request
    }

    /// The reply is either one JSON object or a stream of events that hold them.
    static func messages(in body: Data) -> [Data] {
        if body.first == UInt8(ascii: "{") { return [body] }
        // A blank line ends an event, and an event can spread its data over many lines.
        return String(decoding: body, as: UTF8.self).split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
            .split(whereSeparator: \.isEmpty)
            .map { Data($0.compactMap { ServerEvents.payload(String($0)) }.joined(separator: "\n").utf8) }
    }

    private static func shortened(_ text: String) -> String {
        text.isEmpty ? "The server couldn’t do that." : String(text.prefix(300))
    }
}

/// The messages themselves: JSON-RPC 2.0, and inside it MCP's tool calls.
private enum Wire {
    struct Call<Params: Encodable>: Encodable {
        let jsonrpc = "2.0"
        let id: Int
        let method: String
        let params: Params
    }

    struct Envelope<Result: Decodable>: Decodable {
        struct Failure: Decodable { let message: String }
        let id: Int?
        let result: Result?
        let error: Failure?
    }

    struct ToolCall<Arguments: Encodable>: Encodable {
        let name: String
        let arguments: Arguments
    }

    struct ToolResult<Reply: Decodable>: Decodable {
        struct Content: Decodable { let text: String? }
        let structuredContent: Reply?
        let content: [Content]?
        let isError: Bool?
    }
}

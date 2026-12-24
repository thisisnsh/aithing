import CryptoKit
import Foundation
import Security

/// Sign in with ChatGPT and plan usage, for open-source and local apps. Follows
/// developers.openai.com/siwc/token-sharing-open-source, read December 23, 2026.
public enum ChatGPT {
    public static let providerID = "chatgpt"
    public static let appName = "AI Thing"
    public static let manageUsage = URL(string: "https://chatgpt.com/settings/usage")!
    static let api = URL(string: "https://api.openai.com/v1")!
    static let issuer = "https://auth.openai.com"
    static let authorizeURL = URL(string: "https://auth.openai.com/api/accounts/authorize")!
    static let tokenURL = URL(string: "https://auth.openai.com/api/accounts/oauth/token")!
    static let keysURL = URL(string: "https://auth.openai.com/.well-known/jwks.json")!
    static let discoveryURL = URL(string: "https://auth.openai.com/.well-known/openid-configuration")!
    static let registrationClientID = "dynamic_agent_client"
    static let usageScope = "chatgpt.tokens.use.direct"
    static let scopes = "openid profile email offline_access resource.invoke \(usageScope)"

    /// The only callback path. The port may differ between attempts, but the host,
    /// scheme and path must not.
    public static func redirectURI(port: UInt16) -> String { "http://127.0.0.1:\(port)/auth/callback" }

    /// Everything secret about the connection. Stored in the Keychain only.
    public struct Credentials: Codable, Sendable, Equatable {
        /// Issued on the first sign-in and reused for later ones.
        public var clientID: String
        public var accessToken: String
        public var refreshToken: String
        public var idToken: String
        public var expires: Date
        public var subject: String
        public var email: String?
    }

    public enum SignInError: Error, Equatable, LocalizedError {
        case declined, invalidCallback, invalidToken, planUsageNotGranted, differentAccount, signedOut

        public var errorDescription: String? {
            switch self {
            case .declined: "Sign-in was canceled."
            case .invalidCallback, .invalidToken: "ChatGPT’s sign-in reply couldn’t be verified. Try again."
            case .planUsageNotGranted: "Using your ChatGPT plan wasn’t allowed, so nothing was connected."
            case .differentAccount: "That’s a different ChatGPT account. Disconnect the current one first."
            case .signedOut: "Your ChatGPT session ended. Sign in again."
            }
        }
    }

    /// One sign-in attempt, with values that are never reused.
    public struct Attempt: Sendable {
        public let url: URL
        let redirectURI: String
        let state: String
        let nonce: String
        let verifier: String
        let savedClientID: String?

        public init(hostID: String, redirectURI: String, savedClientID: String?, email: String? = nil) {
            self.redirectURI = redirectURI
            self.savedClientID = savedClientID
            state = Self.random()
            nonce = Self.random()
            verifier = Self.random()
            var items = [
                URLQueryItem(name: "client_id", value: savedClientID ?? registrationClientID),
                URLQueryItem(name: "ext_agent_host_id", value: hostID),
                URLQueryItem(name: "response_type", value: "code"),
                URLQueryItem(name: "redirect_uri", value: redirectURI),
                URLQueryItem(name: "scope", value: scopes),
                URLQueryItem(name: "resource", value: api.absoluteString),
                URLQueryItem(name: "state", value: state),
                URLQueryItem(name: "nonce", value: nonce),
                URLQueryItem(name: "code_challenge_method", value: "S256"),
                URLQueryItem(name: "code_challenge", value: base64URL(Data(SHA256.hash(data: Data(verifier.utf8))))),
            ]
            if savedClientID == nil { items.append(URLQueryItem(name: "agent_name_hint", value: appName)) }
            if let email { items.append(URLQueryItem(name: "login_hint", value: email)) }
            var parts = URLComponents(url: authorizeURL, resolvingAgainstBaseURL: false)!
            parts.queryItems = items
            // "+" is legal in a query but often read as a space.
            parts.percentEncodedQuery = parts.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
            url = parts.url!
        }

        private static func random() -> String {
            var generator = SystemRandomNumberGenerator()
            return base64URL(Data((0..<32).map { _ in UInt8.random(in: .min ... .max, using: &generator) }))
        }

        /// Reads the callback, checking the state before anything else in it.
        func code(from callback: URL) throws -> (code: String, clientID: String) {
            let items = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems ?? []
            func value(_ name: String) -> String? {
                let values = items.filter { $0.name == name }.compactMap(\.value)
                return values.count == 1 ? values[0] : nil
            }
            guard value("state") == state else { throw SignInError.invalidCallback }
            if let error = value("error") {
                throw error == "access_denied" ? SignInError.declined : SignInError.invalidCallback
            }
            guard let code = value("code"), let clientID = value("client_id") ?? savedClientID,
                  clientID != registrationClientID, savedClientID == nil || savedClientID == clientID
            else { throw SignInError.invalidCallback }
            return (code, clientID)
        }
    }

    static func base64URL(_ data: Data) -> String {
        data.base64EncodedString().replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }

    static func decodeBase64URL(_ text: some StringProtocol) -> Data? {
        let plain = text.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        return Data(base64Encoded: plain + String(repeating: "=", count: (4 - plain.count % 4) % 4))
    }
}

/// Keeps the ChatGPT session. One refresh runs at a time, because each one replaces
/// the refresh token.
public actor ChatGPTSession {
    public private(set) var credentials: ChatGPT.Credentials?
    private let transport: any HTTPTransport
    private let save: @Sendable (ChatGPT.Credentials?) throws -> Void
    private var refreshing: Task<ChatGPT.Credentials, any Error>?

    public init(
        credentials: ChatGPT.Credentials?, transport: any HTTPTransport = SecureTransport(),
        save: @escaping @Sendable (ChatGPT.Credentials?) throws -> Void
    ) {
        self.credentials = credentials
        self.transport = transport
        self.save = save
    }

    private struct TokenReply: Decodable {
        let access_token: String
        let refresh_token: String?
        let id_token: String?
        let expires_in: Double
        let scope: String?
    }

    public func finish(_ attempt: ChatGPT.Attempt, callback: URL, now: Date = .now) async throws {
        let (code, clientID) = try attempt.code(from: callback)
        let reply = try await token([
            "grant_type": "authorization_code", "client_id": clientID, "code": code,
            "code_verifier": attempt.verifier, "redirect_uri": attempt.redirectURI,
            "resource": ChatGPT.api.absoluteString,
        ])
        guard let idToken = reply.id_token else { throw ChatGPT.SignInError.invalidToken }
        let keys = try await transport.data(for: URLRequest(url: ChatGPT.keysURL)).body
        let claims = try IdentityToken.verify(
            idToken, keys: keys, issuer: ChatGPT.issuer, audience: clientID, nonce: attempt.nonce, now: now)
        // Being signed in isn't permission to use the plan.
        guard reply.scope?.split(separator: " ").contains(Substring(ChatGPT.usageScope)) == true,
              let refresh = reply.refresh_token else { throw ChatGPT.SignInError.planUsageNotGranted }
        if let current = credentials, current.subject != claims.sub { throw ChatGPT.SignInError.differentAccount }
        try store(ChatGPT.Credentials(
            clientID: clientID, accessToken: reply.access_token, refreshToken: refresh, idToken: idToken,
            expires: now.addingTimeInterval(reply.expires_in), subject: claims.sub, email: claims.email))
    }

    func accessToken(now: Date = .now) async throws -> String {
        guard let current = credentials else { throw ChatGPT.SignInError.signedOut }
        if current.expires > now.addingTimeInterval(120) { return current.accessToken }
        if let refreshing { return try await refreshing.value.accessToken }
        let task = Task { try await refresh(current, now: now) }
        refreshing = task
        defer { refreshing = nil }
        return try await task.value.accessToken
    }

    private func refresh(_ current: ChatGPT.Credentials, now: Date) async throws -> ChatGPT.Credentials {
        do {
            let reply = try await token([
                "grant_type": "refresh_token", "client_id": current.clientID,
                "refresh_token": current.refreshToken, "resource": ChatGPT.api.absoluteString,
            ])
            var updated = current
            updated.accessToken = reply.access_token
            updated.refreshToken = reply.refresh_token ?? current.refreshToken
            updated.idToken = reply.id_token ?? current.idToken
            updated.expires = now.addingTimeInterval(reply.expires_in)
            try store(updated)
            return updated
        } catch ChatGPT.SignInError.signedOut {
            // The session is over for good. A temporary failure keeps it.
            try store(nil)
            throw ChatGPT.SignInError.signedOut
        }
    }

    /// Ends the session at OpenAI, then removes it here. Returns false if OpenAI
    /// couldn't be reached, so the user can be told.
    public func disconnect() async throws -> Bool {
        guard let current = credentials else { return true }
        struct Discovery: Decodable { let revocation_endpoint: URL }
        var isRevoked = false
        if let reply = try? await transport.data(for: URLRequest(url: ChatGPT.discoveryURL)),
           let endpoint = try? JSONDecoder().decode(Discovery.self, from: reply.body).revocation_endpoint,
           endpoint.scheme == "https", endpoint.host == "auth.openai.com",
           let result = try? await transport.data(for: Self.form(endpoint, [
               "token": current.refreshToken, "token_type_hint": "refresh_token", "client_id": current.clientID])) {
            isRevoked = result.status == 200
        }
        try store(nil)
        return isRevoked
    }

    private func store(_ value: ChatGPT.Credentials?) throws {
        try save(value)
        credentials = value
    }

    private func token(_ fields: [String: String]) async throws -> TokenReply {
        let reply = try await transport.data(for: Self.form(ChatGPT.tokenURL, fields))
        guard reply.status == 200 else {
            let ended = [
                "invalid_grant", "invalid_refresh_token", "token_expired", "refresh_token_expired",
                "refresh_token_invalidated", "refresh_token_reused",
            ]
            let text = String(decoding: reply.body.prefix(2_000), as: UTF8.self)
            if (400..<500).contains(reply.status), ended.contains(where: text.contains) {
                throw ChatGPT.SignInError.signedOut
            }
            throw reply.error
        }
        guard let decoded = try? JSONDecoder().decode(TokenReply.self, from: reply.body) else {
            throw ProviderError.invalidResponse
        }
        return decoded
    }

    private static func form(_ url: URL, _ fields: [String: String]) -> URLRequest {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        func encode(_ text: String) -> String { text.addingPercentEncoding(withAllowedCharacters: allowed)! }
        var request = URLRequest(url: url, timeoutInterval: 30)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data(fields.sorted { $0.key < $1.key }
            .map { "\(encode($0.key))=\(encode($0.value))" }.joined(separator: "&").utf8)
        return request
    }

    // MARK: Models

    public func models() async throws -> [Provider.RemoteModel] {
        struct List: Decodable {
            struct Item: Decodable { let slug: String; let display_name: String?; let visibility: String? }
            let models: [Item]
        }
        var request = URLRequest(url: ChatGPT.api.appending(path: "models"), timeoutInterval: 30)
        request.setValue("Bearer \(try await accessToken())", forHTTPHeaderField: "Authorization")
        let reply = try await transport.data(for: request)
        guard reply.status == 200 else { throw reply.error }
        guard let list = try? JSONDecoder().decode(List.self, from: reply.body) else { throw ProviderError.invalidResponse }
        return list.models.filter { $0.visibility == "list" }.map {
            Provider.RemoteModel(id: $0.slug, name: $0.display_name, capabilities: [.textGeneration, .reasoning, .webSearch])
        }
    }

    func lines(_ body: Data) async throws -> (failure: HTTPReply?, lines: AsyncThrowingStream<String, any Error>) {
        var request = URLRequest(url: ChatGPT.api.appending(path: "responses"), timeoutInterval: 300)
        request.httpMethod = "POST"
        request.httpBody = body
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(try await accessToken())", forHTTPHeaderField: "Authorization")
        return try await transport.lines(for: request)
    }
}

public struct ChatGPTModel: LanguageModel {
    public let descriptor: ModelDescriptor
    let session: ChatGPTSession
    let model: String

    public init(session: ChatGPTSession, provider: Provider, model: Provider.RemoteModel) {
        self.session = session
        self.model = model.id
        descriptor = provider.descriptor(model)
    }

    /// Only the fields this preview accepts. It rejects token limits, temperature
    /// and system messages, and requires streaming without storage.
    struct Request: Encodable {
        struct Item: Encodable { let role, content: String }
        struct Tool: Encodable { let type: String }
        let model: String
        let input: [Item]
        let instructions: String?
        let tools: [Tool]?
        let store = false
        let stream = true

        init(model: String, messages: [PromptMessage], usesWebSearch: Bool) {
            self.model = model
            input = messages.filter { $0.role != .system }.map { Item(role: $0.role.rawValue, content: $0.text) }
            let system = messages.filter { $0.role == .system }.map(\.text).joined(separator: "\n\n")
            instructions = system.isEmpty ? nil : system
            tools = usesWebSearch ? [Tool(type: "web_search")] : nil
        }
    }

    private struct Event: Decodable {
        struct Failure: Decodable { let code: String?; let message: String? }
        struct Response: Decodable { let error: Failure? }
        let type: String
        let delta: String?
        let response: Response?
        let code: String?
        let message: String?
    }

    public func stream(_ messages: [PromptMessage], options: GenerationOptions) -> AsyncThrowingStream<String, any Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    let body = try JSONEncoder().encode(Request(
                        model: model, messages: messages, usesWebSearch: options.usesWebSearch))
                    let (failure, lines) = try await session.lines(body)
                    if let failure { throw failure.error }
                    for try await line in lines {
                        guard let payload = ServerEvents.payload(line),
                              let event = try? JSONDecoder().decode(Event.self, from: Data(payload.utf8)) else { continue }
                        switch event.type {
                        case "response.output_text.delta":
                            if let delta = event.delta { continuation.yield(delta) }
                        case "response.completed":
                            continuation.finish()
                            return
                        case "response.failed", "error":
                            let error = event.response?.error
                            throw ProviderError(
                                status: 500, code: error?.code ?? event.code, message: error?.message ?? event.message)
                        case "response.incomplete": throw ProviderError.interrupted
                        default: break
                        }
                    }
                    try Task.checkCancellation()
                    throw ProviderError.interrupted
                } catch { continuation.finish(throwing: error) }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}

/// Checks the signature and claims of an OpenID Connect ID token.
enum IdentityToken {
    struct Claims: Decodable {
        let iss, sub: String
        let aud: Audience
        let exp: Double
        let nonce: String?
        let email: String?
    }

    enum Audience: Decodable {
        case one(String), many([String])

        init(from decoder: any Decoder) throws {
            let value = try decoder.singleValueContainer()
            if let one = try? value.decode(String.self) { self = .one(one) } else { self = .many(try value.decode([String].self)) }
        }

        func matches(_ id: String) -> Bool {
            switch self {
            case .one(let value): value == id
            case .many(let values): values == [id]
            }
        }
    }

    static func verify(
        _ token: String, keys: Data, issuer: String, audience: String, nonce: String, now: Date
    ) throws -> Claims {
        struct Header: Decodable { let alg: String; let kid: String? }
        struct KeySet: Decodable {
            struct Key: Decodable { let kty: String; let kid: String?; let n: String?; let e: String? }
            let keys: [Key]
        }
        let parts = token.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 3,
              let header = ChatGPT.decodeBase64URL(parts[0]).flatMap({ try? JSONDecoder().decode(Header.self, from: $0) }),
              header.alg == "RS256",
              let claims = ChatGPT.decodeBase64URL(parts[1]).flatMap({ try? JSONDecoder().decode(Claims.self, from: $0) }),
              let signature = ChatGPT.decodeBase64URL(parts[2]),
              let key = (try? JSONDecoder().decode(KeySet.self, from: keys))?.keys
                  .first(where: { $0.kty == "RSA" && $0.kid == header.kid }),
              let n = key.n.flatMap({ ChatGPT.decodeBase64URL($0) }), n.count >= 256,
              let e = key.e.flatMap({ ChatGPT.decodeBase64URL($0) }),
              let publicKey = SecKeyCreateWithData(
                  der(0x30, der(0x02, positive(n)) + der(0x02, positive(e))) as CFData,
                  [kSecAttrKeyType: kSecAttrKeyTypeRSA, kSecAttrKeyClass: kSecAttrKeyClassPublic] as CFDictionary, nil),
              SecKeyVerifySignature(
                  publicKey, .rsaSignatureMessagePKCS1v15SHA256,
                  Data("\(parts[0]).\(parts[1])".utf8) as CFData, signature as CFData, nil),
              claims.iss == issuer, claims.aud.matches(audience), claims.nonce == nonce,
              claims.exp > now.timeIntervalSince1970 - 5
        else { throw ChatGPT.SignInError.invalidToken }
        return claims
    }

    private static func positive(_ bytes: Data) -> Data {
        bytes.first.map { $0 >= 0x80 } == true ? Data([0]) + bytes : bytes
    }

    private static func der(_ tag: UInt8, _ content: Data) -> Data {
        var length = Data()
        if content.count < 128 {
            length.append(UInt8(content.count))
        } else {
            var bytes = Data()
            var rest = content.count
            while rest > 0 { bytes.insert(UInt8(rest & 0xFF), at: 0); rest >>= 8 }
            length.append(0x80 | UInt8(bytes.count))
            length += bytes
        }
        return Data([tag]) + length + content
    }
}

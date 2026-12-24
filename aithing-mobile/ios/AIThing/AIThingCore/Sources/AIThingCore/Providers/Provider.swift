import Foundation

/// A model server the user added. The API key is never part of this value: it lives
/// in the Keychain under the provider's ID (MP-22).
public struct Provider: Identifiable, Hashable, Codable, Sendable {
    public enum Kind: String, CaseIterable, Codable, Sendable {
        case ollama, openAICompatible, chatGPT
    }

    public let id: String
    public var kind: Kind
    public var name: String
    public var baseURL: URL
    /// The user's own server, or someone else's service.
    public var environment: ExecutionEnvironment
    public var timeout: TimeInterval
    /// Off until the user has agreed to send messages to it (PS-04).
    public var isEnabled: Bool
    public var models: [RemoteModel]

    public struct RemoteModel: Hashable, Codable, Sendable, Identifiable {
        public let id: String
        public var name: String
        public var capabilities: Set<ModelCapability>

        public init(id: String, name: String? = nil, capabilities: Set<ModelCapability> = [.textGeneration]) {
            self.id = id
            self.name = name ?? id
            self.capabilities = capabilities
        }
    }

    public init(
        id: String = UUID().uuidString, kind: Kind, name: String, baseURL: URL,
        environment: ExecutionEnvironment, timeout: TimeInterval = 60, isEnabled: Bool = false,
        models: [RemoteModel] = []
    ) {
        self.id = id
        self.kind = kind
        self.name = name
        self.baseURL = baseURL
        self.environment = environment
        self.timeout = timeout
        self.isEnabled = isEnabled
        self.models = models
    }

    public var destination: ModelDestination { ModelDestination(providerID: id, environment: environment) }

    public func modelID(_ model: RemoteModel) -> ModelID { ModelID(rawValue: "\(id)/\(model.id)") }

    public func descriptor(_ model: RemoteModel) -> ModelDescriptor {
        ModelDescriptor(
            id: modelID(model), name: model.name, environment: environment,
            capabilities: model.capabilities, isAvailable: isEnabled)
    }
}

/// Which addresses the app will talk to (MP-21, PS-07).
public enum EndpointPolicy {
    public enum Transport: Equatable, Sendable {
        case encrypted
        /// Plain HTTP on the local network. Allowed, with a warning.
        case unencryptedLocal
    }

    public enum Rejection: Error, Equatable, LocalizedError {
        case invalid, needsHTTPS, containsCredentials

        public var errorDescription: String? {
            switch self {
            case .invalid: "Enter a full address, like http://192.168.1.20:11434."
            case .needsHTTPS: "Addresses outside your local network need https."
            case .containsCredentials: "Remove the username, password or key from the address. Add a key separately."
            }
        }
    }

    public static func check(_ url: URL) throws(Rejection) -> Transport {
        guard let parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let host = parts.host, !host.isEmpty else { throw .invalid }
        guard parts.user == nil, parts.password == nil, parts.query == nil, parts.fragment == nil else {
            throw .containsCredentials
        }
        switch parts.scheme?.lowercased() {
        case "https": return .encrypted
        case "http":
            guard isLocal(host) else { throw .needsHTTPS }
            return .unencryptedLocal
        default: throw .invalid
        }
    }

    static func isLocal(_ host: String) -> Bool {
        let host = host.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
        if host == "localhost" || host.hasSuffix(".local") || host == "::1" { return true }
        if host.contains(":") {
            return ["fd", "fc", "fe8", "fe9", "fea", "feb"].contains(where: host.hasPrefix)
        }
        // Only a plain dotted address counts, so "192.168.1.1.example.com" doesn't.
        let parts = host.split(separator: ".", omittingEmptySubsequences: false)
        let bytes = parts.compactMap { UInt8($0) }
        guard parts.count == 4, bytes.count == 4 else { return false }
        return switch (bytes[0], bytes[1]) {
        case (10, _), (127, _), (192, 168), (169, 254): true
        case (172, 16...31): true
        case (100, 64...127): true  // Private VPNs such as Tailscale.
        default: false
        }
    }
}

public enum ProviderError: Error, Equatable, LocalizedError {
    case unauthorized
    case forbidden(String?)
    case modelNotFound
    case rateLimited
    case usageLimitReached
    case server(Int, String?)
    case invalidResponse
    /// The connection ended before the model said it was finished.
    case interrupted

    public var errorDescription: String? {
        switch self {
        case .unauthorized: "The server didn’t accept the sign-in or API key."
        case .forbidden(let message): message ?? "This account isn’t allowed to do that."
        case .modelNotFound: "The server doesn’t have that model or address."
        case .rateLimited: "The server is getting too many requests. Try again later."
        case .usageLimitReached: "You’ve reached your ChatGPT plan’s limit."
        case .server(let code, let message): message ?? "The server had a problem (\(code))."
        case .invalidResponse: "The server’s reply couldn’t be read."
        case .interrupted: "The reply was cut off."
        }
    }
}

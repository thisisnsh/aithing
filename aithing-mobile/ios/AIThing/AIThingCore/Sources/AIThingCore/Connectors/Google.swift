import Foundation

/// Read-only access to a Google account through Google's own MCP servers,
/// which its terms require for AI tools. Checked on December 23, 2026 against
/// developers.google.com/workspace/guides/configure-mcp-servers.
public enum Google {
    static let issuer = "https://accounts.google.com"
    static let authorizeURL = URL(string: "https://accounts.google.com/o/oauth2/v2/auth")!
    static let tokenURL = URL(string: "https://oauth2.googleapis.com/token")!
    static let revokeURL = URL(string: "https://oauth2.googleapis.com/revoke")!
    static let keysURL = URL(string: "https://www.googleapis.com/oauth2/v3/certs")!

    /// Google's page for making a client that works only for one's own account.
    public static let personalSetup = URL(
        string: "https://console.cloud.google.com/auth/overview/personal?apis=ws,wsmcp,tasksmcp&clientType=ios&isAgent=true")!

    /// Content read from Google is never kept longer than this, whatever the history
    /// setting says.
    public static let longestRetention: TimeInterval = 30 * 86_400

    /// Where a source is searched. "v1self" is the variant with fewer tools, where Google
    /// has one. Nothing but the read tools is ever called.
    static func server(for source: SourceKind) -> URL {
        let address: String = switch source {
        case .gmail: "https://gmailmcp.googleapis.com/mcp/v1self"
        case .googleCalendar: "https://calendarmcp.googleapis.com/mcp/v1self"
        case .googleDrive: "https://drivemcp.googleapis.com/mcp/v1self"
        case .googleTasks: "https://tasksmcp.googleapis.com/mcp/v1"
        case .googleContacts: "https://people.googleapis.com/mcp/v1"
        case .photos, .files, .nativeCalendar: preconditionFailure("Not a Google source")
        }
        return URL(string: address)!
    }

    /// The narrowest permissions that allow searching. Each source needs its own.
    static func scopes(for source: SourceKind) -> [String] {
        let root = "https://www.googleapis.com/auth/"
        return switch source {
        case .gmail: [root + "gmail.readonly"]
        case .googleCalendar: [root + "calendar.events.readonly", root + "calendar.calendarlist.readonly"]
        case .googleDrive: [root + "drive.readonly"]
        case .googleTasks: [root + "tasks.readonly"]
        case .googleContacts: [root + "contacts.readonly"]
        case .photos, .files, .nativeCalendar: []
        }
    }

    /// An OAuth client of the iOS type. Not a secret.
    public struct ClientID: Hashable, Sendable {
        public let rawValue: String
        /// The scheme Google sends the user back to: the ID's parts in reverse.
        public var callbackScheme: String { rawValue.split(separator: ".").reversed().joined(separator: ".") }
        var redirectURI: String { "\(callbackScheme):/oauth2redirect" }

        public init?(_ text: String) {
            let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
            let suffix = ".apps.googleusercontent.com"
            guard text.hasSuffix(suffix), !text.dropLast(suffix.count).isEmpty,
                  text.dropLast(suffix.count).allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") })
            else { return nil }
            rawValue = text
        }
    }

    /// Everything secret about a connection. Stored in the Keychain only.
    public struct Credentials: Codable, Sendable, Equatable {
        var clientID: String
        var accessToken: String
        var refreshToken: String
        var expires: Date
        public var email: String
        /// What the user allowed and hasn't turned off here.
        public internal(set) var sources: Set<SourceKind>
    }

    public enum SignInError: Error, Equatable, LocalizedError {
        case declined, invalidCallback, accessNotGranted, signedOut, clientNotAccepted
        case alreadyConnected(String)

        public var errorDescription: String? {
            switch self {
            case .declined: "Sign-in was canceled."
            case .invalidCallback: "Google’s sign-in reply couldn’t be verified. Try again."
            case .accessNotGranted: "Reading wasn’t allowed on Google’s page, so nothing was connected."
            case .signedOut: "The connection to Google ended. Connect it again."
            case .alreadyConnected(let account): "\(account) is already connected. Choose it to connect more of its services."
            case .clientNotAccepted:
                "Google didn’t accept this client ID. Check that it was made with “Use this client for an AI-powered agent” turned on."
            }
        }
    }

    /// One sign-in attempt, with values that are never reused.
    public struct Attempt: Sendable {
        public let url: URL
        public let client: ClientID
        /// Everything that should be connected afterward.
        let sources: Set<SourceKind>
        /// The part of it that is new.
        let adding: Set<SourceKind>
        /// The account this is meant for. Nil for a new one.
        let account: String?
        let state = OAuth.random()
        let nonce = OAuth.random()
        let verifier = OAuth.random()

        init(client: ClientID, sources: Set<SourceKind>, adding: Set<SourceKind>? = nil, account: String? = nil) {
            self.client = client
            self.sources = sources
            self.adding = adding ?? sources
            self.account = account
            let scopes = SourceKind.allCases.filter(sources.contains).flatMap(scopes(for:))
            url = OAuth.url(authorizeURL, [
                URLQueryItem(name: "client_id", value: client.rawValue),
                URLQueryItem(name: "response_type", value: "code"),
                URLQueryItem(name: "redirect_uri", value: client.redirectURI),
                URLQueryItem(name: "scope", value: (["openid", "email"] + scopes).joined(separator: " ")),
                URLQueryItem(name: "state", value: state),
                URLQueryItem(name: "nonce", value: nonce),
                URLQueryItem(name: "code_challenge_method", value: "S256"),
                URLQueryItem(name: "code_challenge", value: OAuth.challenge(verifier)),
                URLQueryItem(name: "prompt", value: "select_account"),
            ] + (account.map { [URLQueryItem(name: "login_hint", value: $0)] } ?? []))
        }

        /// Reads the callback, checking the state before anything else in it.
        func code(from callback: URL) throws -> String {
            guard OAuth.value("state", in: callback) == state else { throw SignInError.invalidCallback }
            if let error = OAuth.value("error", in: callback) {
                throw error == "access_denied" ? SignInError.declined : SignInError.invalidCallback
            }
            guard let code = OAuth.value("code", in: callback) else { throw SignInError.invalidCallback }
            return code
        }
    }
}

/// Keeps the connection to one Google account. Each service is allowed on its own, and
/// one that isn't on the list gets no token, whatever Google would accept.
public actor GoogleSession {
    public private(set) var credentials: Google.Credentials?
    private let transport: any HTTPTransport
    private let save: @Sendable (Google.Credentials?) throws -> Void
    private var refreshing: Task<String, any Error>?

    public init(
        credentials: Google.Credentials?, transport: any HTTPTransport = SecureTransport(),
        save: @escaping @Sendable (Google.Credentials?) throws -> Void
    ) {
        self.credentials = credentials
        self.transport = transport
        self.save = save
    }

    nonisolated func client(for source: SourceKind, transport: any HTTPTransport) -> MCPClient {
        MCPClient(endpoint: Google.server(for: source), transport: transport) {
            try await self.accessToken(for: source, isRejected: $0)
        }
    }

    /// The same account signed in again.
    func replace(with new: Google.Credentials) throws { try store(new) }

    func accessToken(for source: SourceKind, isRejected: Bool = false, now: Date = .now) async throws -> String {
        guard let current = credentials, current.sources.contains(source) else { throw Google.SignInError.signedOut }
        if !isRejected, current.expires > now.addingTimeInterval(120) { return current.accessToken }
        if let refreshing { return try await refreshing.value }
        let task = Task { try await refresh(current, now: now) }
        refreshing = task
        defer { refreshing = nil }
        return try await task.value
    }

    private func refresh(_ current: Google.Credentials, now: Date) async throws -> String {
        do {
            let reply = try await Google.token([
                "grant_type": "refresh_token", "client_id": current.clientID, "refresh_token": current.refreshToken,
            ], transport)
            // The user may have disconnected while this was on its way.
            guard credentials?.refreshToken == current.refreshToken else { throw Google.SignInError.signedOut }
            var updated = credentials ?? current
            updated.accessToken = reply.access_token
            updated.refreshToken = reply.refresh_token ?? current.refreshToken
            updated.expires = now.addingTimeInterval(reply.expires_in)
            try store(updated)
            return updated.accessToken
        } catch Google.SignInError.signedOut {
            // Access was withdrawn at Google. A temporary failure keeps the connection.
            if credentials?.refreshToken == current.refreshToken { try store(nil) }
            throw Google.SignInError.signedOut
        }
    }

    /// Stops using one service. Google has no way to withdraw a single permission, so
    /// it's withdrawn there with the last one. Returns false if Google couldn't be reached.
    public func disconnect(_ source: SourceKind) async throws -> Bool {
        guard var current = credentials, current.sources.remove(source) != nil else { return true }
        if current.sources.isEmpty { return try await disconnect() }
        try store(current)
        return true
    }

    /// Withdraws access at Google, then removes it here. Returns false if Google
    /// couldn't be reached, so the user can be told.
    public func disconnect() async throws -> Bool {
        guard let current = credentials else { return true }
        try store(nil)
        return await Google.revoke(current.refreshToken, transport)
    }

    private func store(_ value: Google.Credentials?) throws {
        try save(value)
        credentials = value
    }
}

// MARK: - Tokens

extension Google {
    struct TokenReply: Decodable {
        let access_token: String
        let refresh_token: String?
        let id_token: String?
        let expires_in: Double
        let scope: String?
    }

    /// Turns a sign-in into credentials. What Google gave out is handed back if anything is
    /// wrong with it, unless `canDiscard` says that could end a connection that works.
    static func redeem(
        _ attempt: Attempt, callback: URL, transport: any HTTPTransport, canDiscard: Bool, now: Date
    ) async throws -> Credentials {
        let code = try attempt.code(from: callback)
        let reply = try await token([
            "grant_type": "authorization_code", "client_id": attempt.client.rawValue, "code": code,
            "code_verifier": attempt.verifier, "redirect_uri": attempt.client.redirectURI,
        ], transport)
        let granted = Set((reply.scope ?? "").split(separator: " ").map(String.init))
        let sources = attempt.sources.filter { granted.isSuperset(of: scopes(for: $0)) }
        guard !sources.isEmpty, let refresh = reply.refresh_token else {
            if canDiscard { _ = await revoke(reply.refresh_token ?? reply.access_token, transport) }
            throw SignInError.accessNotGranted
        }
        let keys = try await transport.data(for: URLRequest(url: keysURL)).body
        guard let idToken = reply.id_token, let claims = try? IdentityToken.verify(
            idToken, keys: keys, issuer: issuer, audience: attempt.client.rawValue, nonce: attempt.nonce, now: now)
        else {
            if canDiscard { _ = await revoke(refresh, transport) }
            throw SignInError.invalidCallback
        }
        return Credentials(
            clientID: attempt.client.rawValue, accessToken: reply.access_token, refreshToken: refresh,
            expires: now.addingTimeInterval(reply.expires_in), email: claims.email ?? claims.sub, sources: sources)
    }

    static func revoke(_ token: String, _ transport: any HTTPTransport) async -> Bool {
        (try? await transport.data(for: OAuth.form(revokeURL, ["token": token])))?.status == 200
    }

    static func token(_ fields: [String: String], _ transport: any HTTPTransport) async throws -> TokenReply {
        struct Failure: Decodable { let error: String?; let error_description: String? }
        let reply = try await transport.data(for: OAuth.form(tokenURL, fields))
        guard reply.status == 200 else {
            let failure = try? JSONDecoder().decode(Failure.self, from: reply.body)
            if failure?.error == "invalid_grant" { throw SignInError.signedOut }
            throw ProviderError.server(reply.status, failure?.error_description.map { String($0.prefix(300)) })
        }
        guard let decoded = try? JSONDecoder().decode(TokenReply.self, from: reply.body) else {
            throw ProviderError.invalidResponse
        }
        return decoded
    }
}

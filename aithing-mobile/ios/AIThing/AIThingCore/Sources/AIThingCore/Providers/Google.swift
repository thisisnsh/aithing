import Foundation

/// Read-only access to Gmail and Google Calendar through Google's own MCP servers,
/// which its terms require for AI tools. Checked on December 23, 2026 against
/// developers.google.com/workspace/guides/configure-mcp-servers.
public enum Google {
    static let issuer = "https://accounts.google.com"
    static let authorizeURL = URL(string: "https://accounts.google.com/o/oauth2/v2/auth")!
    static let tokenURL = URL(string: "https://oauth2.googleapis.com/token")!
    static let revokeURL = URL(string: "https://oauth2.googleapis.com/revoke")!
    static let keysURL = URL(string: "https://www.googleapis.com/oauth2/v3/certs")!
    // The variants without tools that send or delete.
    static let gmailServer = URL(string: "https://gmailmcp.googleapis.com/mcp/v1self")!
    static let calendarServer = URL(string: "https://calendarmcp.googleapis.com/mcp/v1self")!

    /// Google's page for making a client that works only for one's own account.
    public static let personalSetup = URL(
        string: "https://console.cloud.google.com/auth/overview/personal?apis=ws,wsmcp,tasksmcp&clientType=ios&isAgent=true")!

    /// Content read from Google is never kept longer than this, whatever the history
    /// setting says.
    public static let longestRetention: TimeInterval = 30 * 86_400

    /// The narrowest permissions that allow searching. Each source asks for its own.
    static func scopes(for source: SourceKind) -> [String] {
        let root = "https://www.googleapis.com/auth/"
        return switch source {
        case .gmail: [root + "gmail.readonly"]
        case .googleCalendar: [root + "calendar.events.readonly", root + "calendar.calendarlist.readonly"]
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
    }

    public enum SignInError: Error, Equatable, LocalizedError {
        case declined, invalidCallback, accessNotGranted, signedOut, clientNotAccepted

        public var errorDescription: String? {
            switch self {
            case .declined: "Sign-in was canceled."
            case .invalidCallback: "Google’s sign-in reply couldn’t be verified. Try again."
            case .accessNotGranted: "Reading wasn’t allowed on Google’s page, so nothing was connected."
            case .signedOut: "The connection to Google ended. Connect it again."
            case .clientNotAccepted:
                "Google didn’t accept this client ID. Check that it was made with “Use this client for an AI-powered agent” turned on."
            }
        }
    }

    /// One sign-in attempt, with values that are never reused.
    public struct Attempt: Sendable {
        public let url: URL
        public let client: ClientID
        let source: SourceKind
        let state = OAuth.random()
        let nonce = OAuth.random()
        let verifier = OAuth.random()

        public init(client: ClientID, source: SourceKind) {
            self.client = client
            self.source = source
            url = OAuth.url(authorizeURL, [
                URLQueryItem(name: "client_id", value: client.rawValue),
                URLQueryItem(name: "response_type", value: "code"),
                URLQueryItem(name: "redirect_uri", value: client.redirectURI),
                URLQueryItem(name: "scope", value: (["openid", "email"] + scopes(for: source)).joined(separator: " ")),
                URLQueryItem(name: "state", value: state),
                URLQueryItem(name: "nonce", value: nonce),
                URLQueryItem(name: "code_challenge_method", value: "S256"),
                URLQueryItem(name: "code_challenge", value: OAuth.challenge(verifier)),
                URLQueryItem(name: "prompt", value: "select_account"),
            ])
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

/// Keeps the connection for one source. Mail and calendar have their own, so allowing
/// one says nothing about the other.
public actor GoogleSession {
    public nonisolated let source: SourceKind
    public private(set) var credentials: Google.Credentials?
    private let transport: any HTTPTransport
    private let save: @Sendable (Google.Credentials?) throws -> Void
    private var refreshing: Task<String, any Error>?

    public init(
        source: SourceKind, credentials: Google.Credentials?, transport: any HTTPTransport = SecureTransport(),
        save: @escaping @Sendable (Google.Credentials?) throws -> Void
    ) {
        self.source = source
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

    public func finish(_ attempt: Google.Attempt, callback: URL, now: Date = .now) async throws {
        let code = try attempt.code(from: callback)
        let reply = try await token([
            "grant_type": "authorization_code", "client_id": attempt.client.rawValue, "code": code,
            "code_verifier": attempt.verifier, "redirect_uri": attempt.client.redirectURI,
        ])
        // Google lets people untick single permissions, so being signed in isn't enough.
        let granted = Set((reply.scope ?? "").split(separator: " ").map(String.init))
        guard attempt.source == source, granted.isSuperset(of: Google.scopes(for: source)), let refresh = reply.refresh_token else {
            _ = await revoke(reply.refresh_token ?? reply.access_token)
            throw Google.SignInError.accessNotGranted
        }
        let keys = try await transport.data(for: URLRequest(url: Google.keysURL)).body
        guard let idToken = reply.id_token, let claims = try? IdentityToken.verify(
            idToken, keys: keys, issuer: Google.issuer, audience: attempt.client.rawValue, nonce: attempt.nonce, now: now)
        else {
            _ = await revoke(refresh)
            throw Google.SignInError.invalidCallback
        }
        try store(Google.Credentials(
            clientID: attempt.client.rawValue, accessToken: reply.access_token, refreshToken: refresh,
            expires: now.addingTimeInterval(reply.expires_in), email: claims.email ?? claims.sub))
    }

    func accessToken(isRejected: Bool = false, now: Date = .now) async throws -> String {
        guard let current = credentials else { throw Google.SignInError.signedOut }
        if !isRejected, current.expires > now.addingTimeInterval(120) { return current.accessToken }
        if let refreshing { return try await refreshing.value }
        let task = Task { try await refresh(current, now: now) }
        refreshing = task
        defer { refreshing = nil }
        return try await task.value
    }

    private func refresh(_ current: Google.Credentials, now: Date) async throws -> String {
        do {
            let reply = try await token([
                "grant_type": "refresh_token", "client_id": current.clientID, "refresh_token": current.refreshToken,
            ])
            // The user may have disconnected while this was on its way.
            guard credentials?.refreshToken == current.refreshToken else { throw Google.SignInError.signedOut }
            var updated = current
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

    /// Withdraws access at Google, then removes it here. Returns false if Google
    /// couldn't be reached, so the user can be told.
    public func disconnect() async throws -> Bool {
        guard let current = credentials else { return true }
        try store(nil)
        return await revoke(current.refreshToken)
    }

    private func revoke(_ token: String) async -> Bool {
        (try? await transport.data(for: OAuth.form(Google.revokeURL, ["token": token])))?.status == 200
    }

    private func store(_ value: Google.Credentials?) throws {
        try save(value)
        credentials = value
    }

    private func token(_ fields: [String: String]) async throws -> TokenReply {
        struct Failure: Decodable { let error: String?; let error_description: String? }
        let reply = try await transport.data(for: OAuth.form(Google.tokenURL, fields))
        guard reply.status == 200 else {
            let failure = try? JSONDecoder().decode(Failure.self, from: reply.body)
            if failure?.error == "invalid_grant" { throw Google.SignInError.signedOut }
            throw ProviderError.server(reply.status, failure?.error_description.map { String($0.prefix(300)) })
        }
        guard let decoded = try? JSONDecoder().decode(TokenReply.self, from: reply.body) else {
            throw ProviderError.invalidResponse
        }
        return decoded
    }
}

import Foundation
import Synchronization

/// One account behind a live source, such as one of two Gmail addresses.
public struct LiveAccount: Sendable {
    public let account: String
    public let source: any LiveSource

    public init(account: String, source: any LiveSource) {
        self.account = account
        self.source = source
    }
}

/// Which accounts a live source can be searched in right now. They can come and go.
public protocol LiveSources: Sendable {
    func accounts(for source: SourceKind) -> [LiveAccount]
}

/// A service of one account that couldn't be searched, and why. The others still count.
public struct LiveFailure: Hashable, Sendable {
    public let source: SourceKind
    public let account: String
    public let reason: String
    /// Whether another account of the same service exists, so that saying which one helps.
    public let isOneOfSeveral: Bool

    public init(source: SourceKind, account: String, reason: String, isOneOfSeveral: Bool = false) {
        self.source = source
        self.account = account
        self.reason = reason
        self.isOneOfSeveral = isOneOfSeveral
    }
}

extension Google {
    public struct Account: Identifiable, Hashable, Sendable {
        public let email: String
        /// What the user allowed and hasn't turned off here.
        public let sources: Set<SourceKind>
        public var id: String { email }

        public init(email: String, sources: Set<SourceKind>) {
            self.email = email
            self.sources = sources
        }
    }

    /// One service of one account.
    public struct Service: Hashable, Sendable {
        public let source: SourceKind
        public let account: String

        public init(_ source: SourceKind, _ account: String) {
            self.source = source
            self.account = account
        }
    }
}

/// Every connected Google account. Each has a sign-in, services and errors of its own, so
/// connecting or ending one leaves the others alone.
public final class GoogleAccounts: LiveSources, Sendable {
    private struct State {
        /// In the order they were connected.
        var saved: [Google.Credentials] = []
        var sessions: [String: GoogleSession] = [:]
        var sources: [Google.Service: any LiveSource] = [:]
    }

    private let state: Mutex<State>
    private let transport: any HTTPTransport
    private let save: @Sendable (Data?) throws -> Void
    private let changed: @Sendable () -> Void

    /// `saved` is what `save` was given last. An older version of the app kept a single
    /// account there. `changed` is called after every change, whoever caused it.
    public init(
        saved: Data?, transport: any HTTPTransport = SecureTransport(), save: @escaping @Sendable (Data?) throws -> Void,
        changed: @escaping @Sendable () -> Void = {}
    ) {
        let decoder = JSONDecoder()
        let accounts = saved.flatMap {
            (try? decoder.decode([Google.Credentials].self, from: $0)) ?? (try? decoder.decode(Google.Credentials.self, from: $0)).map { [$0] }
        }
        state = Mutex(State(saved: accounts ?? []))
        self.transport = transport
        self.save = save
        self.changed = changed
    }

    public var accounts: [Google.Account] {
        state.withLock { $0.saved.map { Google.Account(email: $0.email, sources: $0.sources) } }
    }

    public func accounts(for source: SourceKind) -> [LiveAccount] {
        accounts.filter { $0.sources.contains(source) }.map { account in
            LiveAccount(account: account.email, source: self.source(source, of: account.email))
        }
    }

    private func source(_ source: SourceKind, of account: String) -> any LiveSource {
        let session = session(account)
        return state.withLock { state in
            let service = Google.Service(source, account)
            if let known = state.sources[service] { return known }
            let new: any LiveSource = switch source {
            case .gmail: GmailSource(session: session, transport: transport)
            case .googleCalendar: GoogleCalendarSource(session: session, transport: transport)
            case .googleDrive: GoogleDriveSource(session: session, transport: transport)
            case .googleTasks: GoogleTasksSource(session: session, transport: transport)
            case .googleContacts: GoogleContactsSource(session: session, transport: transport)
            case .photos, .files, .nativeCalendar: preconditionFailure("Not a Google source")
            }
            state.sources[service] = new
            return new
        }
    }

    func session(_ account: String) -> GoogleSession {
        state.withLock { state in
            if let known = state.sessions[account] { return known }
            let new = GoogleSession(credentials: state.saved.first { $0.email == account }, transport: transport) { [weak self] in
                try self?.store($0, for: account)
            }
            state.sessions[account] = new
            return new
        }
    }

    /// Nothing changes here unless it could be saved.
    private func store(_ credentials: Google.Credentials?, for account: String) throws {
        try state.withLock { state in
            var saved = state.saved
            if let index = saved.firstIndex(where: { $0.email == account }) {
                if let credentials { saved[index] = credentials } else { saved.remove(at: index) }
            } else if let credentials { saved.append(credentials) }
            try save(saved.isEmpty ? nil : try JSONEncoder().encode(saved))
            state.saved = saved
            if credentials == nil {
                state.sessions[account] = nil
                state.sources = state.sources.filter { $0.key.account != account }
            }
        }
        changed()
    }

    // MARK: Connecting

    /// What to ask Google for. Google can't add to an earlier permission in an iPhone app, so
    /// what an account already allows is asked for again.
    public func attempt(client: Google.ClientID, sources: Set<SourceKind>, account: String? = nil) -> Google.Attempt {
        let known = accounts.first { $0.email == account }?.sources ?? []
        return Google.Attempt(client: client, sources: sources.union(known), adding: sources, account: account)
    }

    /// Returns the account that was picked on Google's page, which may not be the one that
    /// was meant. Google lets people untick single permissions, so only what was allowed gets
    /// connected. Throws if that is nothing.
    @discardableResult
    public func finish(_ attempt: Google.Attempt, callback: URL, now: Date = .now) async throws -> Google.Account {
        // Google may end all of an account's access at once, and before it's known whose
        // tokens these are, any connected account could be the one.
        let isFirst = accounts.isEmpty
        var new = try await Google.redeem(attempt, callback: callback, transport: transport, canDiscard: isFirst, now: now)
        if let known = accounts.first(where: { $0.email == new.email }) {
            // These tokens cover only what was asked for, so taking them would lose the rest.
            guard attempt.sources.isSuperset(of: known.sources) else { throw Google.SignInError.alreadyConnected(new.email) }
        } else if new.email != attempt.account {
            // Someone else than expected. They get what was just picked, not what the other has.
            new.sources.formIntersection(attempt.adding)
            guard !new.sources.isEmpty else { throw Google.SignInError.accessNotGranted }
        }
        try await session(new.email).replace(with: new)
        return Google.Account(email: new.email, sources: new.sources)
    }

    // MARK: Disconnecting

    /// Stops using one service of an account. Returns false if Google couldn't be reached.
    public func disconnect(_ service: Google.Service) async throws -> Bool {
        try await session(service.account).disconnect(service.source)
    }

    /// Ends an account's access at Google and forgets it here.
    public func disconnect(_ account: String) async throws -> Bool { try await session(account).disconnect() }

    public func disconnectAll() async throws -> Bool {
        var isConfirmed = true
        for account in accounts { isConfirmed = try await disconnect(account.email) && isConfirmed }
        return isConfirmed
    }
}

import AIThingCore
import SwiftUI

/// The Google accounts that a Thing uses: which services of each are connected, what went
/// wrong, and how to end it.
struct GoogleGroup: View {
    @Environment(AppModel.self) private var model
    @Environment(Services.self) private var services
    let sources: [SourceKind]
    /// One row for each service with its accounts, instead of the other way around.
    var isByService = false
    @State private var connecting: Connecting?
    @State private var ending: Ending?
    @State private var isWorking = false

    private struct Connecting: Identifiable {
        /// Nil for a new account.
        let account: Google.Account?
        let sources: [SourceKind]
        var id: String { account?.email ?? "" }
    }

    private struct Ending: Hashable {
        let account: String
        /// Nil for the whole account.
        let source: SourceKind?

        var name: String { source.map { "\($0.name) for \(account)" } ?? account }
    }

    private var isWatched: Bool { !model.settings.watchedSources.isDisjoint(with: sources) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            GroupTitle("Google")
            CardGroup {
                if isByService { ForEach(sources, id: \.self, content: service) }
                ForEach(isByService ? [] : services.googleAccounts) { account in
                    AccountRow(
                        account: account, sources: sources,
                        problems: sources.compactMap { source in services.googleProblems[.init(source, account.email)].map { "\(source.name): \($0)" } },
                        isWorking: isWorking, connect: { connecting = Connecting(account: account, sources: $0) },
                        disconnect: { ending = Ending(account: account.email, source: $0) })
                }
                if !isByService || !services.googleAccounts.isEmpty { Button { connecting = Connecting(account: nil, sources: sources) } label: {
                    LinkRow(
                        title: services.googleAccounts.isEmpty ? "Connect \(sources.count == 1 ? sources[0].name : "Google")" : "Add a Google Account",
                        symbol: "plus", isStrong: true, hasChevron: false)
                }
                .buttonStyle(.row).disabled(isWorking) }
            }
            Note(services.googleAccounts.isEmpty
                ? "Optional and read only. You’ll see what is read before you sign in."
                : isWatched
                ? "Read only. Gmail is also checked on its own, because you turned that on in Mail. Only small facts are kept, for up to 30 days."
                : "Read only. It’s searched when you ask, all accounts at once, and never copied to the index.")
        }
        .confirmationDialog(
            "Disconnect \(ending?.name ?? "")?", isPresented: Binding(get: { ending != nil }, set: { if !$0 { ending = nil } }),
            titleVisibility: .visible, presenting: ending
        ) { ending in
            Button("Disconnect", role: .destructive) { disconnect(ending) }
        } message: { ending in
            let isLast = ending.source == nil || services.googleAccounts.first { $0.email == ending.account }?.sources.count == 1
            Text("Conversations and results that used it are deleted."
                + (isLast ? "" : " Google keeps listing this permission until you disconnect the account’s other services too."))
        }
        .sheet(item: $connecting) { GoogleConnectView(offered: $0.sources, account: $0.account?.email) }
    }

    private func service(_ source: SourceKind) -> some View {
        let used = services.googleAccounts.filter { $0.sources.contains(source) }, others = services.googleAccounts.filter { !$0.sources.contains(source) }
        let problems = used.compactMap { account in services.googleProblems[.init(source, account.email)].map { used.count > 1 ? "\(account.email): \($0)" : $0 } }
        return ItemRow(
            title: source.name, detail: problems.isEmpty ? (used.isEmpty ? "Read only" : used.map(\.email).joined(separator: ", ")) : problems.joined(separator: " "),
            leading: RowSymbol(source.symbol)
        ) {
            if used.isEmpty, others.count < 2 {
                Button("Connect") { connecting = Connecting(account: others.first, sources: [source]) }
                    .buttonStyle(.soft).disabled(isWorking).accessibilityLabel("Connect \(source.name)")
            } else {
                Menu("Options for \(source.name)", systemImage: "ellipsis") {
                    ForEach(others) { account in Button("Connect \(account.email)", systemImage: "plus") { connecting = Connecting(account: account, sources: [source]) } }
                    Button("Connect Another Account", systemImage: "person.badge.plus") { connecting = Connecting(account: nil, sources: [source]) }
                    ForEach(used) { account in Button("Disconnect \(account.email)", role: .destructive) { ending = Ending(account: account.email, source: source) } }
                }
                .labelStyle(.iconOnly).frame(width: 44, height: 44).contentShape(.rect).disabled(isWorking)
            }
        }
        .problem(!problems.isEmpty)
    }

    private func disconnect(_ ending: Ending) {
        isWorking = true
        Task {
            defer { isWorking = false }
            do {
                let isConfirmed = if let source = ending.source {
                    try await services.disconnectGoogle(.init(source, ending.account))
                } else { try await services.disconnectGoogle(ending.account) }
                if !isConfirmed {
                    model.alert = "Disconnected here, but Google didn’t confirm it. You can also remove AI Thing at myaccount.google.com/connections."
                }
            } catch { model.fail("\(ending.name) couldn’t be disconnected.", error) }
        }
    }
}

/// An account and what of it is used here.
private struct AccountRow: View {
    let account: Google.Account
    let sources: [SourceKind]
    let problems: [String]
    let isWorking: Bool
    let connect: ([SourceKind]) -> Void
    /// Nil for the whole account.
    let disconnect: (SourceKind?) -> Void

    var body: some View {
        let used = sources.filter(account.sources.contains), rest = sources.filter { !account.sources.contains($0) }
        ItemRow(
            title: account.email,
            detail: problems.isEmpty ? (used.isEmpty ? "Not used here" : used.map(\.name).formatted(.list(type: .and))) : problems.joined(separator: " ")
        ) {
            Menu("Options for \(account.email)", systemImage: "ellipsis") {
                ForEach(rest, id: \.self) { source in Button("Connect \(source.name)", systemImage: source.symbol) { connect([source]) } }
                ForEach(used, id: \.self) { source in Button("Disconnect \(source.name)", role: .destructive) { disconnect(source) } }
                if account.sources.count > 1 { Button("Disconnect Whole Account", role: .destructive) { disconnect(nil) } }
            }
            .labelStyle(.iconOnly).frame(width: 44, height: 44).contentShape(.rect).disabled(isWorking)
        }
        .problem(!problems.isEmpty)
    }
}

/// Says what is read, when and where it goes, right before Google's own consent page.
struct GoogleConnectView: View {
    @Environment(AppModel.self) private var model
    @Environment(Services.self) private var services
    @Environment(\.dismiss) private var dismiss
    let offered: [SourceKind]
    /// The account to add services to. Nil for a new one.
    var account: String?
    @State private var chosen: Set<SourceKind> = []
    @State private var clientID = ""
    @State private var isWorking = false
    @State private var problem: String?

    private var client: Google.ClientID? { Google.builtInClient ?? Google.ClientID(clientID) }

    var body: some View {
        SheetPage(
            title: offered.count == 1 ? "Connect \(offered[0].name)" : "Connect Google",
            detail: "Read only. AI Thing can’t send, change or delete anything in your Google account."
                + (account == nil ? "" : " Google will also ask again for what \(account!) already allows."),
            canClose: !isWorking
        ) {
            GroupTitle("What is read")
            CardGroup {
                ForEach(offered, id: \.self) { source in
                    if offered.count == 1 { ItemRow(title: source.name, detail: source.reads, leading: RowSymbol(source.symbol)).lines(6) } else {
                        Toggle(isOn: Binding(
                            get: { chosen.contains(source) }, set: { if $0 { chosen.insert(source) } else { chosen.remove(source) } })
                        ) { ItemRow(title: source.name, detail: source.reads, leading: RowSymbol(source.symbol)).lines(6) }
                            .themedSwitch()
                    }
                }
            }
            GroupTitle("Good to know")
            CardGroup {
                point("When", "When you ask a question, run a Thing that searches Google, check your mail, or look at an item from it.", "clock")
                point("What Google receives", "The search, which can include words from your conversation. AI Thing’s developer never sees any of it.", "arrow.up.right")
                point("Who reads the results", "Only the model on this iPhone. They’re never sent to ChatGPT or a server you added, and never used to train a model.", "iphone")
                point("What is kept", "No copy or index. Answers stay in your conversations for up to 30 days, and are deleted when you disconnect.", "tray")
                point("Be careful", "A message, file or invitation can contain text meant to mislead an AI. AI Thing leaves out what it recognizes, but can’t catch everything. Check important answers.", "exclamationmark.shield")
            }
            if Google.builtInClient == nil { setup }
            Note("AI Thing’s use of information received from Google APIs follows the [Google API Services User Data Policy](https://developers.google.com/terms/api-services-user-data-policy), including the Limited Use requirements. AI Thing isn’t affiliated with Google.")
        } bottom: {
            if let problem { Problem(problem) }
            Button(action: connect) {
                if isWorking { ProgressView().frame(maxWidth: .infinity) } else { Text("Agree and Continue with Google") }
            }
            .buttonStyle(.main).disabled(isWorking || client == nil || chosen.isEmpty)
        }
        .onAppear {
            clientID = model.settings.googleClientID
            chosen = Set(offered)
        }
        .appAlert()
    }

    @ViewBuilder private var setup: some View {
        GroupTitle("Your Google client")
        CardGroup {
            Link(destination: Google.personalSetup) { LinkRow(title: "Create a Client ID", isStrong: true) }
            LabeledContent("Bundle ID") { Text(Bundle.main.bundleIdentifier ?? "").textSelection(.enabled) }.font(.subheadline).frame(minHeight: 50)
            TextField("Client ID", text: $clientID, prompt: Text(verbatim: "….apps.googleusercontent.com"))
                .textInputAutocapitalization(.never).autocorrectionDisabled().frame(minHeight: 50)
        }
        if !clientID.isEmpty, client == nil { Problem("A client ID ends in .apps.googleusercontent.com.").padding(.top, 10) }
        Note("This build of AI Thing has no Google client of its own, so it needs yours. On Google’s page, choose iOS, enter the bundle ID, and keep “Use this client for an AI-powered agent” on. It works only for the account that made it.")
    }

    private func point(_ title: String, _ text: String, _ symbol: String) -> some View {
        ItemRow(title: title, detail: text, leading: RowSymbol(symbol)).lines(8).accessibilityElement(children: .combine)
    }

    private func connect() {
        Usage.tap("connect_google", on: "connect")
        guard let client else { return }
        isWorking = true
        problem = nil
        if Google.builtInClient == nil { model.update { $0.googleClientID = client.rawValue } }
        Task {
            defer { isWorking = false }
            do {
                let problems = try await services.connectGoogle(chosen, account: account, client: client)
                dismiss()
                if !problems.isEmpty {
                    model.alert = problems.sorted { $0.key.name < $1.key.name }
                        .map { "\($0.key.name) wasn’t connected. \($0.value)" }.joined(separator: "\n")
                }
            } catch { problem = error.localizedDescription }
        }
    }
}

private extension SourceKind {
    /// What a Google service lets the app read.
    var reads: String {
        switch self {
        case .gmail: "Subjects, senders, dates, text and attachment names of messages that match."
        case .googleCalendar: "Titles, times, places, notes and guests’ replies, from the calendars in your list. Home shows today’s events."
        case .googleDrive: "Names, dates, owners and text of files that match."
        case .googleTasks: "Titles, notes and dates of your tasks."
        case .googleContacts: "Names and email addresses that match, when you ask for one."
        default: ""
        }
    }
}

#Preview("Connect") { GoogleConnectView(offered: [.gmail]).previewed() }
#Preview("Connect, dark") { GoogleConnectView(offered: [.googleCalendar, .googleTasks]).previewed().preferredColorScheme(.dark) }
#Preview("Accounts") { Page(title: "Mail") { GoogleGroup(sources: [.gmail]) }.previewed() }

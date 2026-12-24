import AIThingCore
import SwiftUI

/// The Google accounts that a Thing uses: which services of each are connected, what went
/// wrong, and how to end it.
struct GoogleSection: View {
    @Environment(AppModel.self) private var model
    @Environment(Services.self) private var services
    let sources: [SourceKind]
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

    var body: some View {
        ForEach(services.googleAccounts) { account in
            let connected = sources.filter(account.sources.contains), rest = sources.filter { !account.sources.contains($0) }
            Section {
                ForEach(connected, id: \.self) { row($0, account.email) }
                if !rest.isEmpty {
                    Button("Connect \(rest.count == 1 ? rest[0].name : "More")") { connecting = Connecting(account: account, sources: rest) }
                }
                if !connected.isEmpty {
                    Button("Disconnect", role: .destructive) {
                        ending = Ending(account: account.email, source: connected.count == 1 ? connected[0] : nil)
                    }
                    .disabled(isWorking)
                }
            } header: { Text(account.email).textCase(nil) }
        }
        Section {
            Button(services.googleAccounts.isEmpty ? "Connect \(sources.count == 1 ? sources[0].name : "Google")" : "Add a Google Account") {
                connecting = Connecting(account: nil, sources: sources)
            }
        } header: { if services.googleAccounts.isEmpty { Text("Google") } } footer: {
            Text(services.googleAccounts.isEmpty
                ? "Optional. You’ll see what is read before you sign in."
                : "Searched when you ask, all accounts at once. Nothing is copied to the index.")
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

    private func row(_ source: SourceKind, _ account: String) -> some View {
        let problem = services.googleProblems[.init(source, account)]
        return Label {
            VStack(alignment: .leading, spacing: 2) {
                Text(source.name)
                Text(problem ?? "Read only").font(.subheadline)
                    .foregroundStyle(problem == nil ? AnyShapeStyle(.secondaryText) : AnyShapeStyle(.orange))
            }
        } icon: { Image(systemName: source.symbol) }
            .swipeActions { Button("Disconnect", role: .destructive) { ending = Ending(account: account, source: source) } }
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
            } catch { model.alert = "\(ending.name) couldn’t be disconnected. \(error.localizedDescription)" }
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
        case .photos, .files, .nativeCalendar: ""
        }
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
        NavigationStack {
            ThemedForm {
                Section {
                    ForEach(offered, id: \.self) { source in
                        Toggle(isOn: Binding(
                            get: { chosen.contains(source) },
                            set: { if $0 { chosen.insert(source) } else { chosen.remove(source) } })
                        ) {
                            Label {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(source.name)
                                    Text(source.reads).font(.subheadline).foregroundStyle(.secondaryText)
                                }
                            } icon: { Image(systemName: source.symbol) }
                        }
                    }
                } header: { Text("What Is Read") } footer: {
                    Text("AI Thing can’t send, change or delete anything in your Google account."
                        + (account == nil ? "" : " Google will also ask again for what \(account!) already allows."))
                }
                Section {
                    point("When", "When you ask a question, run a Thing that searches Google, check your mail, or look at an item from it.", "clock")
                    point("What Google receives", "The search, which can include words from your conversation. AI Thing’s developer receives nothing.", "arrow.up.right")
                    point("Who reads the results", "Only the model on this iPhone. They’re never sent to ChatGPT or a server you added, and never used to train a model.", "iphone")
                    point("What is kept", "No copy or index. Answers stay in your conversations for up to 30 days, and are deleted when you disconnect.", "tray")
                    point("Be careful", "A message, file or invitation can contain text meant to mislead an AI. AI Thing leaves out what it recognizes, but can’t catch everything. Check important answers.", "exclamationmark.shield")
                }
                if Google.builtInClient == nil { setup }
                if let problem {
                    Section { Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(.orange) }
                }
                Section {
                    Button(isWorking ? "Connecting" : "Agree and Continue with Google", action: connect)
                        .disabled(isWorking || client == nil || chosen.isEmpty)
                } footer: {
                    Text("AI Thing’s use of information received from Google APIs follows the [Google API Services User Data Policy](https://developers.google.com/terms/api-services-user-data-policy), including the Limited Use requirements. AI Thing isn’t affiliated with Google.")
                }
            }
            .navigationTitle(offered.count == 1 ? "Connect \(offered[0].name)" : "Connect Google")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.disabled(isWorking) } }
            .onAppear {
                clientID = model.settings.googleClientID
                chosen = Set(offered)
            }
            .interactiveDismissDisabled(isWorking)
        }
    }

    private var setup: some View {
        Section {
            Link("Create a Client ID", destination: Google.personalSetup)
            LabeledContent("Bundle ID") {
                Text(Bundle.main.bundleIdentifier ?? "").textSelection(.enabled)
            }
            TextField("Client ID", text: $clientID, prompt: Text(verbatim: "….apps.googleusercontent.com"))
                .textInputAutocapitalization(.never).autocorrectionDisabled()
            if !clientID.isEmpty, client == nil {
                Text("A client ID ends in .apps.googleusercontent.com.").font(.subheadline).foregroundStyle(.orange)
            }
        } header: {
            Text("Your Google Client")
        } footer: {
            Text("This build of AI Thing has no Google client of its own, so it needs yours. On Google’s page, choose iOS, enter the bundle ID, and keep “Use this client for an AI-powered agent” on. It works only for the account that made it.")
        }
    }

    private func point(_ title: String, _ text: String, _ symbol: String) -> some View {
        Label {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(text).font(.subheadline).foregroundStyle(.secondaryText)
            }
        } icon: { Image(systemName: symbol) }
            .accessibilityElement(children: .combine)
    }

    private func connect() {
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

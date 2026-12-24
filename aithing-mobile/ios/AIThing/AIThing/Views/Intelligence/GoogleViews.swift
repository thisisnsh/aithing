import AIThingCore
import SwiftUI

/// One Google source: who it's connected to, what went wrong, and how to end it.
struct GoogleSection: View {
    @Environment(AppModel.self) private var model
    @Environment(Services.self) private var services
    let source: SourceKind
    @State private var isConnecting = false
    @State private var isConfirming = false
    @State private var isWorking = false

    var body: some View {
        Section {
            if let account = services.googleAccounts[source] {
                LabeledContent("Account", value: account)
                LabeledContent("Access", value: "Read only")
                if let problem = services.googleProblems[source] {
                    Label(problem, systemImage: "exclamationmark.triangle").font(.subheadline).foregroundStyle(.orange)
                }
                Button("Disconnect", role: .destructive) { isConfirming = true }
                    .disabled(isWorking)
                    .confirmationDialog("Disconnect \(source.name)?", isPresented: $isConfirming, titleVisibility: .visible) {
                        Button("Disconnect", role: .destructive, action: disconnect)
                    } message: {
                        Text("Conversations and results that used \(source.name) are deleted. If your other Google connection uses the same account, you may need to connect it again.")
                    }
            } else {
                Button("Connect \(source.name)") { isConnecting = true }
            }
        } header: {
            Text(source.name)
        } footer: {
            Text(services.googleAccounts[source] == nil
                ? "Optional. You’ll see what is read before you sign in."
                : "Searched when you ask. Nothing is copied to the index.")
        }
        .sheet(isPresented: $isConnecting) { GoogleConnectView(source: source) }
    }

    private func disconnect() {
        isWorking = true
        Task {
            defer { isWorking = false }
            do {
                if try await !services.disconnectGoogle(source) {
                    model.alert = "Disconnected here, but Google didn’t confirm it. You can also remove AI Thing at myaccount.google.com/connections."
                }
            } catch { model.alert = "\(source.name) couldn’t be disconnected. \(error.localizedDescription)" }
        }
    }
}

/// Says what is read, when and where it goes, right before Google's own consent page.
private struct GoogleConnectView: View {
    @Environment(AppModel.self) private var model
    @Environment(Services.self) private var services
    @Environment(\.dismiss) private var dismiss
    let source: SourceKind
    @State private var clientID = ""
    @State private var isWorking = false
    @State private var problem: String?

    private var client: Google.ClientID? { Google.builtInClient ?? Google.ClientID(clientID) }

    private var reads: String {
        source == .gmail
            ? "Subjects, senders, dates and text of messages that match what you ask. It can’t send, change or delete mail."
            : "Titles, times, places, notes and guests’ replies for events, from the calendars in your list. It can’t change them."
    }

    private var moment: String {
        source == .gmail
            ? "When you ask a question in Ask, run a Thing that searches Gmail, or look at an item from it."
            : "When you ask a question in Ask, run a Thing that searches Google Calendar, or look at an item from it. Home also shows today’s events."
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    point("What is read", reads, "eye")
                    point("When", moment, "clock")
                    point("What Google receives", "The search, which can include words from your conversation. AI Thing’s developer receives nothing.", "arrow.up.right")
                    point("Who reads the results", "Only the model on this iPhone. They’re never sent to ChatGPT or a server you added, and never used to train a model.", "iphone")
                    point("What is kept", "No copy or index. Answers stay in your conversations for up to 30 days, and are deleted when you disconnect.", "tray")
                    point("Be careful", "A message or invitation can contain text meant to mislead an AI. AI Thing leaves out what it recognizes, but can’t catch everything. Check important answers.", "exclamationmark.shield")
                }
                if Google.builtInClient == nil { setup }
                if let problem {
                    Section { Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(.orange) }
                }
                Section {
                    Button(isWorking ? "Connecting" : "Agree and Continue with Google", action: connect)
                        .disabled(isWorking || client == nil)
                } footer: {
                    Text("AI Thing’s use of information received from Google APIs follows the [Google API Services User Data Policy](https://developers.google.com/terms/api-services-user-data-policy), including the Limited Use requirements. AI Thing isn’t affiliated with Google.")
                }
            }
            .navigationTitle("Connect \(source.name)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.disabled(isWorking) } }
            .onAppear { clientID = model.settings.googleClientID }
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
                Text(text).font(.subheadline).foregroundStyle(.secondary)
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
                try await services.connectGoogle(source, client: client)
                dismiss()
            } catch { problem = error.localizedDescription }
        }
    }
}

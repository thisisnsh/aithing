import AIThingCore
import SwiftUI

/// Everything the app can be connected to: sources on this iPhone, Google and models elsewhere.
struct ConnectionsPage: View {
    @Environment(AppModel.self) private var model
    @Environment(Router.self) private var router
    @State private var editing: Provider?

    var body: some View {
        Page(title: "Connections", detail: "All optional. Each one is used only where you choose it.") {
            CardGroup {
                ForEach(model.connectors.map(\.source), id: \.self) { source in
                    let owner = Things.registry.contracts.first { $0.sources.contains(source) }
                    let state = model.authorizations[source] ?? .notRequested
                    Button { if let owner { router.push(.thing(owner.id)) } } label: {
                        ItemRow(title: source.name, detail: "On this iPhone", leading: RowSymbol(source.symbol)) {
                            HStack(spacing: 13) {
                                Text(model.scope.readableSources.contains(source) ? "On" : state.recovery == .request || state.canRead ? "Off" : state.label)
                                    .font(.subheadline).foregroundStyle(.secondaryText)
                                Chevron()
                            }
                        }
                    }
                    .buttonStyle(.row).accessibilityHint("Opens \(owner?.name ?? source.name)")
                }
            }
            GoogleGroup(sources: SourceKind.allCases.filter(\.isLive), isByService: true)
            GroupTitle("Models elsewhere")
            CardGroup {
                ChatGPTRow()
                ForEach(model.settings.providers.filter { $0.kind != .chatGPT }) { provider in
                    Button { editing = provider } label: {
                        ItemRow(
                            title: provider.name, detail: "\(provider.environment.label), \(provider.baseURL.host() ?? "")", leading: RowSymbol(provider.environment.symbol)
                        ) {
                            HStack(spacing: 13) {
                                Text(provider.isEnabled ? "On" : "Off").font(.subheadline).foregroundStyle(.secondaryText)
                                Chevron()
                            }
                        }
                    }
                    .buttonStyle(.row)
                }
                Menu {
                    Button("Ollama") {
                        editing = Provider(kind: .ollama, name: "Ollama", baseURL: URL(string: "http://192.168.1.20:11434/v1")!, environment: .selfHosted)
                    }
                    Button("Another Server") { editing = Provider(kind: .openAICompatible, name: "", baseURL: URL(string: "https://")!, environment: .cloud) }
                } label: { LinkRow(title: "Add a server", symbol: "plus", isStrong: true, hasChevron: false) }
                    .buttonStyle(.plain)
            }
            Note("These can’t see your photos, files, events, mail or contacts. You approve anything you attach. Servers have to follow the OpenAI chat format.")
        }
        .sheet(item: $editing) { ServerEditor(provider: $0) }
    }
}

private struct ChatGPTRow: View {
    @Environment(AppModel.self) private var model
    @Environment(Services.self) private var services
    @Environment(\.openURL) private var openURL
    @State private var isWorking = false
    @State private var isConfirming = false
    @State private var problem: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            let account = services.chatGPTAccount
            ItemRow(
                title: "ChatGPT", detail: account == nil ? "Beta. Uses your plan’s limits" : [account?.email, "\(models.count) models"].compactMap(\.self).joined(separator: ", "),
                leading: RowSymbol("cloud")
            ) {
                if isWorking { ProgressView() } else if account == nil {
                    Button("Connect") { Usage.tap("connect_chatgpt", on: "connections"); isConfirming = true }.buttonStyle(.soft).accessibilityLabel("Connect ChatGPT")
                } else {
                    Menu("Options for ChatGPT", systemImage: "ellipsis") {
                        Button("Manage Usage", systemImage: "arrow.up.forward") { Usage.tap("manage_usage", on: "connections"); openURL(ChatGPT.manageUsage) }
                        Button("Disconnect", role: .destructive, action: disconnect)
                    }
                    .labelStyle(.iconOnly).foregroundStyle(.ink).frame(minWidth: 44, minHeight: 44).contentShape(.rect)
                }
            }
            if let problem { Problem(problem).padding(.bottom, 14) }
        }
        .confirmationDialog("Continue with ChatGPT?", isPresented: $isConfirming, titleVisibility: .visible) {
            Button("Continue") { work { try await services.connectChatGPT() } }
        } message: {
            Text("You’ll sign in on OpenAI’s page. Messages you send to ChatGPT go to OpenAI and count toward your plan’s limits. AI Thing isn’t affiliated with OpenAI.")
        }
    }

    private var models: [Provider.RemoteModel] { model.settings.providers.first { $0.id == ChatGPT.providerID }?.models ?? [] }

    private func disconnect() {
        work {
            if try await !services.disconnectChatGPT() {
                problem = "Disconnected here, but OpenAI didn’t confirm it. You can also remove AI Thing in ChatGPT’s settings."
            }
        }
    }

    private func work(_ action: @escaping () async throws -> Void) {
        isWorking = true
        problem = nil
        Task {
            defer { isWorking = false }
            do { try await action() } catch { problem = error.localizedDescription }
        }
    }
}

/// The address of a server, its models, and whether to use it.
private struct ServerEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(Services.self) private var services
    @Environment(\.dismiss) private var dismiss
    @State var provider: Provider
    @State private var address = ""
    @State private var key = ""
    @State private var hasSavedKey = false
    @State private var manualModel = ""
    @State private var status: String?
    @State private var problem: String?
    @State private var isWorking = false
    @State private var agrees = false
    @State private var isRemoving = false

    private var isNew: Bool { !model.settings.providers.contains { $0.id == provider.id } }
    private var checked: Result<(URL, EndpointPolicy.Transport), any Error> {
        Result {
            guard let url = URL(string: address.trimmingCharacters(in: .whitespaces)) else { throw EndpointPolicy.Rejection.invalid }
            return (url, try EndpointPolicy.check(url))
        }
    }

    var body: some View {
        SheetPage(title: isNew ? "Add a server" : provider.name, detail: "It needs to follow the OpenAI chat format.") {
            CardGroup {
                TextField("Name", text: $provider.name, prompt: prompt("Name")).frame(minHeight: 52)
                TextField("Address", text: $address, prompt: prompt("Address"))
                    .textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL).frame(minHeight: 52)
                SecureField("API key", text: $key, prompt: prompt(hasSavedKey ? "Key saved. Enter a new one to replace it" : "API key, if needed")).frame(minHeight: 52)
                choice("Runs on", provider.environment == .selfHosted ? "Your server" : "Someone else’s service") {
                    Picker("Runs on", selection: $provider.environment) {
                        Text("Your server").tag(ExecutionEnvironment.selfHosted)
                        Text("Someone else’s service").tag(ExecutionEnvironment.cloud)
                    }
                }
                choice("Give up after", wait(provider.timeout)) {
                    Picker("Give up after", selection: $provider.timeout) { ForEach([30.0, 60, 180, 600], id: \.self) { Text(wait($0)).tag($0) } }
                }
            }
            switch checked {
            case .success((_, .unencryptedLocal)): Problem("This address isn’t encrypted. Anyone on the same network could read your messages.").padding(.top, 12)
            case .success: Note("The address usually ends in /v1. Your key is kept in the Keychain on this iPhone.")
            case .failure(let error): Note("\(error.localizedDescription)")
            }
            models
            CardGroup {
                SwitchRow(title: "Use in Ask", detail: "What you send to it leaves this iPhone and goes to \((try? checked.get())?.0.host() ?? "the server").", isOn: $agrees)
            }
            .padding(.top, 24)
            if !isNew { Button("Remove This Server") { isRemoving = true }.buttonStyle(.softDelete).padding(.top, 24) }
        } bottom: {
            if let problem { Problem(problem).frame(maxWidth: .infinity, alignment: .leading) }
            Button("Save", action: save).buttonStyle(.main).disabled(provider.name.allSatisfy(\.isWhitespace) || (try? checked.get()) == nil)
        }
        .confirmationDialog("Remove “\(provider.name)”?", isPresented: $isRemoving, titleVisibility: .visible) {
            Button("Remove", role: .destructive) {
                model.removeProvider(provider.id)
                dismiss()
            }
        } message: { Text("Its key is deleted too. Chats with it stay, but can’t go on.") }
        .onAppear {
            address = provider.baseURL.absoluteString
            agrees = provider.isEnabled
            hasSavedKey = Keychain.read("key.\(provider.id)") != nil
        }
    }

    @ViewBuilder private var models: some View {
        GroupTitle("Models")
        CardGroup {
            ForEach($provider.models) { $model in
                HStack(spacing: 4) {
                    SwitchRow(title: model.name, detail: "Can look at photos", isOn: Binding(
                        get: { model.capabilities.contains(.vision) },
                        set: { if $0 { model.capabilities.insert(.vision) } else { model.capabilities.remove(.vision) } }))
                    Button("Remove \(model.name)", systemImage: "xmark") { provider.models.removeAll { $0.id == model.id } }
                        .labelStyle(.iconOnly).font(.footnote.weight(.semibold)).foregroundStyle(.secondaryText).frame(width: 44, height: 44).contentShape(.rect).buttonStyle(.row)
                }
            }
            HStack {
                TextField("Add a model by name", text: $manualModel, prompt: prompt("Add a model by name")).textInputAutocapitalization(.never).autocorrectionDisabled()
                Button("Add") {
                    let name = manualModel.trimmingCharacters(in: .whitespaces)
                    if !provider.models.contains(where: { $0.id == name }) { provider.models.append(.init(id: name)) }
                    manualModel = ""
                }
                .buttonStyle(.soft).disabled(manualModel.allSatisfy(\.isWhitespace))
            }
            .frame(minHeight: 60)
        }
        HStack(spacing: 12) {
            Button("Find Models", action: findModels).buttonStyle(.soft).disabled(isWorking || (try? checked.get()) == nil)
            if isWorking { ProgressView() }
            if let status { Text(status).font(.footnote).foregroundStyle(.secondaryText) }
        }
        .padding(.top, 12)
        Note("Servers don’t say which models accept photos, so turn it on for the ones that do. You still approve every photo.")
    }

    private func prompt(_ text: LocalizedStringKey) -> Text { Text(text).foregroundStyle(.secondaryText) }
    private func wait(_ seconds: Double) -> String { Duration.seconds(seconds).formatted(.units(width: .wide)) }

    private func choice(_ title: String, _ value: String, @ViewBuilder content: () -> some View) -> some View {
        Menu { content() } label: { LinkRow(title: title, value: value) }.buttonStyle(.plain).accessibilityValue(value)
    }

    private var enteredKey: String? { key.isEmpty ? nil : key }

    private func findModels() {
        Usage.tap("find_models", on: "server")
        guard let (url, _) = try? checked.get() else { return }
        provider.baseURL = url
        isWorking = true
        status = "Looking"
        Task {
            defer { isWorking = false }
            do {
                let found = try await services.client(provider, key: enteredKey).models()
                // Keeps what the user said about models that are still there.
                provider.models = found.map { model in provider.models.first { $0.id == model.id } ?? model }
                status = found.isEmpty ? "The server has no models." : "Found \(found.count)."
            } catch { status = error.localizedDescription }
        }
    }

    private func save() {
        Usage.tap("save_server", on: "server")
        guard let (url, _) = try? checked.get() else { return }
        do {
            // A key belongs to the server it was entered for.
            if let old = model.settings.providers.first(where: { $0.id == provider.id }), old.baseURL.host() != url.host(), key.isEmpty {
                try Keychain.write(nil, "key.\(provider.id)")
            }
            if let enteredKey { try Keychain.write(Data(enteredKey.utf8), "key.\(provider.id)") }
            provider.baseURL = url
            provider.isEnabled = agrees
            model.saveProvider(provider)
            dismiss()
        } catch { problem = error.localizedDescription }
    }
}

#Preview("Connections") { NavigationStack { ConnectionsPage() }.previewed() }
#Preview("Connections, dark") { NavigationStack { ConnectionsPage() }.previewed().preferredColorScheme(.dark) }
#Preview("Server") {
    ServerEditor(provider: Provider(kind: .ollama, name: "Mac Studio", baseURL: URL(string: "http://192.168.1.20:11434/v1")!, environment: .selfHosted, models: [.init(id: "llama")])).previewed()
}

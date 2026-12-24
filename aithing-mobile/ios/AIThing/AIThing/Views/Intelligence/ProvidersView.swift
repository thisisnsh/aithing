import AIThingCore
import SwiftUI

struct ProvidersView: View {
    @Environment(AppModel.self) private var model
    @Environment(Services.self) private var services
    @State private var editing: Provider?

    var body: some View {
        ThemedList {
            ChatGPTSection()
            Section {
                ForEach(model.settings.providers.filter { $0.kind != .chatGPT }) { provider in
                    Button { editing = provider } label: {
                        LabeledContent {
                            Text(provider.isEnabled ? provider.environment.label : "Off")
                        } label: {
                            Text(provider.name)
                            Text(provider.baseURL.absoluteString)
                        }
                    }
                    .tint(.primary)
                    .swipeActions { Button("Remove", role: .destructive) { model.removeProvider(provider.id) } }
                }
                Button("Add Ollama", systemImage: "plus") {
                    editing = Provider(
                        kind: .ollama, name: "Ollama", baseURL: URL(string: "http://192.168.1.20:11434/v1")!, environment: .selfHosted)
                }
                Button("Add Another Server", systemImage: "plus") {
                    editing = Provider(
                        kind: .openAICompatible, name: "", baseURL: URL(string: "https://")!, environment: .cloud)
                }
            } header: {
                Text("Servers")
            } footer: {
                Text("Works with servers that follow the OpenAI chat format. Models there can’t see your photos, files, events or memories.")
            }
        }
        .navigationTitle("Connections")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $editing) { ProviderEditor(provider: $0) }
    }
}

private struct ChatGPTSection: View {
    @Environment(Services.self) private var services
    @Environment(AppModel.self) private var model
    @State private var isWorking = false
    @State private var isConfirming = false
    @State private var problem: String?

    var body: some View {
        Section {
            if let account = services.chatGPTAccount {
                LabeledContent("Account", value: account.email ?? "Connected")
                let models = model.settings.providers.first { $0.id == ChatGPT.providerID }?.models ?? []
                LabeledContent("Models", value: "\(models.count)")
                Link("Manage Usage", destination: ChatGPT.manageUsage)
                Button("Disconnect", role: .destructive) {
                    work {
                        if try await !services.disconnectChatGPT() {
                            problem = "Disconnected here, but OpenAI didn’t confirm it. You can also remove AI Thing in ChatGPT’s settings."
                        }
                    }
                }
                .disabled(isWorking)
            } else {
                Button("Continue with ChatGPT") { isConfirming = true }
                    .disabled(isWorking)
                    .confirmationDialog("Continue with ChatGPT?", isPresented: $isConfirming, titleVisibility: .visible) {
                        Button("Continue") { work { try await services.connectChatGPT() } }
                    } message: {
                        Text("You’ll sign in on OpenAI’s page. Messages you send to ChatGPT models go to OpenAI and count toward your plan’s limits.")
                    }
            }
            if let problem { Label(problem, systemImage: "exclamationmark.triangle").font(.subheadline).foregroundStyle(.orange) }
        } header: {
            Text("ChatGPT (Beta)")
        } footer: {
            Text("Optional. Uses your ChatGPT plan in Ask. AI Thing isn’t affiliated with OpenAI.")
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

private struct ProviderEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(Services.self) private var services
    @Environment(\.dismiss) private var dismiss
    @State var provider: Provider
    @State private var address = ""
    @State private var key = ""
    @State private var hasSavedKey = false
    @State private var manualModel = ""
    @State private var status: String?
    @State private var isWorking = false
    @State private var agrees = false

    private var checkedURL: Result<(URL, EndpointPolicy.Transport), any Error> {
        Result {
            guard let url = URL(string: address.trimmingCharacters(in: .whitespaces)) else { throw EndpointPolicy.Rejection.invalid }
            return (url, try EndpointPolicy.check(url))
        }
    }

    var body: some View {
        NavigationStack {
            ThemedForm {
                Section {
                    TextField("Name", text: $provider.name)
                    TextField("Address", text: $address)
                        .textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL)
                    SecureField(hasSavedKey ? "Key saved. Enter a new one to replace it" : "API key, if needed", text: $key)
                    Picker("Give up after", selection: $provider.timeout) {
                        ForEach([30.0, 60, 180, 600], id: \.self) { seconds in
                            Text(Duration.seconds(seconds).formatted(.units(width: .wide))).tag(seconds)
                        }
                    }
                    Picker("Runs on", selection: $provider.environment) {
                        Text("Your server").tag(ExecutionEnvironment.selfHosted)
                        Text("Someone else’s service").tag(ExecutionEnvironment.cloud)
                    }
                } footer: {
                    switch checkedURL {
                    case .success((_, .unencryptedLocal)):
                        Text("This address isn’t encrypted. Anyone on the same network could read your messages.")
                    case .success: Text("The address usually ends in /v1. Your key is kept in the Keychain on this iPhone.")
                    case .failure(let error): Text(error.localizedDescription)
                    }
                }
                Section {
                    Button("Find Models") { findModels() }.disabled(isWorking || (try? checkedURL.get()) == nil)
                    if let status { Text(status).font(.subheadline).foregroundStyle(.secondaryText) }
                    ForEach($provider.models) { $model in
                        Toggle(isOn: Binding(
                            get: { model.capabilities.contains(.vision) },
                            set: { if $0 { model.capabilities.insert(.vision) } else { model.capabilities.remove(.vision) } })
                        ) {
                            Text(model.name)
                            Text("Can look at photos")
                        }
                    }
                    .onDelete { provider.models.remove(atOffsets: $0) }
                    HStack {
                        TextField("Add a model by name", text: $manualModel)
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                        Button("Add") {
                            let name = manualModel.trimmingCharacters(in: .whitespaces)
                            if !provider.models.contains(where: { $0.id == name }) { provider.models.append(.init(id: name)) }
                            manualModel = ""
                        }
                        .disabled(manualModel.allSatisfy(\.isWhitespace))
                    }
                } header: { Text("Models") } footer: {
                    Text("Servers don’t say which models accept photos. Turn it on for the ones that do. You still approve every photo before it’s sent.")
                }
                Section {
                    Toggle("Use in Ask", isOn: $agrees)
                } footer: {
                    Text("Messages you send to these models leave this iPhone and go to \((try? checkedURL.get())?.0.host() ?? "the server").")
                }
            }
            .navigationTitle(provider.name.isEmpty ? "New Server" : provider.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                        .disabled(provider.name.allSatisfy(\.isWhitespace) || (try? checkedURL.get()) == nil)
                }
            }
            .onAppear {
                address = provider.baseURL.absoluteString
                agrees = provider.isEnabled
                hasSavedKey = Keychain.read("key.\(provider.id)") != nil
            }
        }
    }

    private var enteredKey: String? { key.isEmpty ? nil : key }

    private func findModels() {
        guard let (url, _) = try? checkedURL.get() else { return }
        provider.baseURL = url
        isWorking = true
        status = "Looking for models"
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
        guard let (url, _) = try? checkedURL.get() else { return }
        do {
            // A key belongs to the server it was entered for.
            if let old = model.settings.providers.first(where: { $0.id == provider.id }),
               old.baseURL.host() != url.host(), key.isEmpty {
                try Keychain.write(nil, "key.\(provider.id)")
            }
            if let enteredKey { try Keychain.write(Data(enteredKey.utf8), "key.\(provider.id)") }
            provider.baseURL = url
            provider.isEnabled = agrees
            model.saveProvider(provider)
            dismiss()
        } catch { status = error.localizedDescription }
    }
}

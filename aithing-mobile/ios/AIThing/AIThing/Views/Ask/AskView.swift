import AIThingCore
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

struct AskView: View {
    @Environment(Services.self) private var services
    @State private var chat: ChatModel?
    @State private var isShowingHistory = false

    var body: some View {
        NavigationStack {
            Group {
                if let chat {
                    ChatView(chat: chat, startNew: startNew).id(chat.conversation.id)
                } else {
                    Color.clear
                }
            }
            .themed()
            .navigationTitle(chat.map { $0.isEmpty ? "Ask" : $0.conversation.title } ?? "Ask")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Conversations", systemImage: "clock") { isShowingHistory = true }.tipSpot(.askHistory)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("New Conversation", systemImage: "square.and.pencil") { startNew(nil) }
                        .disabled(chat?.isEmpty ?? true)
                }
                ToolbarItem(placement: .topBarTrailing) { SettingsButton() }
            }
            .sheet(isPresented: $isShowingHistory) {
                HistoryView { conversation in
                    chat?.stop()
                    chat = ChatModel(conversation, services: services)
                } onDelete: { id in
                    if chat?.conversation.id == id { startNew(nil) }
                }
            }
        }
        .tips(.ask, isAvailable: !isShowingHistory && chat?.review == nil && chat?.thingRun == nil && chat?.activity == nil)
        .onAppear { if chat == nil { startNew(nil) } }
    }

    private func startNew(_ model: ModelID?) {
        chat?.stop()
        chat = ChatModel(Conversation(model: model), services: services)
    }
}

private struct HistoryView: View {
    @Environment(Services.self) private var services
    @Environment(\.dismiss) private var dismiss
    let open: (Conversation) -> Void
    let onDelete: (Conversation.ID) -> Void
    @State private var conversations: [Conversation] = []

    var body: some View {
        NavigationStack {
            ThemedList {
                ForEach(conversations) { conversation in
                    Button {
                        open(conversation)
                        dismiss()
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(conversation.title).lineLimit(2)
                            Text(conversation.updated.formatted(.relative(presentation: .named)))
                                .font(.subheadline).foregroundStyle(.secondaryText)
                        }
                    }
                    .tint(.primary)
                    .swipeActions {
                        Button("Delete", role: .destructive) {
                            Task {
                                try? await services.library.deleteConversation(conversation.id)
                                onDelete(conversation.id)
                                await load()
                            }
                        }
                    }
                }
            }
            .overlay {
                if conversations.isEmpty {
                    ContentUnavailableView("No Conversations", systemImage: "text.bubble", description: Text("They’re kept on this iPhone."))
                }
            }
            .navigationTitle("Conversations")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .task { await load() }
        }
    }

    private func load() async { conversations = (try? await services.library.conversations()) ?? [] }
}

private struct ChatView: View {
    @Environment(AppModel.self) private var model
    @Environment(Services.self) private var services
    @Bindable var chat: ChatModel
    let startNew: (ModelID?) -> Void
    @State private var text = ""
    @State private var isPickingFile = false
    @State private var isPickingPhotos = false
    @State private var isTakingPhoto = false
    @State private var picked: [PhotosPickerItem] = []
    @State private var switching: ModelID??
    @FocusState private var isFocused: Bool

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 20) {
                if chat.isEmpty { introduction }
                ForEach(chat.messages) { message in
                    MessageView(message: message, isLast: message.id == chat.messages.last?.id && chat.activity != nil,
                        missingAccounts: chat.missingAccounts[message.id] ?? [])
                }
                if let activity = chat.activity, activity != .writing {
                    HStack(spacing: 8) {
                        ProgressView()
                        Text(label(activity)).foregroundStyle(.secondaryText)
                    }
                }
            }
            .padding()
        }
        .defaultScrollAnchor(.bottom, for: .sizeChanges)
        .scrollDismissesKeyboard(.interactively)
        .safeAreaBar(edge: .bottom) { composer }
        .task { await chat.load() }
        .sheet(item: $chat.review) { review in
            DisclosureReview(request: review) { items in
                chat.approve(items, of: review)
                text = ""
            }
        }
        .sheet(item: $chat.thingRun) { run in
            DisclosureReview(request: run.request) { items in
                chat.approve(items, of: run)
                text = ""
            }
        }
        .fileImporter(isPresented: $isPickingFile, allowedContentTypes: [.pdf, .plainText, .commaSeparatedText, .json, .rtf]) { attach($0) }
        .photosPicker(
            isPresented: $isPickingPhotos, selection: $picked, maxSelectionCount: ChatModel.maximumPhotos, matching: .images, photoLibrary: .shared())
        .onChange(of: picked) { _, items in
            guard !items.isEmpty else { return }
            picked = []
            Task { await attach(items) }
        }
        .fullScreenCover(isPresented: $isTakingPhoto) {
            CameraView { data in Task { await chat.attach(photo: data) } }.ignoresSafeArea()
        }
        .confirmationDialog(
            "Start a new conversation?", isPresented: Binding(get: { switching != nil }, set: { if !$0 { switching = nil } }),
            titleVisibility: .visible, presenting: switching
        ) { id in
            Button("Start New Conversation") { startNew(id) }
        } message: { _ in
            Text("Messages aren’t passed between models that run in different places.")
        }
    }

    private func label(_ activity: ChatModel.Activity) -> String {
        switch activity {
        case .thinking: "Thinking"
        case .running(let name): "Running \(name)"
        case .searching(let sources): "Searching \(sources.map(\.name).sorted().formatted(.list(type: .and)))"
        case .writing: "Writing"
        }
    }

    @ViewBuilder private var introduction: some View {
        VStack(alignment: .leading, spacing: 8) {
            if chat.environment != .onDevice {
                Text("A private chat with \(chat.modelName)").font(.title2.bold())
                Text("It can’t see your photos, files, events or memories. It receives only what you type and what you attach and approve.")
                    .foregroundStyle(.secondaryText)
            } else {
                Text("Ask about what’s yours").font(.title2.bold())
                Text(model.scope.readableSources.isEmpty
                    ? "Nothing is connected yet. Turn on a Thing in Intelligence to search your own items."
                    : services.googleAccounts.isEmpty
                        ? "Searches run on this iPhone, and answers list the items they came from."
                        : "Answers are written on this iPhone and list the items they came from. To search your Google account, words from this conversation go to Google.")
                    .foregroundStyle(.secondaryText)
                if chat.local == nil {
                    Text("No language model is installed, so you’ll see matching items without a written answer.")
                        .foregroundStyle(.secondaryText)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Composer

    private var composer: some View {
        VStack(alignment: .leading, spacing: 8) {
            if chat.isModelMissing {
                Label("The model for this conversation isn’t available. Start a new one.", systemImage: "exclamationmark.triangle")
                    .font(.subheadline).foregroundStyle(.orange)
            }
            if chat.cannotSendPhotos {
                Label(
                    "\(chat.modelName) isn’t set up to look at photos. Remove the photo, or pick another model. You can change this in Connections.",
                    systemImage: "exclamationmark.triangle"
                )
                .font(.subheadline).foregroundStyle(.orange)
            }
            // Kept visible, because it goes along with every message until removed.
            ForEach(chat.attachments) { item in
                HStack {
                    if let image = item.image.flatMap(UIImage.init) {
                        Image(uiImage: image).resizable().scaledToFill().frame(width: 44, height: 44)
                            .clipShape(.rect(cornerRadius: 8)).accessibilityHidden(true)
                        Text("Photo")
                    } else {
                        Label(item.text.prefix(60) + "…", systemImage: "paperclip").lineLimit(1)
                    }
                    Spacer()
                    Button("Remove", systemImage: "xmark.circle.fill") { chat.attachments.removeAll { $0.id == item.id } }
                        .labelStyle(.iconOnly).foregroundStyle(.secondaryText)
                }
                .font(.subheadline)
            }
            if chat.isAttaching {
                HStack(spacing: 8) {
                    ProgressView()
                    Text("Reading the photo").foregroundStyle(.secondaryText)
                }
                .font(.subheadline)
            }
            HStack(alignment: .bottom, spacing: 8) {
                Menu("Attach", systemImage: "plus") {
                    Button("Photo Library", systemImage: "photo.on.rectangle") { isPickingPhotos = true }
                    if CameraView.isAvailable { Button("Take Photo", systemImage: "camera") { isTakingPhoto = true } }
                    Button("File", systemImage: "doc") { isPickingFile = true }
                }
                    .labelStyle(.iconOnly).buttonStyle(.glass).buttonBorderShape(.circle)
                    .tipSpot(.askAttach)
                TextField("Ask anything", text: $text, axis: .vertical)
                    .lineLimit(1...6)
                    .focused($isFocused)
                    .padding(.horizontal, 14).padding(.vertical, 9)
                    .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 20))
                    .tipSpot(.askField)
                if chat.activity == nil {
                    Button("Send", systemImage: "arrow.up") {
                        chat.send(text)
                        if chat.review == nil, !chat.isPreparingThing { text = "" }
                    }
                    .labelStyle(.iconOnly).prominentButton().buttonBorderShape(.circle)
                    .disabled(text.allSatisfy(\.isWhitespace) || chat.isModelMissing || chat.isAttaching || chat.cannotSendPhotos)
                } else {
                    Button("Stop", systemImage: "stop.fill") { chat.stop() }
                        .labelStyle(.iconOnly).buttonStyle(.glass).buttonBorderShape(.circle)
                }
            }
            HStack {
                modelPicker.tipSpot(.askModel)
                Spacer()
                if chat.remote?.model.capabilities.contains(.webSearch) == true {
                    Toggle("Web Search", systemImage: "globe", isOn: $chat.usesWebSearch)
                        .toggleStyle(.button).font(.subheadline)
                }
            }
        }
        .padding(.horizontal).padding(.vertical, 8)
    }

    private var modelPicker: some View {
        Menu {
            Section("On This iPhone") {
                if services.models.languages.isEmpty {
                    Button("Search only") { choose(nil) }
                } else {
                    Button("Automatic") { choose(nil) }
                }
                ForEach(services.models.languages) { installed in
                    Button(installed.name) { choose(installed.id) }
                }
            }
            ForEach(model.settings.providers.filter(\.isEnabled)) { provider in
                Section(provider.kind == .chatGPT ? "ChatGPT Plan" : "\(provider.name) · \(provider.environment.label)") {
                    ForEach(provider.models) { remote in
                        Button(remote.name) { choose(provider.modelID(remote)) }
                    }
                }
            }
        } label: {
            Label("\(chat.modelName) · \(chat.environment.label)", systemImage: chat.environment.symbol)
                .font(.subheadline)
        }
        .disabled(chat.activity != nil)
    }

    private func choose(_ id: ModelID?) {
        if chat.canSwitch(to: id) { chat.switchModel(to: id) } else { switching = .some(id) }
    }

    private func attach(_ items: [PhotosPickerItem]) async {
        for item in items {
            do {
                guard let data = try await item.loadTransferable(type: Data.self) else { throw PhotoAttachment.Problem.unreadable }
                await chat.attach(photo: data, identifier: item.itemIdentifier)
            } catch { model.alert = "That photo couldn’t be attached. \(error.localizedDescription)" }
        }
    }

    private func attach(_ result: Result<URL, any Error>) {
        Task {
            do {
                let url = try result.get()
                let isScoped = url.startAccessingSecurityScopedResource()
                defer { if isScoped { url.stopAccessingSecurityScopedResource() } }
                let text = try await FileSource.text(of: url)
                guard !text.allSatisfy(\.isWhitespace) else { throw ExtractionError.unreadable }
                chat.attachments.append(ContextItem(
                    content: .attachment, derivedFrom: [], text: "\(url.lastPathComponent)\n\(text.prefix(20_000))"))
            } catch CocoaError.userCancelled {
            } catch {
                model.alert = "That file couldn’t be attached. \(error.localizedDescription)"
            }
        }
    }
}

extension ExecutionEnvironment {
    var label: String {
        switch self {
        case .onDevice: "On this iPhone"
        case .selfHosted: "Your server"
        case .cloud: "Cloud"
        }
    }

    var symbol: String {
        switch self {
        case .onDevice: "iphone"
        case .selfHosted: "server.rack"
        case .cloud: "cloud"
        }
    }
}

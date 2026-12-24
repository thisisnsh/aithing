import AIThingCore
import SwiftUI

struct AskView: View {
    @Environment(Services.self) private var services
    @Environment(Router.self) private var router
    @State private var isShowingHistory = false
    private var chat: ChatModel? { router.chat }

    var body: some View {
        Group {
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
                ToolbarItem(placement: .principal) { if let chat { ModelMenu(chat: chat).tipSpot(.askModel) } }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Conversations", systemImage: "clock") { isShowingHistory = true }.tipSpot(.askHistory)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("New Conversation", systemImage: "square.and.pencil") { startNew(nil) }
                        .disabled(chat?.isEmpty ?? true)
                }
            }
            .sheet(isPresented: $isShowingHistory) {
                HistoryView { conversation in
                    router.showChat(conversation)
                } onDelete: { id in
                    if chat?.conversation.id == id { startNew(nil) }
                }
            }
        }
        .tips(.ask, isAvailable: !isShowingHistory && chat?.review == nil && chat?.thingRun == nil && chat?.activity == nil)
    }

    private func startNew(_ model: ModelID?) {
        router.newChat(model)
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
        .safeAreaBar(edge: .bottom) { Composer(chat: chat) {}.padding(.horizontal, 20).padding(.vertical, 8) }
        .task { await chat.load() }
        .sheet(item: $chat.review) { review in
            DisclosureReview(request: review) { items in
                chat.approve(items, of: review)
            }
        }
        .sheet(item: $chat.thingRun) { run in
            DisclosureReview(request: run.request) { items in
                chat.approve(items, of: run)
            }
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
                    ? "Nothing is connected yet. Turn on a Thing in the menu to search your own items."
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

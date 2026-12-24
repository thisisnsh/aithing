import AIThingCore
import SwiftUI

/// One chat: who answers at the top, the messages, and the Ask bar.
struct ChatPage: View {
    @Environment(Router.self) private var router

    var body: some View {
        let chat = router.chat
        ChatContent(chat: chat).id(chat.conversation.id)
            .themed()
            .navigationTitle(chat.isEmpty ? "New chat" : chat.conversation.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) { ModelMenu(chat: chat).tipSpot(.askModel) }
                ToolbarItem(placement: .topBarTrailing) {
                    if chat.isEmpty {
                        Button("Past chats", systemImage: "clock") { router.push(.chats) }.tipSpot(.askHistory)
                    } else {
                        Button("New chat", systemImage: "square.and.pencil") { Usage.tap("new_chat", on: "chat"); router.newChat(chat.conversation.model) }
                    }
                }
            }
            .tips(.ask, isAvailable: router.isClear && chat.review == nil && chat.thingRun == nil && chat.activity == nil)
    }
}

private struct ChatContent: View {
    @Environment(Services.self) private var services
    @Environment(Router.self) private var router
    @Bindable var chat: ChatModel

    var body: some View {
        Group {
            if chat.isEmpty { NewChat(chat: chat) } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 18) {
                        ForEach(chat.messages) { message in
                            answer(message)
                        }
                        if let activity = chat.activity, activity != .writing { LoadingRow("\(label(activity))") }
                    }
                    .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 24)
                }
                .defaultScrollAnchor(.bottom, for: .initialOffset)
                .defaultScrollAnchor(.bottom, for: .sizeChanges)
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaBar(edge: .bottom) {
            Composer(chat: chat) {}.padding(.horizontal, 20).padding(.vertical, 8)
        }
        .task { await chat.load() }
        .sheet(item: $chat.review) { review in SendReview(request: review) { chat.approve($0, of: review) } }
        .sheet(item: $chat.thingRun) { run in SendReview(request: run.request) { chat.approve($0, of: run) } }
    }

    private func answer(_ message: ChatMessage) -> some View {
        MessageView(
            message: message, isWriting: message.id == chat.messages.last?.id && chat.activity != nil,
            missingAccounts: chat.missingAccounts[message.id] ?? [], rating: chat.ratings[message.id],
            rate: { chat.rate(message.id, isGood: $0, reason: $1) },
            report: { router.push(.feedback(.problem, facts: chat.report(message.id))) }
        ) { chat.settle($0, in: message.id) }
    }

    private func label(_ activity: ChatModel.Activity) -> String {
        switch activity {
        case .thinking: "Thinking"
        case .running(let name): "Running \(name)"
        case .searching(let sources): "Searching \(sources.map(\.name).sorted().formatted(.list(type: .and)))"
        case .writing: "Writing"
        }
    }
}

/// Before the first question: what it's for, and three to start with.
private struct NewChat: View {
    @Environment(AppModel.self) private var model
    @Environment(Services.self) private var services
    @Environment(Router.self) private var router
    let chat: ChatModel

    var body: some View {
        ViewThatFits(in: .vertical) {
            content.frame(maxHeight: .infinity, alignment: .bottom)
            ScrollView { content.padding(.top, 20) }
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).font(.largeTitle.bold()).tracking(-0.6).padding(.bottom, 14).accessibilityAddTraits(.isHeader)
            if chat.environment != .onDevice {
                Text("It can’t see your photos, files, events or anything else on this iPhone. It gets only what you type, and what you attach and approve.")
                    .foregroundStyle(.secondaryText)
            } else if ready.isEmpty {
                Text("Nothing is turned on yet, so there is nothing to search.").foregroundStyle(.secondaryText)
                Button("Choose a Thing") { router.openMenu() }.buttonStyle(.soft).padding(.top, 14)
            } else {
                ForEach(examples, id: \.self) { example in
                    Button { chat.send(example, isExample: true) } label: {
                        HStack(spacing: 13) {
                            Text(example).multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                            Image(systemName: "arrow.up").foregroundStyle(.secondaryText).accessibilityHidden(true)
                        }
                        .frame(minHeight: 52)
                    }
                    .buttonStyle(.row)
                }
                if chat.local == nil {
                    Note("There is no language model yet, so you’ll get matching items without a written answer.")
                    Button("Get a Model") { router.push(.models) }.buttonStyle(.soft).padding(.top, 10)
                }
                if !services.googleAccounts.isEmpty { Note("To search Google, words from the chat go to Google.") }
            }
        }
        .foregroundStyle(.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20).padding(.bottom, 14)
    }

    private var title: String {
        chat.environment == .onDevice ? "Ask about\nwhat’s yours" : "Ask \(chat.remote?.provider.name ?? "")"
    }

    private var ready: [any ThingInterface] { Things.interfaces.filter { [.ready, .partial].contains(model.status(of: $0.module.contract)) } }

    /// One from each Thing that is on, in their order, and more from the first ones if there
    /// are only a few.
    private var examples: [String] {
        let lists = ready.map(\.examples)
        return Array((0..<3).flatMap { index in lists.compactMap { $0.indices.contains(index) ? $0[index] : nil } }.prefix(3))
    }
}

/// Every chat, with a search through what was said in them.
struct ChatsPage: View {
    @Environment(Services.self) private var services
    @Environment(Router.self) private var router
    @State private var text = ""
    @State private var chats: [Conversation]?

    var body: some View {
        ListPage(title: "Chats", detail: "They’re kept on this iPhone.") {
            if chats?.isEmpty == false || !text.isEmpty { SearchField(prompt: "Search chats", text: $text) }
            if let chats {
                if chats.isEmpty {
                    if text.isEmpty { EmptyNote(symbol: "text.bubble", title: "No chats yet", detail: "What you ask is listed here.") }
                    else { Text("No chat has these words.").font(.subheadline).foregroundStyle(.secondaryText) }
                }
                ForEach(chats) { chat in
                    Button { Usage.tap("old_chat", on: "chats"); router.showChat(chat) } label: {
                        ItemRow(title: chat.title, detail: chat.updated.formatted(.relative(presentation: .named)))
                    }
                    .buttonStyle(.row)
                    .swipeActions { Button("Delete", systemImage: "trash", role: .destructive) { delete(chat) } }
                    .contextMenu { Button("Delete", systemImage: "trash", role: .destructive) { delete(chat) } }
                }
            } else { LoadingRow("Loading") }
        }
        .task(id: text) {
            if !text.isEmpty { guard (try? await Task.sleep(for: .milliseconds(200))) != nil else { return } }
            let found = (try? await services.library.conversations(matching: text)) ?? []
            if !Task.isCancelled { chats = found }
        }
    }

    private func delete(_ chat: Conversation) {
        Usage.log(.dataDeleted("chat"))
        Task {
            do { try await services.library.deleteConversation(chat.id) } catch { return services.app.fail("The chat couldn’t be deleted.", error) }
            withAnimation { chats?.removeAll { $0.id == chat.id } }
            if router.chat.conversation.id == chat.id { router.newChat(nil) }
        }
    }
}

#Preview("New chat") { NavigationStack { ChatPage() }.previewed() }
#Preview("New chat, dark") { NavigationStack { ChatPage() }.previewed().preferredColorScheme(.dark) }
#Preview("Chats") { NavigationStack { ChatsPage() }.previewed() }

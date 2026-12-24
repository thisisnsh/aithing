import AIThingCore
import PhotosUI
import SwiftUI

/// The Ask bar. It floats at the bottom of Home and of a chat, and holds what goes along with
/// the next message.
struct Composer: View {
    @Environment(AppModel.self) private var model
    @Environment(Services.self) private var services
    @Environment(\.dynamicTypeSize) private var size
    @Bindable var chat: ChatModel
    /// After a message went out, so Home can open the chat.
    let onSend: () -> Void
    @State private var isPickingFile = false
    @State private var isPickingPhotos = false
    @State private var isTakingPhoto = false
    @State private var picked: [PhotosPickerItem] = []
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if chat.isModelMissing { Problem("The model for this chat isn’t available. Start a new one.") }
            if chat.cannotSendPhotos {
                Problem("\(chat.modelName) isn’t set up to look at photos. Remove the photo, or pick another model. You can change this in Connections.")
            }
            attachments
            bar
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
    }

    private var bar: some View {
        HStack(alignment: .bottom, spacing: 4) {
            attachMenu.tipSpot(.askAttach)
            TextField(chat.isEmpty ? "Ask anything" : "Ask a follow-up", text: $chat.text, axis: .vertical)
                .lineLimit(1...(size.isAccessibilitySize ? 3 : 6)).focused($isFocused)
                .padding(.vertical, 11).frame(minHeight: 44)
                .tipSpot(chat.isEmpty ? .homeAsk : .askField)
            if chat.activity == nil {
                let canSend = !chat.text.allSatisfy(\.isWhitespace) && !chat.isModelMissing && !chat.isAttaching && !chat.cannotSendPhotos
                round("Send", "arrow.up") {
                    guard canSend else { return isFocused = true }
                    isFocused = false
                    chat.submit()
                    onSend()
                }
            } else { round("Stop", "stop.fill") { chat.stop() } }
        }
        .padding(6)
        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 28))
        .contentShape(.rect(cornerRadius: 28))
        .onTapGesture { isFocused = true }
    }

    private func round(_ title: LocalizedStringKey, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(title, systemImage: symbol, action: action)
            .labelStyle(.iconOnly).font(.body.weight(.semibold)).foregroundStyle(.onTint)
            .frame(width: 44, height: 44).background(.themeTint, in: .circle).contentShape(.circle).buttonStyle(.row)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    private var attachMenu: some View {
        Menu("Attach", systemImage: "plus") {
            Button("Photo Library", systemImage: "photo") {
                Usage.tap("attach_photo", on: "ask")
                isPickingPhotos = true
            }
            if CameraView.isAvailable { Button("Take Photo", systemImage: "camera") {
                Usage.tap("take_photo", on: "ask")
                isTakingPhoto = true
            } }
            Button("File", systemImage: "folder") {
                Usage.tap("attach_file", on: "ask")
                isPickingFile = true
            }
            let things = services.customThings.filter(\.isEnabled)
            if !things.isEmpty, chat.remote == nil {
                Menu("Run a Thing", systemImage: "square.stack.3d.up") {
                    ForEach(things) { thing in
                        Button(thing.name, systemImage: thing.symbol) {
                            Usage.tap("run_own_thing", on: "ask")
                            chat.send("Run \(thing.name)")
                            onSend()
                        }
                    }
                }
            }
            if chat.remote?.model.capabilities.contains(.webSearch) == true {
                Toggle("Web Search", systemImage: "globe", isOn: Binding(
                    get: { chat.usesWebSearch }, set: { isOn in Usage.tap(isOn ? "web_on" : "web_off", on: "ask"); chat.usesWebSearch = isOn }))
            }
        }
        .labelStyle(.iconOnly).font(.title3).foregroundStyle(.ink).frame(width: 44, height: 44).contentShape(.circle)
        // The circle is as large as it gets.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .disabled(chat.activity != nil)
    }

    /// Kept visible, because it goes along with every message until removed.
    @ViewBuilder private var attachments: some View {
        if !chat.attachments.isEmpty || chat.isAttaching || chat.usesWebSearch {
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(chat.attachments) { item in
                        chip("Remove \(item.name)", remove: { Usage.tap("remove_attachment", on: "ask"); chat.attachments.removeAll { $0.id == item.id } }) {
                            if let image = item.image.flatMap(UIImage.init) {
                                Image(uiImage: image).resizable().scaledToFill().frame(width: 32, height: 32).clipShape(.rect(cornerRadius: 9)).accessibilityHidden(true)
                            } else { Image(systemName: "doc.text").accessibilityHidden(true) }
                            Text(item.name).lineLimit(1).frame(maxWidth: 160)
                        }
                    }
                    if chat.usesWebSearch {
                        chip("Turn off web search", remove: { Usage.tap("web_off", on: "ask"); chat.usesWebSearch = false }) {
                            Image(systemName: "globe").accessibilityHidden(true)
                            Text("Web search")
                        }
                    }
                    if chat.isAttaching { LoadingRow("Reading the photo") }
                }
            }
            .scrollIndicators(.hidden).scrollClipDisabled()
        }
    }

    private func chip(_ label: String, remove: @escaping () -> Void, @ViewBuilder content: () -> some View) -> some View {
        HStack(spacing: 8) {
            content()
            Button(label, systemImage: "xmark", action: remove).labelStyle(.iconOnly).font(.footnote.weight(.semibold)).frame(width: 36, height: 44).contentShape(.rect)
        }
        .font(.subheadline.weight(.medium)).foregroundStyle(.ink)
        .padding(.leading, 10).frame(minHeight: 44)
        .glassEffect(.regular)
    }

    // MARK: Attaching

    private func attach(_ items: [PhotosPickerItem]) async {
        for item in items {
            do {
                guard let data = try await item.loadTransferable(type: Data.self) else { throw PhotoAttachment.Problem.unreadable }
                await chat.attach(photo: data, identifier: item.itemIdentifier)
            } catch { model.fail("That photo couldn’t be attached.", error) }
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
                chat.attachments.append(ContextItem(content: .attachment, derivedFrom: [], text: "\(url.lastPathComponent)\n\(text.prefix(20_000))"))
            } catch CocoaError.userCancelled {
            } catch { model.fail("That file couldn’t be attached.", error) }
        }
    }
}

extension ContextItem {
    /// The first line, which is the name of a file.
    var name: String { image == nil ? String(text.prefix { $0 != "\n" }.prefix(60)) : "Photo" }
}

/// Who answers. A menu that grows from its button at the top of Home and of a chat.
struct ModelMenu: View {
    @Environment(AppModel.self) private var model
    @Environment(Services.self) private var services
    @Environment(Router.self) private var router
    let chat: ChatModel
    @State private var switching: ModelID??

    var body: some View {
        Menu {
            Section {
                let automatic = services.localModel(.chat)?.descriptor.name
                choice(nil, "On this iPhone", automatic.map { "\($0). Works offline." } ?? "Finds items, without written answers.", "iphone")
                if services.models.languages.count > 1 {
                    ForEach(services.models.languages) { choice($0.id, $0.name, "On this iPhone.", "iphone") }
                }
                ForEach(model.settings.providers.filter(\.isEnabled)) { provider in
                    ForEach(provider.models) { remote in
                        choice(provider.modelID(remote), provider.models.count == 1 ? provider.name : remote.name, detail(provider), provider.environment.symbol)
                    }
                }
            }
            Button("Get More Models", systemImage: "plus") { router.push(.models) }
        } label: {
            HStack(spacing: 6) {
                Text(name).lineLimit(1)
                Image(systemName: "chevron.down").font(.footnote.weight(.semibold)).accessibilityHidden(true)
            }
            .font(.subheadline.weight(.semibold)).foregroundStyle(.ink)
            .padding(.horizontal, 16).frame(minHeight: 44)
            .glassEffect(.regular.interactive())
        }
        .buttonStyle(.plain)
        .disabled(chat.activity != nil)
        .accessibilityLabel("Answered by \(name)")
        .confirmationDialog(
            "Start a new chat?", isPresented: Binding(get: { switching != nil }, set: { if !$0 { switching = nil } }),
            titleVisibility: .visible, presenting: switching
        ) { id in
            Button("Start New Chat") { router.newChat(id) }
        } message: { _ in Text("Messages aren’t passed between models that run in different places.") }
    }

    private var name: String {
        guard let remote = chat.remote else { return chat.isModelMissing ? "Not available" : "On this iPhone" }
        return remote.provider.models.count == 1 ? remote.provider.name : remote.model.name
    }

    private func detail(_ provider: Provider) -> String {
        provider.name + (provider.environment == .cloud ? ". You approve what you attach." : ". Your server.")
    }

    private func choose(_ id: ModelID?) {
        Usage.tap("choose_model", on: "ask")
        if chat.canSwitch(to: id) { chat.switchModel(to: id) } else { switching = .some(id) }
    }

    private func choice(_ id: ModelID?, _ title: String, _ detail: String, _ symbol: String) -> some View {
        Toggle(isOn: Binding(
            get: { chat.conversation.model == id },
            set: { _ in choose(id) })
        ) {
            Text(title)
            Text(detail)
            Image(systemName: symbol)
        }
    }
}

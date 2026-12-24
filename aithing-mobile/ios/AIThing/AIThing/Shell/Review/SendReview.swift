import AIThingCore
import SwiftUI

/// Something that would go to a server once the user agrees.
struct DisclosureRequest: Identifiable {
    let id = UUID()
    let question: String
    let items: [ContextItem]
    let provider: Provider
    let model: String
    var usesWebSearch = false
    /// Found by one of the user's own Things, and not attached by hand.
    var isFound = false
    /// Messages that this server has already received in the same chat.
    var earlier = 0
}

/// The exact text that would leave the iPhone, and who would get it.
struct SendReview: View {
    @Environment(\.dismiss) private var dismiss
    let request: DisclosureRequest
    let send: ([ContextItem]) -> Void
    @State private var left: Set<ContextItem.ID> = []
    @State private var isShowingAll = false

    private var chosen: [ContextItem] { request.items.filter { !left.contains($0.id) } }
    private var isCloud: Bool { request.provider.environment == .cloud }

    var body: some View {
        SheetPage(title: "Send to \(request.provider.name)?", detail: detail) {
            Text(request.isFound ? "Instructions" : "Your message").font(.subheadline.weight(.semibold)).padding(.bottom, 8).accessibilityAddTraits(.isHeader)
            CardGroup { Text(request.question).textSelection(.enabled).padding(.vertical, 14) }
            if request.earlier > 0 { Note("It gets the earlier messages of this chat again, so it knows what you mean.") }
            if request.usesWebSearch { Note("It may also search the web.") }
            if !request.items.isEmpty {
                GroupTitle(request.isFound ? "Found on this iPhone" : "You attached")
                CardGroup {
                    ForEach(request.items) { item in
                        SentItem(item: item, isOn: Binding(
                            get: { !left.contains(item.id) }, set: { if $0 { left.remove(item.id) } else { left.insert(item.id) } }))
                    }
                }
            }
            Note("Nothing from Google is ever sent, and no contacts unless you attach one.")
            Button(isShowingAll ? "Hide the Exact Text" : "Show the Exact Text") { Usage.tap("exact_text", on: "send_review"); withAnimation { isShowingAll.toggle() } }.buttonStyle(.soft).padding(.top, 14)
            if isShowingAll {
                VStack(alignment: .leading, spacing: 8) {
                    Text(Engine.sharedText(request.question, chosen)).font(.footnote.monospaced()).textSelection(.enabled)
                    let photos = chosen.count { $0.image != nil }
                    if photos > 0 { Text(photos == 1 ? "And the photo above" : "And the \(photos) photos above").font(.footnote) }
                }
                .padding(.top, 14)
            }
        } bottom: {
            Button("Send") {
                Usage.tap(left.isEmpty ? "send" : "send_fewer", on: "send_review")
                send(chosen)
                dismiss()
            }
            .buttonStyle(.main)
            PlainWideButton(title: "Not now") { Usage.tap("not_now", on: "send_review"); dismiss() }
        }
    }

    private var detail: String {
        let terms = request.provider.id == ChatGPT.providerID ? "OpenAI’s terms apply after that." : isCloud ? "Its own terms apply after that." : "Its owner decides what happens to it."
        return "This is everything \(request.model) will receive. \(terms)"
    }
}

/// One item with a switch. Tapping its words shows all of it.
private struct SentItem: View {
    let item: ContextItem
    @Binding var isOn: Bool
    @State private var isOpen = false

    private var excerpt: String {
        let rest = item.text.split(separator: "\n").dropFirst().joined(separator: " ").trimmingCharacters(in: .whitespaces)
        return rest.isEmpty ? "\(item.text.count.formatted()) characters" : "“\(rest.prefix(80))”"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                Button { withAnimation { isOpen.toggle() } } label: {
                    ItemRow(
                        title: item.name, detail: item.image.map { "\($0.count.formatted(.byteCount(style: .file))), without its place and date" } ?? excerpt,
                        leading: item.image.flatMap(UIImage.init).map { Image(uiImage: $0).resizable().scaledToFill().frame(width: 42, height: 42).clipShape(.rect(cornerRadius: 13)).accessibilityHidden(true) })
                }
                .buttonStyle(.row).accessibilityHint(isOpen ? "Hides what is sent" : "Shows exactly what is sent")
                Toggle("Send \(item.name)", isOn: $isOn).labelsHidden().themedSwitch()
            }
            if isOpen {
                Group {
                    if let image = item.image.flatMap(UIImage.init) {
                        Image(uiImage: image).resizable().scaledToFit().frame(maxHeight: 420).clipShape(.rect(cornerRadius: 12)).frame(maxWidth: .infinity)
                            .accessibilityLabel("The photo that will be sent")
                    } else { Text(item.text).font(.footnote.monospaced()).textSelection(.enabled) }
                }
                .padding(.bottom, 14)
            }
        }
    }
}

#Preview("Send") { SendReview(request: PreviewData.disclosure) { _ in } }
#Preview("Send, dark") { SendReview(request: PreviewData.disclosure) { _ in }.preferredColorScheme(.dark) }

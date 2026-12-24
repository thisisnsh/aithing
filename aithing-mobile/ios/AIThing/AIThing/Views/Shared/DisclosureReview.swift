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
}

/// The exact text that would leave the iPhone, and who would get it.
struct DisclosureReview: View {
    @Environment(\.dismiss) private var dismiss
    let request: DisclosureRequest
    let send: ([ContextItem]) -> Void
    @State private var included: Set<ContextItem.ID> = []

    private var chosen: [ContextItem] { request.items.filter { included.contains($0.id) } }

    var body: some View {
        NavigationStack {
            ThemedList {
                Section {
                    LabeledContent("Sent to", value: request.provider.name)
                    LabeledContent("Model", value: request.model)
                    LabeledContent("Runs", value: request.provider.environment.label)
                    if request.usesWebSearch { LabeledContent("Web search", value: "On") }
                } footer: {
                    Text("Once sent, \(request.provider.name)’s own terms apply to this content. AI Thing can’t take it back.")
                }
                Section("Your message") { Text(request.question) }
                ForEach(request.items) { item in
                    Section {
                        Toggle("Include", isOn: Binding(
                            get: { included.contains(item.id) },
                            set: { if $0 { included.insert(item.id) } else { included.remove(item.id) } }))
                        if let data = item.image, let image = UIImage(data: data) {
                            Image(uiImage: image).resizable().scaledToFit().frame(maxHeight: 420)
                                .clipShape(.rect(cornerRadius: 8)).frame(maxWidth: .infinity)
                                .accessibilityLabel("The photo that will be sent")
                        } else {
                            DisclosureGroup("Exact text, \(item.text.count.formatted()) characters") {
                                Text(item.text).font(.footnote.monospaced()).textSelection(.enabled)
                            }
                        }
                    } footer: {
                        if let data = item.image {
                            Text("This exact picture, \(data.count.formatted(.byteCount(style: .file))). Its place and date aren’t sent.")
                        }
                    }
                }
                Section {
                    DisclosureGroup("Everything That Will Be Sent") {
                        Text(Engine.sharedText(request.question, chosen)).font(.footnote.monospaced()).textSelection(.enabled)
                        let photos = chosen.count { $0.image != nil }
                        if photos > 0 { Text(photos == 1 ? "And the photo above" : "And the \(photos) photos above").font(.footnote) }
                    }
                }
            }
            .navigationTitle("Review Before Sending")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Send") {
                        send(chosen)
                        dismiss()
                    }
                }
            }
            .onAppear { included = Set(request.items.map(\.id)) }
        }
    }
}

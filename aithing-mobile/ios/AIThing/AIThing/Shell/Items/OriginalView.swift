import AIThingCore
import SwiftUI

/// Shows an item as the app that owns it would.
struct OriginalView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let item: Resource

    var body: some View {
        if let connector = model.connector(item.reference.source) {
            if connector.hasOwnFrame, let original = connector.original(item, close: { dismiss() }) {
                original.ignoresSafeArea()
            } else {
                NavigationStack {
                    Group {
                        if let original = connector.original(item, close: { dismiss() }) { original } else {
                            Page(title: item.title) {
                                EmptyNote(symbol: "questionmark.folder", title: "Not available", detail: "It has changed or been deleted.")
                            }
                        }
                    }
                    .themed()
                    .toolbar { closeButton }
                }
            }
        } else {
            NavigationStack { AccountItem(item: item).toolbar { closeButton } }
        }
    }

    private var closeButton: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) { Button("Close", systemImage: "xmark") { dismiss() } }
    }
}

/// What is known about an item in an account, and the way to it.
struct AccountItem: View {
    @Environment(\.openURL) private var openURL
    let item: Resource

    private var facts: [(name: String, value: String)] {
        let date = switch item.kind {
        case .event: "When"
        case .message: "Received"
        case .task: "Due"
        default: "Changed"
        }
        return [
            ("From", item.details["from"]), ("Email", item.details["email"]), (date, item.created == nil ? nil : item.when), ("Owner", item.details["owner"]),
            ("Attached", item.details["attachments"]), ("Where", item.details["location"]), ("List", item.details["list"]), ("Account", item.reference.account),
        ].compactMap { name, value in value.flatMap { $0.isEmpty ? nil : (name, $0) } }
    }

    var body: some View {
        Page(title: item.title, detail: item.reference.source.name) {
            CardGroup {
                ForEach(facts, id: \.name) { fact in
                    LabeledContent {
                        Text(fact.value).foregroundStyle(.ink).textSelection(.enabled).multilineTextAlignment(.trailing)
                    } label: { Text(fact.name).foregroundStyle(.secondaryText) }
                    .padding(.vertical, 10).frame(minHeight: 50)
                }
            }
            if let notes = item.details["notes"], !notes.isEmpty {
                GroupTitle("Notes")
                Text(notes).textSelection(.enabled)
            }
        } bottom: {
            if let url = item.details["url"].flatMap(URL.init) {
                Button("Open in \(item.reference.source.name)") {
                    Usage.tap("open_in_other_app", on: "item")
                    openURL(url)
                }.buttonStyle(.main)
            }
        }
    }
}

#Preview("Item") { NavigationStack { AccountItem(item: PreviewData.findings[0].resource) } }
#Preview("Item, dark") { NavigationStack { AccountItem(item: PreviewData.findings[0].resource) }.preferredColorScheme(.dark) }

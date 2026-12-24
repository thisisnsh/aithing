import AIThingCore
import SwiftUI

/// The small picture of an item: a thumbnail if its source has one, or a symbol.
struct ItemPicture: View {
    @Environment(AppModel.self) private var model
    let item: ResourceReference
    var symbol: String = "square.dashed"
    var side: CGFloat = 42

    var body: some View {
        if let picture = model.connector(item.source)?.picture(of: item, side: side) {
            picture.clipShape(.rect(cornerRadius: side * 0.31)).accessibilityHidden(true)
        } else { IconTile(symbol: symbol, side: side) }
    }
}

/// Items that open when tapped. Ones that are gone are left out.
struct ItemList: View {
    @Environment(Services.self) private var services
    @Environment(Router.self) private var router
    @Environment(\.zoom) private var zoom
    let references: [ResourceReference]
    @State private var items: [Resource] = []
    /// What `items` was read for.
    @State private var loaded: [ResourceReference]?

    var body: some View {
        // One view in any case: a task on something empty never runs.
        VStack(alignment: .leading, spacing: 0) {
            if loaded != references, items.isEmpty { LoadingRow("Loading") }
            else if items.isEmpty { Text("No longer available.").font(.subheadline).foregroundStyle(.secondaryText) }
            else {
                ForEach(items) { item in
                    Button { router.item = item } label: { ItemLine(item: item, account: services.accountName(of: item.reference)) }
                        .buttonStyle(.row).zoomSource(AnyHashable(item.reference), in: zoom).accessibilityHint("Opens the original")
                }
            }
        }
        .task(id: references) {
            let wanted = references, found = await services.resources(wanted)
            guard !Task.isCancelled else { return }
            items = found
            loaded = wanted
        }
    }
}

/// One item: what it is, when it's from and where.
struct ItemLine: View {
    let item: Resource
    var account: String?

    var body: some View {
        ItemRow(title: item.title, detail: item.line(account: account), leading: ItemPicture(item: item.reference, symbol: item.kind.symbol))
    }
}

extension Resource {
    func line(account: String? = nil) -> String {
        [when, details["location"] ?? details["folder"] ?? details["from"] ?? details["email"], account]
            .compactMap(\.self).filter { !$0.isEmpty }.joined(separator: ", ")
    }
}

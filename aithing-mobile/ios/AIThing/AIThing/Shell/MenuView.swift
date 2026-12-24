import AIThingCore
import SwiftUI

/// Things, the user's own ones, chats and Settings. There are no tabs.
struct MenuView: View {
    @Environment(AppModel.self) private var model
    @Environment(Services.self) private var services
    @Environment(Router.self) private var router
    @State private var chats: [Conversation] = []

    var body: some View {
        MenuList(
            things: Things.registry.contracts.map { thing in
                MenuList.Entry(
                    id: thing.id.rawValue, name: thing.name, symbol: thing.symbol, value: value(thing)) { router.show(.thing(thing.id)) }
            } + services.customThings.map { thing in
                MenuList.Entry(id: thing.id.uuidString, name: thing.name, symbol: thing.symbol, value: thing.isEnabled ? nil : "Off") {
                    router.show(.ownThing(thing.id))
                }
            },
            chats: chats.prefix(3).map { chat in
                MenuList.Entry(id: chat.id.uuidString, name: chat.title, symbol: nil, value: nil) { router.showChat(chat) }
            },
            hasMoreChats: chats.count > 3, open: router.show, newChat: router.showNewChat) { router.isMenuOpen = false }
        .task { chats = (try? await services.library.conversations()) ?? [] }
    }

    /// The number of suggestions, or why there are none.
    private func value(_ thing: ThingContract) -> String? {
        switch model.status(of: thing) {
        case .off: "Off"
        case .needsAccess, .blocked: "Needs access"
        case .partial, .ready:
            switch services.allOffers.count(where: { $0.thing == thing.id && (!$0.suggestions.isEmpty || $0.due != nil) }) {
            case 0: nil
            case let count: count.formatted()
            }
        }
    }
}

struct MenuList: View {
    struct Entry: Identifiable {
        let id: String
        let name: String
        let symbol: String?
        let value: String?
        let open: () -> Void
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var isVoiceOverOn
    @Environment(\.dynamicTypeSize) private var size
    let things: [Entry]
    let chats: [Entry]
    let hasMoreChats: Bool
    let open: (Route) -> Void
    let newChat: () -> Void
    let close: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                HStack(spacing: 11) {
                    LogoMark().fill(.ink).frame(width: 44, height: 26).accessibilityHidden(true)
                    Text("AI Thing").font(.title2.weight(.semibold)).accessibilityAddTraits(.isHeader)
                    Spacer()
                    // Whoever can't swipe or tap beside the menu needs a way out.
                    if reduceMotion || isVoiceOverOn {
                        Button("Close Menu", systemImage: "xmark", action: close)
                            .labelStyle(.iconOnly).frame(width: 44, height: 44).contentShape(.rect)
                    }
                }
                VStack(alignment: .leading, spacing: 0) {
                    title("Things")
                    ForEach(things) { row($0) }
                    row(Entry(id: "new", name: "New Thing", symbol: "plus", value: nil) { open(.editor(CustomThing())) }, isStrong: true)
                }
                VStack(alignment: .leading, spacing: 0) {
                    title("Chats")
                    if chats.isEmpty {
                        Text("Your chats are kept on this iPhone.").font(.subheadline).foregroundStyle(.secondaryText).frame(minHeight: 44)
                    }
                    ForEach(chats) { row($0) }
                    if hasMoreChats { row(Entry(id: "all", name: "All chats", symbol: nil, value: nil) { open(.chats) }, isStrong: true) }
                }
            }
            .padding(.horizontal, 26).padding(.top, 8).padding(.bottom, 20)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaBar(edge: .bottom) {
            HStack {
                Button { open(.settings) } label: {
                    Label("Settings", systemImage: "gearshape").font(.subheadline.weight(.semibold)).padding(.horizontal, 6).frame(minHeight: 32)
                }
                .buttonStyle(.glass)
                Spacer()
                Button("New Chat", systemImage: "square.and.pencil") { Usage.tap("new_chat", on: "menu"); newChat() }
                    .labelStyle(.iconOnly).font(.body.weight(.medium)).frame(width: 46, height: 46).contentShape(.circle)
                    .buttonStyle(.row).glassEffect(.regular.interactive(), in: .circle)
            }
            // They float over the list, so they stay about their size.
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            .padding(.horizontal, 20).padding(.bottom, 8)
        }
        .foregroundStyle(.ink)
    }

    private func title(_ text: LocalizedStringKey) -> some View {
        Text(text).font(.footnote.weight(.semibold)).foregroundStyle(.secondaryText).padding(.bottom, 4).accessibilityAddTraits(.isHeader)
    }

    private func row(_ entry: Entry, isStrong: Bool = false) -> some View {
        Button(action: entry.open) {
            HStack(spacing: 13) {
                // Names need the width more than symbols do once the text is very large.
                if let symbol = entry.symbol, !size.isAccessibilitySize || entry.id == "new" { RowSymbol(symbol) }
                let layout = size.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: 13))
                layout {
                    Text(entry.name).fontWeight(isStrong ? .semibold : .regular).lineLimit(size.isAccessibilitySize ? 2 : 1).frame(maxWidth: .infinity, alignment: .leading)
                    if let value = entry.value { Text(value).font(.subheadline).foregroundStyle(.secondaryText) }
                }
            }
            .padding(.vertical, size.isAccessibilitySize ? 8 : 0)
            .frame(minHeight: 48)
        }
        .buttonStyle(.row)
        .accessibilityElement(children: .combine)
    }
}

#Preview("Menu") { MenuList.sample }
#Preview("Menu, dark") { MenuList.sample.preferredColorScheme(.dark) }

extension MenuList {
    fileprivate static var sample: some View {
        MenuList(
            things: [
                Entry(id: "1", name: "Photos", symbol: "photo", value: "3") {}, Entry(id: "2", name: "Files", symbol: "folder", value: "2") {},
                Entry(id: "3", name: "Calendar", symbol: "calendar", value: "1") {}, Entry(id: "4", name: "Mail", symbol: "envelope", value: "Off") {},
                Entry(id: "5", name: "Receipts", symbol: "scroll", value: nil) {},
            ],
            chats: ["Flight to Lisbon", "Dishwasher warranty", "Best photos of the lake"].map { Entry(id: $0, name: $0, symbol: nil, value: nil) {} },
            hasMoreChats: true, open: { _ in }, newChat: {}) {}
            .background { Rectangle().fill(.group).ignoresSafeArea() }
    }
}

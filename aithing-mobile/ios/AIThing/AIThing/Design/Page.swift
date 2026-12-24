import SwiftUI

/// Every screen that is pushed: a large title, one line below it, and content with the same
/// margins. The title is part of the content, so it can wrap with large text.
struct Page<Content: View, Bottom: View>: View {
    let title: String
    var detail: String?
    /// Above the title, such as someone’s photo.
    var picture: AnyView?
    /// For a page with something else in the middle of its bar.
    var hasBarItem = false
    @ViewBuilder var content: Content
    /// The main button, floating above the end of the content.
    @ViewBuilder var bottom: Bottom

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if let picture { picture.padding(.bottom, 14) }
                PageTitle(title: title, detail: detail).padding(.bottom, 18)
                content
            }
            .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 28)
        }
        .foregroundStyle(.ink)
        .scrollDismissesKeyboard(.interactively)
        .safeAreaBar(edge: .bottom) {
            Group(subviews: bottom) { parts in
                if !parts.isEmpty {
                    VStack(spacing: 10) { ForEach(parts) { $0 } }.padding(.horizontal, 20).padding(.vertical, 8)
                        .background {
                            // Content fades out behind the button and the words above it.
                            Rectangle().fill(.screen)
                                .mask { LinearGradient(colors: [.clear, .black.opacity(0.92)], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.3)) }
                                .padding(.top, -28).ignoresSafeArea().allowsHitTesting(false)
                        }
                }
            }
        }
        .themed()
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(removing: hasBarItem ? nil : .title)
    }
}

extension Page where Bottom == EmptyView {
    init(title: String, detail: String? = nil, picture: AnyView? = nil, @ViewBuilder content: () -> Content) {
        self.init(title: title, detail: detail, picture: picture, content: content, bottom: { EmptyView() })
    }
}

struct PageTitle: View {
    let title: String
    var detail: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.largeTitle.bold()).tracking(-0.6).accessibilityAddTraits(.isHeader)
            if let detail { Text(detail).foregroundStyle(.secondaryText) }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// When a page has nothing to show, and what can be done about it.
struct EmptyNote<Action: View>: View {
    let symbol: String
    let title: LocalizedStringKey
    let detail: LocalizedStringKey
    @ViewBuilder var action: Action

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            IconTile(symbol: symbol, side: 52)
            Text(title).font(.title2.weight(.semibold))
            Text(detail).foregroundStyle(.secondaryText)
            action.padding(.top, 4)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension EmptyNote where Action == EmptyView {
    init(symbol: String, title: LocalizedStringKey, detail: LocalizedStringKey) {
        self.init(symbol: symbol, title: title, detail: detail, action: { EmptyView() })
    }
}

/// While something is being looked up.
struct LoadingRow: View {
    let text: LocalizedStringKey

    init(_ text: LocalizedStringKey) { self.text = text }

    var body: some View {
        HStack(spacing: 10) {
            ProgressView()
            Text(text).font(.subheadline).foregroundStyle(.secondaryText)
        }
        .frame(minHeight: 44)
        .accessibilityElement(children: .combine)
    }
}

/// A sheet that asks for a decision: a close button, a large title, one line, the content and
/// one main button.
struct SheetPage<Content: View, Bottom: View>: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    var detail: String?
    var canClose = true
    @ViewBuilder var content: Content
    @ViewBuilder var bottom: Bottom

    var body: some View {
        NavigationStack {
            Page(title: title, detail: detail) { content } bottom: { bottom }
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Close", systemImage: "xmark") { dismiss() }.disabled(!canClose)
                    }
                }
        }
        .interactiveDismissDisabled(!canClose)
        .presentationCornerRadius(38)
    }
}

extension SheetPage where Bottom == EmptyView {
    init(title: String, detail: String? = nil, @ViewBuilder content: () -> Content) {
        self.init(title: title, detail: detail, content: content, bottom: { EmptyView() })
    }
}

#Preview("Page") {
    NavigationStack {
        Page(title: "Files", detail: "277 files in 2 folders") {
            ItemRow(title: "Group 6 files into Apartment", detail: "Lease, inventory and 4 more", leading: IconTile(symbol: "folder.badge.plus"))
            EmptyNote(symbol: "folder", title: "No folders yet", detail: "Add one to search it.") { Button("Add Folder") {}.buttonStyle(.soft) }
        } bottom: { Button("Check Again") {}.buttonStyle(.main) }
    }
}
#Preview("Sheet, dark") {
    Color.clear.sheet(isPresented: .constant(true)) {
        SheetPage(title: "Send to ChatGPT?", detail: "This is everything it will receive.") { Text("Hi") } bottom: {
            Button("Send") {}.buttonStyle(.main)
            PlainWideButton(title: "Not now") {}
        }
    }
    .environment(\.theme, .named("dusk")).preferredColorScheme(.dark)
}

import SwiftUI

extension EnvironmentValues {
    /// Set inside a `CardGroup`, where buttons and tiles take the color behind the group.
    @Entry var isInGroup = false
}

/// Rows that belong together, on a rounded background with lines between them.
struct CardGroup<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Group(subviews: content) { rows in
                ForEach(rows) { row in
                    if row.id != rows.first?.id { Rectangle().fill(.line).frame(height: 0.7) }
                    row.frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 2)
        .background(.group, in: .rect(cornerRadius: 24))
        .environment(\.isInGroup, true)
    }
}

/// The small heading above a group.
struct GroupTitle: View {
    let text: LocalizedStringKey

    init(_ text: LocalizedStringKey) { self.text = text }

    var body: some View {
        Text(text).font(.subheadline.weight(.semibold)).foregroundStyle(.ink)
            .padding(.top, 24).padding(.bottom, 8)
            .accessibilityAddTraits(.isHeader)
    }
}

/// Small print below a group, only where it is needed.
struct Note: View {
    let text: LocalizedStringKey

    init(_ text: LocalizedStringKey) { self.text = text }

    var body: some View {
        Text(text).font(.footnote).foregroundStyle(.secondaryText).padding(.top, 12)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// Something that went wrong, in the place where it matters.
struct Problem: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        Label(text, systemImage: "exclamationmark.triangle").font(.subheadline).foregroundStyle(.warning)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// A symbol on a rounded tile, the usual start of a row.
struct IconTile: View {
    @Environment(\.isInGroup) private var isInGroup
    @ScaledMetric(relativeTo: .body) private var scale = 1.0
    let symbol: String
    var side: CGFloat = 42

    var body: some View {
        let side = side * min(scale, 1.5)
        Image(systemName: symbol).font(.system(size: side * 0.45)).foregroundStyle(.ink)
            .frame(width: side, height: side)
            .background(isInGroup ? .screen : .group, in: .rect(cornerRadius: side * 0.31))
            .accessibilityHidden(true)
    }
}

/// A symbol without a tile, as in the menu and in groups.
struct RowSymbol: View {
    let symbol: String

    init(_ symbol: String) { self.symbol = symbol }

    var body: some View {
        Image(systemName: symbol).font(.title3).foregroundStyle(.ink).frame(minWidth: 28).accessibilityHidden(true)
    }
}

/// One line of a page: what it is about, a title, a detail, and what can be done with it.
struct ItemRow<Leading: View, Trailing: View>: View {
    @Environment(\.dynamicTypeSize) private var size
    let title: String
    let detail: String?
    let leading: Leading
    let trailing: Trailing
    var detailLines = 2
    var isProblem = false
    var minHeight: CGFloat = 66

    init(title: String, detail: String? = nil, leading: Leading, @ViewBuilder trailing: () -> Trailing) {
        self.title = title
        self.detail = detail
        self.leading = leading
        self.trailing = trailing()
    }

    /// For details that are worth reading in full.
    func lines(_ count: Int) -> Self {
        var row = self
        row.detailLines = count
        return row
    }

    /// Marks the detail as something that needs attention.
    func problem(_ isProblem: Bool = true) -> Self {
        var row = self
        row.isProblem = isProblem
        return row
    }

    var body: some View {
        // With very large text, a button at the end would leave no room for the words.
        let layout = size.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 13))
        layout {
            HStack(spacing: 13) {
                leading
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.body.weight(.semibold)).foregroundStyle(.ink).lineLimit(size.isAccessibilitySize ? nil : 2)
                    if let detail, !detail.isEmpty {
                        Text(detail).font(.subheadline).foregroundStyle(isProblem ? .warning : .secondaryText)
                            .lineLimit(size.isAccessibilitySize ? nil : detailLines)
                    }
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            trailing
        }
        .padding(.vertical, 9)
        .frame(minHeight: minHeight)
    }
}

extension ItemRow where Leading == EmptyView, Trailing == EmptyView {
    init(title: String, detail: String? = nil) { self.init(title: title, detail: detail, leading: EmptyView()) { EmptyView() } }
}

extension ItemRow where Trailing == EmptyView {
    init(title: String, detail: String? = nil, leading: Leading) { self.init(title: title, detail: detail, leading: leading) { EmptyView() } }
}

extension ItemRow where Leading == EmptyView {
    init(title: String, detail: String? = nil, @ViewBuilder trailing: () -> Trailing) {
        self.init(title: title, detail: detail, leading: EmptyView(), trailing: trailing)
    }
}

struct Chevron: View {
    var body: some View {
        Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.secondaryText).accessibilityHidden(true)
    }
}

/// A short row in a group that leads somewhere, with a value at the end.
struct LinkRow: View {
    let title: String
    var value: String?
    var symbol: String?
    var isStrong = false
    var hasChevron = true

    var body: some View {
        HStack(spacing: 13) {
            if let symbol { RowSymbol(symbol) }
            Text(title).font(isStrong ? .body.weight(.semibold) : .body).foregroundStyle(.ink)
                .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
            if let value { Text(value).font(.subheadline).foregroundStyle(.secondaryText).lineLimit(1) }
            if hasChevron { Chevron() }
        }
        .frame(minHeight: 52)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

/// A switch with a title and a line below it.
struct SwitchRow: View {
    let title: String
    var detail: String?
    var symbol: String?
    @Binding var isOn: Bool

    var body: some View {
        Toggle(isOn: $isOn) { ItemRow(title: title, detail: detail, leading: symbol.map(RowSymbol.init)) }
            .themedSwitch()
    }
}

private struct ThemedSwitch: ViewModifier {
    @Environment(\.theme) private var theme
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View { content.tint(theme.palette(scheme).switchTint.color) }
}

extension View {
    func themedSwitch() -> some View { modifier(ThemedSwitch()) }

    /// Large text fields on a page and in reviews.
    func field() -> some View {
        font(.title3.weight(.semibold)).padding(.horizontal, 18).frame(minHeight: 56).background(.group, in: .rect(cornerRadius: 20))
    }
}

#Preview("Rows") {
    @Previewable @State var isOn = true
    ScrollView {
        VStack(alignment: .leading, spacing: 0) {
            ItemRow(title: "7 identical copies", detail: "Photos, 31 MB", leading: IconTile(symbol: "square.on.square"))
            ItemRow(title: "Rename scan_0042.pdf", detail: "Files, to Rental agreement 2026.pdf", leading: IconTile(symbol: "folder"))
            GroupTitle("Folders")
            CardGroup {
                ItemRow(title: "Documents", detail: "214 files") { Chevron() }
                ItemRow(title: "Downloads", detail: "Can’t be opened. Add it again.") { Button("Add") {}.buttonStyle(.soft) }
                LinkRow(title: "Add Folder", symbol: "plus", isStrong: true, hasChevron: false)
                SwitchRow(title: "Personalize", detail: "Use these in answers and suggestions", isOn: $isOn)
            }
            Note("AI Thing can only reach folders you add here.")
            Problem("Gmail can’t be reached.")
        }
        .padding(20)
    }
    .themed()
}
#Preview("Rows, dark Ocean") {
    ScrollView { CardGroup { ItemRow(title: "Documents", detail: "214 files") { Chevron() } }.padding(20) }
        .themed().environment(\.theme, .named("ocean")).preferredColorScheme(.dark)
}

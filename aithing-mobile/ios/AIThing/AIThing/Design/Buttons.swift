import SwiftUI

/// The one main button of a screen, and red only when it deletes.
struct MainButtonStyle: ButtonStyle {
    enum Kind { case main, delete, quiet }

    @Environment(\.isEnabled) private var isEnabled
    var kind = Kind.main
    /// Fills the width, as at the bottom of a screen.
    var isWide = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(isWide ? .body.weight(.semibold) : .callout.weight(.semibold))
            .multilineTextAlignment(.center)
            .padding(.horizontal, 22).padding(.vertical, 8)
            .frame(maxWidth: isWide ? .infinity : nil, minHeight: isWide ? 52 : 46)
            .foregroundStyle(!isEnabled ? .secondaryText : kind == .main ? .onTint : kind == .delete ? .onDelete : .ink)
            .background(!isEnabled ? .group : kind == .main ? .themeTint : kind == .delete ? .delete : .group, in: .capsule)
            .contentShape(.capsule)
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}

/// A small button inside a page, such as "Add" at the end of a row.
struct SoftButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.isInGroup) private var isInGroup
    var isMain = false
    var isDelete = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, 16).padding(.vertical, 6)
            .frame(minHeight: 44)
            .foregroundStyle(!isEnabled ? .secondaryText : isMain ? .onTint : isDelete ? .delete : .ink)
            .background(isMain && isEnabled ? .themeTint : isInGroup ? .screen : .group, in: .capsule)
            .contentShape(.capsule)
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}

/// A row, a picture or a word that can be tapped.
struct RowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.contentShape(.rect).opacity(configuration.isPressed ? 0.55 : 1)
    }
}

extension ButtonStyle where Self == MainButtonStyle {
    static var main: MainButtonStyle { MainButtonStyle() }
    static var mainDelete: MainButtonStyle { MainButtonStyle(kind: .delete) }
    /// Next to or below the main one, without a fill of its own at the bottom of a screen.
    static var compactMain: MainButtonStyle { MainButtonStyle(isWide: false) }
    static var compactQuiet: MainButtonStyle { MainButtonStyle(kind: .quiet, isWide: false) }
}

extension ButtonStyle where Self == SoftButtonStyle {
    static var soft: SoftButtonStyle { SoftButtonStyle() }
    static var softMain: SoftButtonStyle { SoftButtonStyle(isMain: true) }
    static var softDelete: SoftButtonStyle { SoftButtonStyle(isDelete: true) }
}

extension ButtonStyle where Self == RowButtonStyle {
    static var row: RowButtonStyle { RowButtonStyle() }
}

/// "Not now": words only, below a main button.
struct PlainWideButton: View {
    let title: LocalizedStringKey
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title).font(.body.weight(.semibold)).frame(maxWidth: .infinity, minHeight: 48).foregroundStyle(.ink)
        }
        .buttonStyle(.row)
    }
}

/// A few choices next to each other.
struct Segments<Value: Hashable>: View {
    struct Choice: Identifiable {
        let value: Value
        let name: LocalizedStringKey
        var isEnabled = true
        var id: Value { value }
    }

    let label: LocalizedStringKey
    @Binding var selection: Value
    let choices: [Choice]
    @Namespace private var namespace

    var body: some View {
        // Side by side unless the text is too large for that.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 0) { buttons }.fixedSize(horizontal: false, vertical: true)
            VStack(spacing: 0) { buttons }
        }
        .padding(3)
        .background(.group, in: .rect(cornerRadius: 16))
        .accessibilityElement(children: .contain).accessibilityLabel(Text(label))
        .animation(.snappy(duration: 0.25), value: selection)
    }

    private var buttons: some View {
        ForEach(choices) { choice in
            let isSelected = choice.value == selection
            Button { selection = choice.value } label: {
                Text(choice.name).font(.subheadline.weight(isSelected ? .semibold : .medium)).foregroundStyle(.ink)
                    .lineLimit(1)
                    .padding(.horizontal, 6).frame(maxWidth: .infinity, minHeight: 44)
                    .background {
                        if isSelected {
                            RoundedRectangle(cornerRadius: 13).fill(.screen).shadow(color: .black.opacity(0.13), radius: 2.5, y: 1)
                                .matchedGeometryEffect(id: "selection", in: namespace)
                        }
                    }
            }
            .buttonStyle(.row)
            .disabled(!choice.isEnabled).opacity(choice.isEnabled ? 1 : 0.4)
            .accessibilityAddTraits(isSelected ? .isSelected : [])
        }
    }
}

/// The round mark at the end of a row that can be chosen.
struct ChoiceMark: View {
    let isOn: Bool

    var body: some View {
        Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
            .symbolRenderingMode(.palette)
            .foregroundStyle(isOn ? AnyShapeStyle(.onTint) : AnyShapeStyle(.secondaryText), .themeTint)
            .font(.title3).accessibilityHidden(true)
    }
}

#Preview("Buttons") {
    @Previewable @State var choice = 1
    ScrollView {
        VStack(spacing: 16) {
            Button("Continue") {}.buttonStyle(.main)
            Button("Delete 4 Photos") {}.buttonStyle(.mainDelete)
            Button("Select Photos to Delete") {}.buttonStyle(.mainDelete).disabled(true)
            HStack { Button("Review") {}.buttonStyle(.compactMain); Button("Not now") {}.buttonStyle(.compactQuiet) }
            HStack { Button("Undo") {}.buttonStyle(.soft); Button("Review") {}.buttonStyle(.softMain) }
            Segments(label: "When", selection: $choice, choices: [.init(value: 1, name: "By hand"), .init(value: 2, name: "On change"), .init(value: 3, name: "Daily", isEnabled: false)])
            PlainWideButton(title: "Not now") {}
        }
        .padding(20)
    }
    .themed()
}

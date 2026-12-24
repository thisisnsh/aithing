import SwiftUI

/// Narrows down what is on a page.
struct SearchField: View {
    let prompt: LocalizedStringKey
    @Binding var text: String

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondaryText).accessibilityHidden(true)
            TextField(prompt, text: $text, prompt: Text(prompt).foregroundStyle(.secondaryText))
                .textInputAutocapitalization(.never).autocorrectionDisabled().submitLabel(.search)
            if !text.isEmpty {
                Button("Clear", systemImage: "xmark.circle.fill") { text = "" }
                    .labelStyle(.iconOnly).foregroundStyle(.secondaryText).frame(minWidth: 44, minHeight: 44).contentShape(.rect)
            }
        }
        .padding(.leading, 16).padding(.trailing, text.isEmpty ? 16 : 2).frame(minHeight: 50)
        .background(.group, in: .rect(cornerRadius: 24))
        .accessibilityAddTraits(.isSearchField)
    }
}

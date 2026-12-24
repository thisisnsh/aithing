import SwiftUI

/// A page whose rows can be swiped or moved, with the same title and margins as any other.
struct ListPage<Content: View>: View {
    let title: String
    var detail: String?
    @ViewBuilder let content: Content

    var body: some View {
        List {
            Group {
                PageTitle(title: title, detail: detail).padding(.top, 8).padding(.bottom, 18)
                content
            }
            .listRowInsets(EdgeInsets(top: 0, leading: 20, bottom: 0, trailing: 20))
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
        }
        .listStyle(.plain)
        .environment(\.defaultMinListRowHeight, 1)
        .foregroundStyle(.ink)
        .scrollDismissesKeyboard(.interactively)
        .themed()
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(removing: .title)
    }
}

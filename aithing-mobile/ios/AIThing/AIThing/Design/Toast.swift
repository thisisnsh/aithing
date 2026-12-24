import SwiftUI

/// A short message after something happened, with a way to take it back.
struct Toast: Identifiable {
    let id = UUID()
    let text: String
    var symbol = "checkmark"
    var undo: (@MainActor () async -> Void)?
}

struct ToastView: View {
    let toast: Toast
    let close: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: toast.symbol).accessibilityHidden(true)
            Text(toast.text).lineLimit(2)
            if let undo = toast.undo {
                Button("Undo") {
                    close()
                    Task { await undo() }
                }
                .fontWeight(.bold).foregroundStyle(.themeTint).frame(minWidth: 44, minHeight: 44).contentShape(.rect)
            }
        }
        .font(.subheadline.weight(.semibold)).foregroundStyle(.ink)
        .padding(.leading, 20).padding(.trailing, toast.undo == nil ? 20 : 14)
        .frame(minHeight: 48)
        .glassEffect(.regular.interactive())
        .padding(.horizontal, 20)
        .accessibilityElement(children: .contain)
        // Long enough to read it, and longer if there is something to press.
        .task(id: toast.id) {
            AccessibilityNotification.Announcement(toast.text).post()
            try? await Task.sleep(for: .seconds(toast.undo == nil ? 2.6 : 6))
            if !Task.isCancelled { close() }
        }
    }
}

#Preview { ToastView(toast: Toast(text: "4 photos moved to Recently Deleted", undo: {})) {}.frame(maxHeight: .infinity).themed() }

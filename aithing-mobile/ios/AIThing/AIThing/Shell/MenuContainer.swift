import SwiftUI

/// Home slides aside to show the menu behind it, and follows the finger while it does. The
/// only container in the app that isn't the system's.
struct MenuContainer<Menu: View, Content: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Binding var isOpen: Bool
    /// Only on Home. Elsewhere, the same swipe goes back.
    let canOpen: Bool
    @ViewBuilder var menu: Menu
    @ViewBuilder var content: Content

    /// How far the menu is open, from 0 to 1, while a finger moves it.
    @State private var dragged: CGFloat?
    @AccessibilityFocusState private var isMenuFocused: Bool

    private var progress: CGFloat { dragged ?? (isOpen ? 1 : 0) }

    var body: some View {
        GeometryReader { geometry in
            let width = min(318, geometry.size.width - 64)
            ZStack(alignment: .leading) {
                if progress > 0 {
                    menu.frame(width: reduceMotion ? geometry.size.width : width)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                        .background { Rectangle().fill(.group).ignoresSafeArea() }
                        .opacity(reduceMotion ? progress : 1)
                        .accessibilityAddTraits(.isModal)
                        .accessibilityAction(.escape) { isOpen = false }
                        .accessibilityFocused($isMenuFocused)
                }
                content
                    .allowsHitTesting(progress == 0)
                    .accessibilityHidden(isOpen)
                    .mask { RoundedRectangle(cornerRadius: progress == 0 || reduceMotion ? 0 : 44).ignoresSafeArea() }
                    .background {
                        if progress > 0, !reduceMotion {
                            RoundedRectangle(cornerRadius: 44).fill(.screen).shadow(color: .black.opacity(0.24 * progress), radius: 30, y: 10)
                                .ignoresSafeArea()
                        }
                    }
                    .overlay { handle(width) }
                    .scaleEffect(reduceMotion ? 1 : 1 - 0.08 * progress)
                    .offset(x: reduceMotion ? 0 : width * progress)
                    // Without motion the menu only fades in, on top.
                    .opacity(reduceMotion ? 1 - progress : 1)
                    .zIndex(reduceMotion ? -1 : 1)
            }
        }
        .animation(dragged == nil ? (reduceMotion ? .easeInOut(duration: 0.2) : .smooth(duration: 0.42)) : nil, value: progress)
        .onChange(of: isOpen) { if isOpen { isMenuFocused = true } }
        .sensoryFeedback(.selection, trigger: isOpen)
    }

    /// A strip along the edge while closed, and all of Home while open.
    @ViewBuilder private func handle(_ width: CGFloat) -> some View {
        let drag = DragGesture(minimumDistance: 6, coordinateSpace: .global)
            .onChanged { value in
                dragged = min(max((isOpen ? 1 : 0) + value.translation.width / width, 0), 1)
            }
            .onEnded { value in
                let end = (isOpen ? 1 : 0) + value.predictedEndTranslation.width / width
                dragged = nil
                isOpen = end > 0.5
            }
        if isOpen || (dragged ?? 0) > 0 {
            Color.clear.contentShape(.rect).ignoresSafeArea()
                .onTapGesture { isOpen = false }
                .gesture(drag)
                .accessibilityElement().accessibilityLabel("Close Menu").accessibilityAddTraits(.isButton)
                .accessibilityAction { isOpen = false }
        } else if canOpen {
            Color.clear.frame(width: 18).contentShape(.rect).ignoresSafeArea()
                .gesture(drag)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityHidden(true)
        }
    }
}

#Preview {
    @Previewable @State var isOpen = true
    MenuContainer(isOpen: $isOpen, canOpen: true) { Text("Menu").padding(40) } content: {
        NavigationStack { Page(title: "Worth a look") { Button("Menu") { isOpen = true } } }
    }
}

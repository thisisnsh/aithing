import AIThingCore
import SwiftUI

extension ThemeColor {
    var color: Color { Color(red: red, green: green, blue: blue) }
}

extension Theme {
    func palette(_ scheme: ColorScheme) -> ThemePalette { scheme == .dark ? dark : light }

    var design: SwiftUI.Font.Design {
        switch font {
        case .standard: .default
        case .rounded: .rounded
        case .serif: .serif
        case .monospaced: .monospaced
        }
    }
}

/// The one place that applies the theme. `ThemedList`, `ThemedForm` and `themed()` cover
/// every screen, so no view names a color or font of its own.
private struct Themed: ViewModifier {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        let palette = model.settings.theme.palette(scheme)
        content
            .scrollContentBackground(.hidden)
            .background { palette.background.color.ignoresSafeArea() }
            // No color for all text: it would also apply to buttons, and make "Erase"
            // look like any other row.
            .environment(\.theme, model.settings.theme)
            .fontDesign(model.settings.theme.design)
            .tint(palette.accent.color)
    }
}

/// The label of a filled button is black or white, whichever suits the accent color.
private struct ProminentButton: ViewModifier {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        content.buttonStyle(.glassProminent)
            .foregroundStyle(model.settings.theme.palette(scheme).accent.readable.color)
    }
}

extension EnvironmentValues {
    @Entry fileprivate var theme = Theme.classic
}

/// Used in place of `.secondary`, which text resolves to the system's own gray.
struct SecondaryText: ShapeStyle {
    func resolve(in environment: EnvironmentValues) -> Color {
        environment.theme.palette(environment.colorScheme).secondaryText.color
    }
}

extension ShapeStyle where Self == SecondaryText {
    static var secondaryText: SecondaryText { SecondaryText() }
}

private struct CardColor: ShapeStyle {
    let theme: Theme
    func resolve(in environment: EnvironmentValues) -> Color { theme.palette(environment.colorScheme).card.color }
}

extension View {
    func themed() -> some View { modifier(Themed()) }
    func prominentButton() -> some View { modifier(ProminentButton()) }
}

extension Theme {
    /// Rows and cards, in light or dark as needed.
    var card: some ShapeStyle { CardColor(theme: self) }
}

struct ThemedList<Content: View>: View {
    @Environment(AppModel.self) private var model
    @ViewBuilder let content: Content

    var body: some View {
        List { Group { content }.listRowBackground(Rectangle().fill(model.settings.theme.card)) }.themed()
    }
}

struct ThemedForm<Content: View>: View {
    @Environment(AppModel.self) private var model
    @ViewBuilder let content: Content

    var body: some View {
        Form { Group { content }.listRowBackground(Rectangle().fill(model.settings.theme.card)) }.themed()
    }
}

/// What SwiftUI can't reach: light or dark for whole windows, sheets included, and the
/// font of navigation titles.
@MainActor
enum WindowLook {
    static func font(_ theme: Theme, _ style: UIFont.TextStyle, _ weight: UIFont.Weight = .regular) -> UIFont {
        let size = UIFontDescriptor.preferredFontDescriptor(withTextStyle: style).pointSize
        let base = UIFont.systemFont(ofSize: size, weight: weight)
        let design: UIFontDescriptor.SystemDesign = switch theme.font {
        case .standard: .default
        case .rounded: .rounded
        case .serif: .serif
        case .monospaced: .monospaced
        }
        return base.fontDescriptor.withDesign(design).map { UIFont(descriptor: $0, size: size) } ?? base
    }

    static func apply(_ theme: Theme, _ appearance: Appearance) {
        let color = UIColor { UIColor(theme.palette($0.userInterfaceStyle == .dark ? .dark : .light).text.color) }
        func style(_ bar: UINavigationBar) {
            bar.titleTextAttributes = [.font: font(theme, .headline, .semibold), .foregroundColor: color]
            bar.largeTitleTextAttributes = [.font: font(theme, .largeTitle, .bold), .foregroundColor: color]
        }
        // For bars made from now on, and for those on screen.
        style(UINavigationBar.appearance())
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
            for window in scene.windows {
                window.overrideUserInterfaceStyle = switch appearance {
                case .system: .unspecified
                case .light: .light
                case .dark: .dark
                }
                var views: [UIView] = [window]
                while let view = views.popLast() {
                    if let bar = view as? UINavigationBar { style(bar) } else { views += view.subviews }
                }
            }
        }
    }
}

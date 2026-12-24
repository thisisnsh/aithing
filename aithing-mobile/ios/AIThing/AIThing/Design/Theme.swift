import AIThingCore
import SwiftUI

extension ThemeColor {
    var color: Color { Color(red: red, green: green, blue: blue) }
}

extension Theme {
    func palette(_ scheme: ColorScheme) -> ThemePalette { scheme == .dark ? dark : light }
}

extension EnvironmentValues {
    @Entry var theme = Theme.paper
}

/// A color of the theme, in light or dark as needed. No view names one of its own.
struct ThemePaint: ShapeStyle {
    enum Role: Sendable { case background, group, text, secondaryText, tint, onTint, switchTint, delete, onDelete, line, warning }

    let role: Role

    func resolve(in environment: EnvironmentValues) -> Color {
        let palette = environment.theme.palette(environment.colorScheme), isDark = environment.colorScheme == .dark
        return switch role {
        case .background: palette.background.color
        case .group: palette.group.color
        case .text: palette.text.color
        case .secondaryText: palette.secondaryText.color
        case .tint: palette.tint.color
        case .onTint: palette.onTint.color
        case .switchTint: palette.switchTint.color
        case .delete: palette.delete.color
        case .onDelete: palette.onDelete.color
        case .line: palette.text.color.opacity(environment.colorSchemeContrast == .increased ? 0.4 : 0.1)
        // Dark enough to read on a light background, which the system's orange isn't.
        case .warning: isDark ? Color(red: 1, green: 0.72, blue: 0.35) : Color(red: 0.62, green: 0.32, blue: 0)
        }
    }
}

extension ShapeStyle where Self == ThemePaint {
    static var screen: ThemePaint { ThemePaint(role: .background) }
    static var group: ThemePaint { ThemePaint(role: .group) }
    static var ink: ThemePaint { ThemePaint(role: .text) }
    /// Used in place of `.secondary`, which text resolves to the system's own gray.
    static var secondaryText: ThemePaint { ThemePaint(role: .secondaryText) }
    static var themeTint: ThemePaint { ThemePaint(role: .tint) }
    static var onTint: ThemePaint { ThemePaint(role: .onTint) }
    static var switchTint: ThemePaint { ThemePaint(role: .switchTint) }
    static var delete: ThemePaint { ThemePaint(role: .delete) }
    static var onDelete: ThemePaint { ThemePaint(role: .onDelete) }
    static var line: ThemePaint { ThemePaint(role: .line) }
    /// Always next to a symbol or words that say the same.
    static var warning: ThemePaint { ThemePaint(role: .warning) }
}

/// Behind a whole screen, sheets included.
private struct Themed: ViewModifier {
    @Environment(\.theme) private var theme
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        content
            .scrollContentBackground(.hidden)
            .background { Rectangle().fill(.screen).ignoresSafeArea() }
            // Symbols in bars and links are plain. The tint is for what a screen is about.
            .tint(theme.palette(scheme).text.color)
    }
}

extension View {
    func themed() -> some View { modifier(Themed()) }
}

/// For editors made of system controls. Everything else is a `Page`.
struct ThemedList<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        List { Group { content }.listRowBackground(Rectangle().fill(.group)) }.themed()
    }
}

struct ThemedForm<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        Form { Group { content }.listRowBackground(Rectangle().fill(.group)) }.themed()
    }
}

/// Light or dark for whole windows, so that sheets and system pickers follow too.
@MainActor
enum WindowLook {
    static func apply(_ appearance: Appearance) {
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
            for window in scene.windows {
                window.overrideUserInterfaceStyle = switch appearance {
                case .system: .unspecified
                case .light: .light
                case .dark: .dark
                }
            }
        }
    }
}

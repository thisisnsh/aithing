import Foundation

/// Light or dark, or whatever the iPhone is set to.
public enum Appearance: String, CaseIterable, Codable, Sendable { case system, light, dark }

/// A color as 0xRRGGBB, so that contrast can be checked in tests.
public struct ThemeColor: Hashable, Sendable {
    public let red, green, blue: Double

    public init(_ value: UInt32) {
        red = Double(value >> 16 & 0xFF) / 255
        green = Double(value >> 8 & 0xFF) / 255
        blue = Double(value & 0xFF) / 255
    }

    private var luminance: Double {
        func linear(_ value: Double) -> Double { value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }

    /// From 1 for the same color to 21 for black on white. Text needs 4.5 (WCAG AA).
    public func contrast(with other: ThemeColor) -> Double {
        let (a, b) = (luminance, other.luminance)
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }

    /// Black or white, whichever can be read better on this color.
    public var readable: ThemeColor {
        let white = ThemeColor(0xFFFFFF), black = ThemeColor(0x000000)
        return contrast(with: white) >= contrast(with: black) ? white : black
    }
}

public struct ThemePalette: Hashable, Sendable {
    public let background: ThemeColor
    /// Rows of a list, and cards.
    public let card: ThemeColor
    public let text: ThemeColor
    public let secondaryText: ThemeColor
    /// Buttons, links and icons.
    public let accent: ThemeColor

    init(_ background: UInt32, card: UInt32, text: UInt32, secondary: UInt32, accent: UInt32) {
        self.background = ThemeColor(background)
        self.card = ThemeColor(card)
        self.text = ThemeColor(text)
        secondaryText = ThemeColor(secondary)
        self.accent = ThemeColor(accent)
    }
}

/// A look for the whole app: a font, and colors for light and dark.
public struct Theme: Identifiable, Hashable, Sendable {
    /// Fonts that come with iOS and grow with the text size.
    public enum Font: Sendable { case standard, rounded, serif, monospaced }

    /// Saved in settings, so it has to stay the same.
    public let id: String
    public let name: String
    public let font: Font
    public let light: ThemePalette
    public let dark: ThemePalette

    public static let all = [classic, rose, forest, graphite]

    /// The saved theme, or Classic if it's not known.
    public static func named(_ id: String) -> Theme { all.first { $0.id == id } ?? classic }

    public static let classic = Theme(
        id: "classic", name: "Classic", font: .standard,
        light: ThemePalette(0xF2F2F7, card: 0xFFFFFF, text: 0x000000, secondary: 0x636368, accent: 0x0062CC),
        dark: ThemePalette(0x000000, card: 0x1C1C1E, text: 0xFFFFFF, secondary: 0x9E9EA5, accent: 0x4DA3FF))

    static let rose = Theme(
        id: "rose", name: "Rose", font: .rounded,
        light: ThemePalette(0xFAEBEF, card: 0xFFF9FA, text: 0x33141D, secondary: 0x754D59, accent: 0xB4236A),
        dark: ThemePalette(0x1A0E12, card: 0x2E1B23, text: 0xF7E3E8, secondary: 0xB8949E, accent: 0xFF8FB8))

    static let forest = Theme(
        id: "forest", name: "Forest", font: .serif,
        light: ThemePalette(0xECF1E8, card: 0xF9FBF6, text: 0x18261A, secondary: 0x52624F, accent: 0x4F6512),
        dark: ThemePalette(0x0F1612, card: 0x1E2A21, text: 0xE3ECDF, secondary: 0xA3B39F, accent: 0xB5D46A))

    static let graphite = Theme(
        id: "graphite", name: "Graphite", font: .monospaced,
        light: ThemePalette(0xE9EBEE, card: 0xF7F8FA, text: 0x23272D, secondary: 0x545B65, accent: 0x3F5673),
        dark: ThemePalette(0x16181C, card: 0x262A30, text: 0xE1E4E8, secondary: 0xA9B0BA, accent: 0xA9C1E0))
}

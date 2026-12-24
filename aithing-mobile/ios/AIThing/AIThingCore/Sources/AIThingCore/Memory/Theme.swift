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
}

public struct ThemePalette: Hashable, Sendable {
    public let background: ThemeColor
    /// Groups of rows, fields and quiet buttons.
    public let group: ThemeColor
    public let text: ThemeColor
    public let secondaryText: ThemeColor
    /// Main buttons, links and selections.
    public let tint: ThemeColor
    public let onTint: ThemeColor
    /// Behind the white knob of a switch, which a light tint would hide.
    public let switchTint: ThemeColor
    /// Only for deleting.
    public let delete: ThemeColor
    public let onDelete: ThemeColor

    static func light(_ background: UInt32, group: UInt32, tint: UInt32) -> ThemePalette {
        ThemePalette(
            background: ThemeColor(background), group: ThemeColor(group), text: ThemeColor(0x0D0D0F), secondaryText: ThemeColor(0x66666C),
            tint: ThemeColor(tint), onTint: ThemeColor(0xFFFFFF), switchTint: ThemeColor(tint),
            delete: ThemeColor(0xC81F19), onDelete: ThemeColor(0xFFFFFF))
    }

    /// Every theme is equally dark. Only the tint differs.
    static func dark(tint: UInt32, switchTint: UInt32) -> ThemePalette {
        ThemePalette(
            background: ThemeColor(0x0C0C0E), group: ThemeColor(0x1C1C20), text: ThemeColor(0xF5F5F7), secondaryText: ThemeColor(0xA0A0A8),
            tint: ThemeColor(tint), onTint: ThemeColor(0x0C0C0E), switchTint: ThemeColor(switchTint),
            delete: ThemeColor(0xFF6961), onDelete: ThemeColor(0x210503))
    }
}

/// The colors of the whole app, for light and dark.
public struct Theme: Identifiable, Hashable, Sendable {
    /// Saved in settings, so it has to stay the same.
    public let id: String
    public let name: String
    public let light: ThemePalette
    public let dark: ThemePalette

    public static let all = [paper, dusk, ocean, forest]

    /// The saved theme, or Paper if there is none by that name anymore.
    public static func named(_ id: String) -> Theme { all.first { $0.id == id } ?? paper }

    public static let paper = Theme(
        id: "paper", name: "Paper", light: .light(0xFFFFFF, group: 0xF3F3F5, tint: 0x0D0D0F), dark: .dark(tint: 0xF5F5F7, switchTint: 0x84848C))
    static let dusk = Theme(
        id: "dusk", name: "Dusk", light: .light(0xFBF6F6, group: 0xF3E9EA, tint: 0x8D3A55), dark: .dark(tint: 0xF0A6BB, switchTint: 0xB4607A))
    static let ocean = Theme(
        id: "ocean", name: "Ocean", light: .light(0xF4F8FB, group: 0xE5EEF5, tint: 0x0B5A94), dark: .dark(tint: 0x86C3F0, switchTint: 0x3C82B8))
    static let forest = Theme(
        id: "forest", name: "Forest", light: .light(0xF6F8F3, group: 0xE8EEE1, tint: 0x3C6322), dark: .dark(tint: 0xA9CF8C, switchTint: 0x5F8A41))
}

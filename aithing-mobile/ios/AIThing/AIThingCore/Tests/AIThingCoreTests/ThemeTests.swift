import Foundation
import Testing
@testable import AIThingCore

@Suite struct ThemeTests {
    @Test func everythingCanBeRead() {
        for theme in Theme.all {
            for palette in [theme.light, theme.dark] {
                for behind in [palette.background, palette.group] {
                    for front in [palette.text, palette.secondaryText, palette.tint, palette.delete] {
                        #expect(front.contrast(with: behind) >= 4.5, "\(theme.name)")
                    }
                    // A switch that is on, and its knob.
                    #expect(palette.switchTint.contrast(with: behind) >= 3, "\(theme.name)")
                }
                #expect(palette.onTint.contrast(with: palette.tint) >= 4.5, "\(theme.name)")
                #expect(palette.onDelete.contrast(with: palette.delete) >= 4.5, "\(theme.name)")
                #expect(ThemeColor(0xFFFFFF).contrast(with: palette.switchTint) >= 3, "\(theme.name)")
            }
        }
    }

    @Test func themesThatAreGoneBecomePaper() {
        #expect(Theme.all.map(\.name) == ["Paper", "Dusk", "Ocean", "Forest"])
        for old in ["classic", "rose", "graphite", "gone"] { #expect(Theme.named(old) == .paper) }
        #expect(Theme.named("forest").name == "Forest")
    }

    @Test func contrastIsMeasuredCorrectly() {
        #expect(abs(ThemeColor(0x000000).contrast(with: ThemeColor(0xFFFFFF)) - 21) < 0.01)
        #expect(ThemeColor(0x336699).contrast(with: ThemeColor(0x336699)) == 1)
    }

    @Test func aDamagedLookFallsBack() throws {
        let settings = try JSONDecoder().decode(AppSettings.self, from: Data(#"{"appearance":"neon","theme":7,"seenTips":"x"}"#.utf8))
        #expect(settings.appearance == .system && settings.theme == .paper && settings.seenTips.isEmpty)
        var changed = settings
        changed.theme = .named("ocean")
        changed.appearance = .dark
        let saved = try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(changed))
        #expect(saved.theme.id == "ocean" && saved.appearance == .dark)
    }
}

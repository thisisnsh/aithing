import Foundation
import Testing
@testable import AIThingCore

@Suite struct ThemeTests {
    @Test func everythingCanBeRead() {
        for theme in Theme.all {
            for palette in [theme.light, theme.dark] {
                for behind in [palette.background, palette.card] {
                    for front in [palette.text, palette.secondaryText, palette.accent] {
                        #expect(front.contrast(with: behind) >= 4.5, "\(theme.name)")
                    }
                }
                // The label of a filled button.
                #expect(palette.accent.readable.contrast(with: palette.accent) >= 4.5, "\(theme.name)")
            }
            #expect(theme.light.background.readable == ThemeColor(0x000000) && theme.dark.background.readable == ThemeColor(0xFFFFFF))
        }
    }

    @Test func idsAndFontsDiffer() {
        #expect(Set(Theme.all.map(\.id)).count == 4 && Set(Theme.all.map(\.font)).count == 4)
        #expect(Theme.named("gone") == .classic && Theme.named("forest").name == "Forest")
    }

    @Test func contrastIsMeasuredCorrectly() {
        #expect(abs(ThemeColor(0x000000).contrast(with: ThemeColor(0xFFFFFF)) - 21) < 0.01)
        #expect(ThemeColor(0x336699).contrast(with: ThemeColor(0x336699)) == 1)
    }

    @Test func aDamagedLookFallsBack() throws {
        let settings = try JSONDecoder().decode(AppSettings.self, from: Data(#"{"appearance":"neon","theme":7,"seenTips":"x"}"#.utf8))
        #expect(settings.appearance == .system && settings.theme == .classic && settings.seenTips.isEmpty)
        var changed = settings
        changed.theme = .named("rose")
        changed.appearance = .dark
        let saved = try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(changed))
        #expect(saved.theme.id == "rose" && saved.appearance == .dark)
    }
}

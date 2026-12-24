import Foundation

enum AppLinks {
    static let privacyPolicy = URL(string: "https://aithing.dev/privacy-ios")!
    static let help = URL(string: "mailto:help@aithing.dev")!
    static let source = URL(string: "https://github.com/thisisnsh/aithing")!
    /// An iCloud link to the ready-made shortcut for notes. Without one, the app explains how to
    /// make it by hand.
    static let notesShortcut: URL? = nil
}

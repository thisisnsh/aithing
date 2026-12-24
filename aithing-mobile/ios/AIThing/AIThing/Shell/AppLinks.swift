import Foundation

enum AppLinks {
    static let privacyPolicy = URL(string: "https://aithing.dev/privacy-ios")!
    static let help = URL(string: "mailto:help@aithing.dev")!
    static let source = URL(string: "https://github.com/thisisnsh/aithing")!
    /// Where a rating is written in the App Store. Nil until the app is there and has a number.
    static let rate: URL? = nil

    static func email(subject: String, body: String) -> URL? {
        var link = URLComponents(string: "mailto:help@aithing.dev")
        link?.queryItems = [.init(name: "subject", value: subject), .init(name: "body", value: body)]
        return link?.url
    }

    /// An iCloud link to the ready-made shortcut for notes. Without one, the app explains how to
    /// make it by hand.
    static let notesShortcut: URL? = nil
}

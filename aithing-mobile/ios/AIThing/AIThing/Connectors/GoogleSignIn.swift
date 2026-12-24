import AIThingCore
import AuthenticationServices
import UIKit

/// Shows Google's sign-in page in the system browser sheet. Google refuses sign-in
/// inside an app's own web view.
@MainActor
final class GoogleSignIn: NSObject, ASWebAuthenticationPresentationContextProviding {
    private var browser: ASWebAuthenticationSession?

    func run(session: GoogleSession, client: Google.ClientID, sources: Set<SourceKind>) async throws {
        let attempt = Google.Attempt(client: client, sources: sources)
        defer { browser = nil }
        let callback: URL = try await withCheckedThrowingContinuation { continuation in
            // The system hands this scheme only to this sheet, so it needs no registration.
            let browser = ASWebAuthenticationSession(url: attempt.url, callback: .customScheme(client.callbackScheme)) { url, _ in
                if let url { continuation.resume(returning: url) } else { continuation.resume(throwing: Google.SignInError.declined) }
            }
            browser.presentationContextProvider = self
            self.browser = browser
            // If it can't start, the handler above is still called with an error.
            browser.start()
        }
        try await session.finish(attempt, callback: callback)
    }

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        return scenes.first?.keyWindow ?? ASPresentationAnchor(windowScene: scenes[0])
    }
}

extension Google {
    /// The client this build came with, from Config/Google.xcconfig. Without one, people
    /// enter their own.
    static let builtInClient = (Bundle.main.infoDictionary?["GoogleClientID"] as? String).flatMap(ClientID.init)
}

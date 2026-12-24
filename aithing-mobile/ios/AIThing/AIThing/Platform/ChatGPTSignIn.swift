import AIThingCore
import AuthenticationServices
import Foundation
import Network
import UIKit

/// Listens on this iPhone for the one redirect that ends a ChatGPT sign-in. Only
/// loopback connections are accepted.
final class LoopbackListener: @unchecked Sendable {
    private let listener: NWListener
    private let queue = DispatchQueue(label: "com.thisisnsh.aithing.loopback")
    private var continuation: CheckedContinuation<URL, any Error>?
    private var result: Result<URL, any Error>?
    private(set) var port: UInt16 = 0

    init() throws {
        // Binding to 127.0.0.1 is what keeps other devices out. `acceptLocalOnly` would
        // seem to help, but on iOS it turns away loopback connections too.
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: .any)
        listener = try NWListener(using: parameters)
    }

    func start() async throws {
        try await withCheckedThrowingContinuation { (ready: CheckedContinuation<Void, any Error>) in
            nonisolated(unsafe) var pending: CheckedContinuation<Void, any Error>? = ready
            listener.stateUpdateHandler = { [self] state in
                switch state {
                case .ready:
                    port = listener.port?.rawValue ?? 0
                    pending?.resume()
                    pending = nil
                case .failed(let error):
                    pending?.resume(throwing: error)
                    pending = nil
                default: break
                }
            }
            listener.newConnectionHandler = { [self] in receive($0) }
            listener.start(queue: queue)
        }
    }

    func callback() async throws -> URL {
        try await withCheckedThrowingContinuation { continuation in
            queue.async { [self] in
                if let result { continuation.resume(with: result) } else { self.continuation = continuation }
            }
        }
    }

    func finish(_ value: Result<URL, any Error>) {
        queue.async { [self] in
            guard result == nil else { return }
            result = value
            continuation?.resume(with: value)
            continuation = nil
            // Give the browser a moment to receive the page.
            queue.asyncAfter(deadline: .now() + 1) { [listener] in listener.cancel() }
        }
    }

    private func receive(_ connection: NWConnection) {
        connection.start(queue: queue)
        connection.receive(minimumIncompleteLength: 1, maximumLength: 16_384) { [self] data, _, _, _ in
            let line = data.flatMap { String(data: $0, encoding: .utf8) }?.split(separator: "\r\n").first ?? ""
            let parts = line.split(separator: " ")
            guard parts.count == 3, parts[0] == "GET", parts[1].hasPrefix("/auth/callback?"),
                  let url = URL(string: "http://127.0.0.1:\(port)\(parts[1])") else {
                // Browsers also ask for icons. Ignore everything else.
                connection.send(
                    content: Data("HTTP/1.1 404 Not Found\r\nContent-Length: 0\r\nConnection: close\r\n\r\n".utf8),
                    completion: .contentProcessed { _ in connection.cancel() })
                return
            }
            let page = "<meta name=viewport content='width=device-width'><p style='font:17px -apple-system;padding:2em'>You can return to AI Thing.</p>"
            connection.send(
                content: Data("HTTP/1.1 200 OK\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: \(page.utf8.count)\r\nConnection: close\r\n\r\n\(page)".utf8),
                completion: .contentProcessed { _ in connection.cancel() })
            finish(.success(url))
        }
    }
}

/// Shows ChatGPT's sign-in page in the system browser sheet.
@MainActor
final class ChatGPTSignIn: NSObject, ASWebAuthenticationPresentationContextProviding {
    private var browser: ASWebAuthenticationSession?

    func run(session: ChatGPTSession, hostID: String) async throws {
        let listener = try LoopbackListener()
        try await listener.start()
        let current = await session.credentials
        let attempt = ChatGPT.Attempt(
            hostID: hostID, redirectURI: ChatGPT.redirectURI(port: listener.port),
            savedClientID: current?.clientID, email: current?.email)

        // The redirect goes to the listener, so this scheme is never used.
        let browser = ASWebAuthenticationSession(url: attempt.url, callback: .customScheme("aithing-unused")) { _, _ in
            listener.finish(.failure(ChatGPT.SignInError.declined))
        }
        browser.presentationContextProvider = self
        self.browser = browser
        guard browser.start() else {
            listener.finish(.failure(ChatGPT.SignInError.invalidCallback))
            throw ChatGPT.SignInError.invalidCallback
        }
        defer {
            browser.cancel()
            self.browser = nil
        }
        try await session.finish(attempt, callback: try await listener.callback())
    }

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        return scenes.first?.keyWindow ?? ASPresentationAnchor(windowScene: scenes[0])
    }
}

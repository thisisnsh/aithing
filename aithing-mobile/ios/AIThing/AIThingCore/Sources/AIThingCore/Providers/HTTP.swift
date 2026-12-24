import Foundation

public struct HTTPReply: Sendable {
    public let status: Int
    public let body: Data

    public init(status: Int, body: Data) {
        self.status = status
        self.body = body
    }
}

/// Lets tests stand in for the network.
public protocol HTTPTransport: Sendable {
    func data(for request: URLRequest) async throws -> HTTPReply
    /// Lines of the body as they arrive. A failed status returns the whole body instead.
    func lines(for request: URLRequest) async throws -> (failure: HTTPReply?, lines: AsyncThrowingStream<String, any Error>)
}

/// No cookies, cache or stored credentials, and no redirects to another host, which
/// could carry an API key somewhere the user never entered.
public final class SecureTransport: NSObject, HTTPTransport, URLSessionTaskDelegate {
    private let session: URLSession

    public override init() {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.urlCredentialStorage = nil
        configuration.urlCache = nil
        configuration.httpShouldSetCookies = false
        session = URLSession(configuration: configuration)
    }

    public func data(for request: URLRequest) async throws -> HTTPReply {
        let (data, response) = try await session.data(for: request, delegate: self)
        guard let response = response as? HTTPURLResponse else { throw ProviderError.invalidResponse }
        return HTTPReply(status: response.statusCode, body: data)
    }

    public func lines(
        for request: URLRequest
    ) async throws -> (failure: HTTPReply?, lines: AsyncThrowingStream<String, any Error>) {
        let (bytes, response) = try await session.bytes(for: request, delegate: self)
        guard let response = response as? HTTPURLResponse else { throw ProviderError.invalidResponse }
        guard (200..<300).contains(response.statusCode) else {
            var body = Data()
            for try await byte in bytes where body.count < 20_000 { body.append(byte) }
            return (HTTPReply(status: response.statusCode, body: body), AsyncThrowingStream { $0.finish() })
        }
        return (nil, AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    for try await line in bytes.lines { continuation.yield(line) }
                    continuation.finish()
                } catch { continuation.finish(throwing: error) }
            }
            continuation.onTermination = { _ in task.cancel() }
        })
    }

    public func urlSession(
        _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest
    ) async -> URLRequest? {
        let original = task.originalRequest?.url
        let isSameServer = original?.host == request.url?.host && original?.port == request.url?.port
            && original?.scheme == request.url?.scheme
        return isSameServer ? request : nil
    }
}

extension HTTPReply {
    /// The provider's own message is shown, shortened, but never logged.
    var error: ProviderError {
        struct Body: Decodable {
            struct Detail: Decodable { let message: String?; let code: String? }
            let error: Detail?
            let detail: String?
        }
        let decoded = try? JSONDecoder().decode(Body.self, from: body)
        let message = (decoded?.error?.message ?? decoded?.detail).map { String($0.prefix(300)) }
        return ProviderError(status: status, code: decoded?.error?.code, message: message)
    }
}

extension ProviderError {
    init(status: Int, code: String?, message: String?) {
        if code == "subscription_sharing_usage_limit_exceeded" { self = .usageLimitReached; return }
        self = switch status {
        case 401: .unauthorized
        case 403: .forbidden(message)
        case 404: .modelNotFound
        case 429: .rateLimited
        default: .server(status, message)
        }
    }
}

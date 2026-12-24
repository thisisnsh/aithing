import CryptoKit
import Foundation

/// The parts of OAuth 2.0 that every sign-in in the app shares.
enum OAuth {
    /// 256 random bits for a state, nonce or PKCE verifier.
    static func random() -> String {
        var generator = SystemRandomNumberGenerator()
        return ChatGPT.base64URL(Data((0..<32).map { _ in UInt8.random(in: .min ... .max, using: &generator) }))
    }

    static func challenge(_ verifier: String) -> String {
        ChatGPT.base64URL(Data(SHA256.hash(data: Data(verifier.utf8))))
    }

    static func url(_ base: URL, _ items: [URLQueryItem]) -> URL {
        var parts = URLComponents(url: base, resolvingAgainstBaseURL: false)!
        parts.queryItems = items
        // "+" is legal in a query but often read as a space.
        parts.percentEncodedQuery = parts.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        return parts.url!
    }

    /// A callback value, or nil if it's missing or given more than once.
    static func value(_ name: String, in callback: URL) -> String? {
        let items = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems ?? []
        let values = items.filter { $0.name == name }.compactMap(\.value)
        return values.count == 1 ? values[0] : nil
    }

    static func form(_ url: URL, _ fields: [String: String]) -> URLRequest {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        func encode(_ text: String) -> String { text.addingPercentEncoding(withAllowedCharacters: allowed)! }
        var request = URLRequest(url: url, timeoutInterval: 30)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data(fields.sorted { $0.key < $1.key }
            .map { "\(encode($0.key))=\(encode($0.value))" }.joined(separator: "&").utf8)
        return request
    }
}

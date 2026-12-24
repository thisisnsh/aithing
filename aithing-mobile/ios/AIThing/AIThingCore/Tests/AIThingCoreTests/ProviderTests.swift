import CryptoKit
import Foundation
import Security
import Testing
@testable import AIThingCore

private final class FakeTransport: HTTPTransport, @unchecked Sendable {
    var replies: [String: HTTPReply] = [:]
    var stream: [String] = []
    private(set) var requests: [URLRequest] = []

    func data(for request: URLRequest) async throws -> HTTPReply {
        requests.append(request)
        return replies[request.url!.lastPathComponent] ?? HTTPReply(status: 404, body: Data())
    }

    func lines(for request: URLRequest) async throws -> (failure: HTTPReply?, lines: AsyncThrowingStream<String, any Error>) {
        requests.append(request)
        if let failure = replies[request.url!.lastPathComponent] { return (failure, AsyncThrowingStream { $0.finish() }) }
        return (nil, AsyncThrowingStream { for line in stream { $0.yield(line) }; $0.finish() })
    }
}

private func collect(_ model: some LanguageModel, web: Bool = false) async throws -> String {
    var text = ""
    for try await part in model.stream([PromptMessage(.system, "Be brief"), PromptMessage(.user, "Hi")],
                                       options: GenerationOptions(usesWebSearch: web)) { text += part }
    return text
}

@Suite struct EndpointTests {
    @Test(arguments: [
        "http://localhost:11434", "http://192.168.1.20:11434", "http://10.0.0.2", "http://172.20.1.1", "http://mac.local:11434",
        "http://100.100.1.1", "http://[::1]:8080", "http://[fd00::1]",
    ])
    func localAddressesMayUseHTTP(address: String) throws {
        #expect(try EndpointPolicy.check(URL(string: address)!) == .unencryptedLocal)
    }

    @Test(arguments: [
        "http://example.com", "http://8.8.8.8", "http://172.32.0.1", "http://192.168.1.1.example.com", "http://100.128.0.1", "http://fd.example.com",
    ])
    func publicAddressesNeedHTTPS(address: String) {
        #expect(throws: EndpointPolicy.Rejection.needsHTTPS) { try EndpointPolicy.check(URL(string: address)!) }
    }

    @Test func rejectsSecretsAndOtherSchemes() throws {
        #expect(try EndpointPolicy.check(URL(string: "https://example.com/v1")!) == .encrypted)
        for address in ["https://me:pw@example.com", "https://example.com?key=1"] {
            #expect(throws: EndpointPolicy.Rejection.containsCredentials) { try EndpointPolicy.check(URL(string: address)!) }
        }
        for address in ["ftp://example.com", "file:///etc/passwd", "example.com"] {
            #expect(throws: EndpointPolicy.Rejection.invalid) { try EndpointPolicy.check(URL(string: address)!) }
        }
    }
}

@Suite struct CompatibleModelTests {
    private let provider = Provider(
        kind: .ollama, name: "Mac", baseURL: URL(string: "http://192.168.1.2:11434")!, environment: .selfHosted)

    private func model(_ transport: FakeTransport, key: String? = nil) -> CompatibleModel {
        CompatibleModel(client: CompatibleClient(provider: provider, key: key, transport: transport), model: .init(id: "qwen"))
    }

    @Test func streamsUntilDone() async throws {
        let transport = FakeTransport()
        transport.stream = [": ping", #"data: {"choices":[{"delta":{"content":"Hel"}}]}"#, #"data: {"choices":[{"delta":{"content":"lo"}}]}"#, "data: [DONE]"]
        #expect(try await collect(model(transport, key: "k")) == "Hello")
        #expect(transport.requests[0].url?.absoluteString == "http://192.168.1.2:11434/v1/chat/completions")
        #expect(transport.requests[0].value(forHTTPHeaderField: "Authorization") == "Bearer k")
    }

    @Test func aCutOffReplyIsAnError() async {
        let transport = FakeTransport()
        transport.stream = [#"data: {"choices":[{"delta":{"content":"Hel"}}]}"#]
        await #expect(throws: ProviderError.interrupted) { try await collect(model(transport)) }
    }

    @Test func reportsServerErrors() async {
        for (status, error) in [(401, ProviderError.unauthorized), (404, .modelNotFound), (429, .rateLimited), (500, .server(500, "boom"))] {
            let transport = FakeTransport()
            transport.replies["completions"] = HTTPReply(status: status, body: Data(#"{"error":{"message":"boom"}}"#.utf8))
            await #expect(throws: error) { try await collect(model(transport)) }
        }
    }

    @Test func listsModelsWithoutGuessingAbilities() async throws {
        let transport = FakeTransport()
        transport.replies["models"] = HTTPReply(status: 200, body: Data(#"{"data":[{"id":"b"},{"id":"a"}]}"#.utf8))
        let models = try await CompatibleClient(provider: provider, key: nil, transport: transport).models()
        #expect(models.map(\.id) == ["a", "b"])
        #expect(models.allSatisfy { $0.capabilities == [.textGeneration] })
    }

    @Test func savedProviderHasNoKey() throws {
        #expect(!String(decoding: try JSONEncoder().encode(provider), as: UTF8.self).lowercased().contains("key"))
    }
}

/// Signs ID tokens the way a real identity provider does.
enum TestIdentity {
    private nonisolated(unsafe) static let privateKey = SecKeyCreateRandomKey(
        [kSecAttrKeyType: kSecAttrKeyTypeRSA, kSecAttrKeySizeInBits: 2_048] as CFDictionary, nil)!

    static func keys() -> Data {
        // PKCS#1: SEQUENCE { INTEGER n, INTEGER e }, with a fixed layout for 2048 bits.
        let der = SecKeyCopyExternalRepresentation(SecKeyCopyPublicKey(privateKey)!, nil)! as Data
        let n = der[(der.startIndex + 9)..<(der.startIndex + 9 + 256)]
        return Data(#"{"keys":[{"kty":"RSA","kid":"1","n":"\#(ChatGPT.base64URL(Data(n)))","e":"AQAB"}]}"#.utf8)
    }

    static func token(
        issuer: String = ChatGPT.issuer, audience: String = "oaiapp_1", nonce: String, expires: Double = 3_600, algorithm: String = "RS256"
    ) -> String {
        let header = ChatGPT.base64URL(Data(#"{"alg":"\#(algorithm)","kid":"1"}"#.utf8))
        let claims = ChatGPT.base64URL(Data(
            #"{"iss":"\#(issuer)","aud":"\#(audience)","sub":"u","email":"a@b.c","nonce":"\#(nonce)","exp":\#(Date.now.timeIntervalSince1970 + expires)}"#.utf8))
        let signature = SecKeyCreateSignature(
            privateKey, .rsaSignatureMessagePKCS1v15SHA256, Data("\(header).\(claims)".utf8) as CFData, nil)! as Data
        return "\(header).\(claims).\(ChatGPT.base64URL(signature))"
    }
}

@Suite struct ChatGPTTests {
    private func token(
        issuer: String = ChatGPT.issuer, audience: String = "oaiapp_1", nonce: String, expires: Double = 3_600, algorithm: String = "RS256"
    ) -> String {
        TestIdentity.token(issuer: issuer, audience: audience, nonce: nonce, expires: expires, algorithm: algorithm)
    }


    private let attempt = ChatGPT.Attempt(hostID: "urn:uuid:1", redirectURI: ChatGPT.redirectURI(port: 1455), savedClientID: nil)

    private func callback(state: String? = nil, extra: String = "&client_id=oaiapp_1") -> URL {
        URL(string: "http://127.0.0.1:1455/auth/callback?code=c&state=\(state ?? attempt.state)\(extra)")!
    }

    private func transport(idToken: String, scope: String = ChatGPT.scopes) -> FakeTransport {
        let transport = FakeTransport()
        transport.replies["jwks.json"] = HTTPReply(status: 200, body: TestIdentity.keys())
        transport.replies["token"] = HTTPReply(status: 200, body: Data(
            #"{"access_token":"at","refresh_token":"rt","id_token":"\#(idToken)","expires_in":3600,"scope":"\#(scope)"}"#.utf8))
        return transport
    }

    @Test func authorizeRequestMatchesTheDocumentation() throws {
        let items = try #require(URLComponents(url: attempt.url, resolvingAgainstBaseURL: false)?.queryItems)
        let values = Dictionary(uniqueKeysWithValues: items.map { ($0.name, $0.value ?? "") })
        #expect(attempt.url.absoluteString.hasPrefix("https://auth.openai.com/api/accounts/authorize?"))
        #expect(values["client_id"] == "dynamic_agent_client")
        #expect(values["redirect_uri"] == "http://127.0.0.1:1455/auth/callback")
        #expect(values["code_challenge"] == ChatGPT.base64URL(Data(SHA256.hash(data: Data(attempt.verifier.utf8)))))
        #expect(values["scope"]?.contains("chatgpt.tokens.use.direct") == true)
        #expect(values["agent_name_hint"] == "AI Thing")
        let again = ChatGPT.Attempt(hostID: "h", redirectURI: "r", savedClientID: "oaiapp_1")
        #expect(!again.url.absoluteString.contains("agent_name_hint"))
        #expect(again.state != attempt.state && again.nonce != attempt.nonce)
    }

    @Test func signsInAndStoresCredentials() async throws {
        let session = ChatGPTSession(credentials: nil, transport: transport(idToken: token(nonce: attempt.nonce))) { _ in }
        try await session.finish(attempt, callback: callback())
        let saved = try #require(await session.credentials)
        #expect(saved.clientID == "oaiapp_1" && saved.email == "a@b.c" && saved.refreshToken == "rt")
    }

    @Test func rejectsForgedCallbacks() async {
        let session = ChatGPTSession(credentials: nil, transport: transport(idToken: token(nonce: attempt.nonce))) { _ in }
        for url in [
            callback(state: "other"), callback(extra: ""), callback(extra: "&client_id=dynamic_agent_client"), callback(extra: "&client_id=oaiapp_1&state=x"),
        ] {
            await #expect(throws: ChatGPT.SignInError.invalidCallback) { try await session.finish(attempt, callback: url) }
        }
        let declined = URL(string: "http://127.0.0.1:1455/auth/callback?error=access_denied&state=\(attempt.state)")!
        await #expect(throws: ChatGPT.SignInError.declined) { try await session.finish(attempt, callback: declined) }
        #expect(await session.credentials == nil)
    }

    @Test func rejectsBadIdentityTokens() async {
        let good = token(nonce: attempt.nonce)
        var parts = good.split(separator: ".").map(String.init)
        parts[1] = ChatGPT.base64URL(Data(#"{"iss":"https://auth.openai.com","aud":"oaiapp_1","sub":"evil","nonce":"\#(attempt.nonce)","exp":9999999999}"#.utf8))
        for bad in [
            token(nonce: "other"), token(audience: "someone-else", nonce: attempt.nonce), token(issuer: "https://evil.example", nonce: attempt.nonce),
            token(nonce: attempt.nonce, expires: -60), token(nonce: attempt.nonce, algorithm: "none"), parts.joined(separator: "."),
        ] {
            let session = ChatGPTSession(credentials: nil, transport: transport(idToken: bad)) { _ in }
            await #expect(throws: ChatGPT.SignInError.invalidToken) { try await session.finish(attempt, callback: callback()) }
        }
    }

    @Test func signingInWithoutPlanUsageConnectsNothing() async {
        let session = ChatGPTSession(
            credentials: nil, transport: transport(idToken: token(nonce: attempt.nonce), scope: "openid email")) { _ in }
        await #expect(throws: ChatGPT.SignInError.planUsageNotGranted) { try await session.finish(attempt, callback: callback()) }
        #expect(await session.credentials == nil)
    }

    private func credentials(expiresIn: Double) -> ChatGPT.Credentials {
        .init(clientID: "oaiapp_1", accessToken: "old", refreshToken: "r0", idToken: "i", expires: .now + expiresIn, subject: "u")
    }

    @Test func refreshesOnceAndKeepsTheNewToken() async throws {
        let transport = transport(idToken: "i")
        let session = ChatGPTSession(credentials: credentials(expiresIn: 10), transport: transport) { _ in }
        async let a = session.accessToken()
        async let b = session.accessToken()
        #expect(try await [a, b] == ["at", "at"])
        #expect(transport.requests.count == 1)
        #expect(await session.credentials?.refreshToken == "rt")
    }

    @Test func onlyAFinalErrorEndsTheSession() async {
        let transport = FakeTransport()
        transport.replies["token"] = HTTPReply(status: 503, body: Data())
        let session = ChatGPTSession(credentials: credentials(expiresIn: 0), transport: transport) { _ in }
        await #expect(throws: (any Error).self) { try await session.accessToken() }
        #expect(await session.credentials != nil)
        transport.replies["token"] = HTTPReply(status: 400, body: Data(#"{"error":"invalid_grant"}"#.utf8))
        await #expect(throws: ChatGPT.SignInError.signedOut) { try await session.accessToken() }
        #expect(await session.credentials == nil)
    }

    private func model(_ transport: FakeTransport) -> ChatGPTModel {
        ChatGPTModel(
            session: ChatGPTSession(credentials: credentials(expiresIn: 3_600), transport: transport) { _ in },
            provider: Provider(id: ChatGPT.providerID, kind: .chatGPT, name: "ChatGPT", baseURL: ChatGPT.api, environment: .cloud),
            model: .init(id: "gpt"))
    }

    @Test func requestUsesOnlyAcceptedFields() async throws {
        let transport = FakeTransport()
        transport.stream = [#"data: {"type":"response.output_text.delta","delta":"Hi"}"#, #"data: {"type":"response.completed","response":{}}"#]
        #expect(try await collect(model(transport), web: true) == "Hi")
        let body = try #require(JSONSerialization.jsonObject(with: transport.requests[0].httpBody!) as? [String: Any])
        #expect(Set(body.keys) == ["model", "input", "instructions", "tools", "store", "stream"])
        #expect(body["store"] as? Bool == false && body["stream"] as? Bool == true)
        #expect((body["input"] as? [[String: String]])?.map { $0["role"] } == ["user"])
    }

    @Test func failuresInsideTheStreamAreReported() async {
        let transport = FakeTransport()
        transport.stream = [#"data: {"type":"response.failed","response":{"error":{"code":"subscription_sharing_usage_limit_exceeded","message":"x"}}}"#]
        await #expect(throws: ProviderError.usageLimitReached) { try await collect(model(transport)) }
        transport.stream = [#"data: {"type":"response.output_text.delta","delta":"Hi"}"#]
        await #expect(throws: ProviderError.interrupted) { try await collect(model(transport)) }
    }
}

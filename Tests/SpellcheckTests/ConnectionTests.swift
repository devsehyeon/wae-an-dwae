import Security
import XCTest
@testable import Spellcheck

/// Serves canned responses to URLSession and records what was sent.
final class MockURLProtocol: URLProtocol {
    struct Reply {
        var status = 200
        var headers: [String: String] = [:]
        var body = Data()
    }

    nonisolated(unsafe) static var reply = Reply()
    nonisolated(unsafe) static var lastRequest: URLRequest?
    nonisolated(unsafe) static var lastBody: [String: Any] = [:]

    static var session: URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MockURLProtocol.self]
        return URLSession(configuration: configuration)
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        Self.lastRequest = request
        var data = request.httpBody ?? Data()
        if data.isEmpty, let stream = request.httpBodyStream {
            stream.open()
            var buffer = [UInt8](repeating: 0, count: 4096)
            while stream.hasBytesAvailable {
                let count = stream.read(&buffer, maxLength: buffer.count)
                if count <= 0 { break }
                data.append(buffer, count: count)
            }
            stream.close()
        }
        Self.lastBody = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        let reply = Self.reply
        let response = HTTPURLResponse(url: request.url!, statusCode: reply.status, httpVersion: "HTTP/1.1",
                                       headerFields: reply.headers)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: reply.body)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

final class CorrectorTests: XCTestCase {
    private let base = URL(string: "https://example.test/v1")!

    private func corrector(_ backend: Corrector.Backend) -> Corrector {
        var corrector = Corrector(backend: backend, instructions: "맞춤법만 고쳐라")
        corrector.session = MockURLProtocol.session
        return corrector
    }

    private func sse(_ events: [[String: Any]]) -> Data {
        var text = ""
        for event in events {
            let data = try! JSONSerialization.data(withJSONObject: event)
            text += "event: \(event["type"]!)\ndata: \(String(data: data, encoding: .utf8)!)\n\n"
        }
        return Data(text.utf8)
    }

    // MARK: Responses (ChatGPT plan and OpenAI key)

    func testResponsesStreamsTextAndSendsPlanSafeBody() async throws {
        MockURLProtocol.reply = .init(headers: ["Content-Type": "text/event-stream"], body: sse([
            ["type": "response.created"],
            ["type": "response.output_text.delta", "delta": "다음 주쯤 "],
            ["type": "response.output_text.delta", "delta": "보내 드릴게요."],
            ["type": "response.completed", "response": ["status": "completed"]],
        ]))
        let result = try await corrector(.responses(baseURL: base, token: "tok", model: "gpt-6.2-sol", service: "ChatGPT"))
            .correct("다음주 쯤 보내 드릴께요.")
        XCTAssertEqual(result, "다음 주쯤 보내 드릴게요.")

        let request = try XCTUnwrap(MockURLProtocol.lastRequest)
        XCTAssertEqual(request.url?.absoluteString, "https://example.test/v1/responses")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer tok")
        let body = MockURLProtocol.lastBody
        XCTAssertEqual(body["store"] as? Bool, false)
        XCTAssertEqual(body["stream"] as? Bool, true)
        XCTAssertEqual(body["instructions"] as? String, "맞춤법만 고쳐라")
        XCTAssertEqual((body["input"] as? [[String: Any]])?.first?["role"] as? String, "user")
        for unsupported in ["temperature", "top_p", "max_output_tokens", "metadata", "user"] {
            XCTAssertNil(body[unsupported], "\(unsupported) is rejected for ChatGPT plan usage")
        }
    }

    func testResponsesUsageLimitIsReported() async {
        MockURLProtocol.reply = .init(body: sse([
            ["type": "response.output_text.delta", "delta": "다음"],
            ["type": "response.failed", "response": ["error": ["code": "subscription_sharing_usage_limit_exceeded"]]],
        ]))
        do {
            _ = try await corrector(.responses(baseURL: base, token: "t", model: "m", service: "ChatGPT")).correct("글")
            XCTFail("expected an error")
        } catch CorrectorError.usageLimit {
        } catch {
            XCTFail("unexpected \(error)")
        }
    }

    func testResponsesWithoutCompletedEventIsRejected() async {
        MockURLProtocol.reply = .init(body: sse([["type": "response.output_text.delta", "delta": "반쪽"]]))
        do {
            _ = try await corrector(.responses(baseURL: base, token: "t", model: "m", service: "OpenAI")).correct("글")
            XCTFail("a cut-off stream must not be pasted")
        } catch CorrectorError.incomplete {
        } catch {
            XCTFail("unexpected \(error)")
        }
    }

    func testChatGPTUnauthorizedAsksToSignInAgain() async {
        MockURLProtocol.reply = .init(status: 401, body: Data(#"{"detail":"bad token"}"#.utf8))
        do {
            _ = try await corrector(.responses(baseURL: base, token: "t", model: "m", service: "ChatGPT")).correct("글")
            XCTFail("expected an error")
        } catch ChatGPTError.signInExpired {
        } catch {
            XCTFail("unexpected \(error)")
        }
    }

    // MARK: Anthropic

    func testAnthropicSendsHeadersAndReadsTextBlocks() async throws {
        MockURLProtocol.reply = .init(body: try JSONSerialization.data(withJSONObject: [
            "stop_reason": "end_turn",
            "content": [["type": "thinking", "thinking": ""], ["type": "text", "text": "회의 자료를"]],
        ]))
        let result = try await corrector(.anthropic(baseURL: URL(string: "https://example.test")!, key: "sk-ant",
                                                    model: "claude-opus-5-5")).correct("회의자료를")
        XCTAssertEqual(result, "회의 자료를")
        let request = try XCTUnwrap(MockURLProtocol.lastRequest)
        XCTAssertEqual(request.url?.path, "/v1/messages")
        XCTAssertEqual(request.value(forHTTPHeaderField: "x-api-key"), "sk-ant")
        XCTAssertEqual(request.value(forHTTPHeaderField: "anthropic-version"), "2026-10-21")
        XCTAssertEqual(request.value(forHTTPHeaderField: "anthropic-beta"), "server-side-fallback-2026-07-01")
        let body = MockURLProtocol.lastBody
        XCTAssertEqual(body["system"] as? String, "맞춤법만 고쳐라")
        XCTAssertEqual(body["fallbacks"] as? String, "default")
        XCTAssertEqual((body["output_config"] as? [String: Any])?["effort"] as? String, "low")
        XCTAssertNil(body["thinking"])
    }

    func testAnthropicOlderModelGetsNoBetaOrEffort() async throws {
        MockURLProtocol.reply = .init(body: try JSONSerialization.data(withJSONObject: [
            "stop_reason": "end_turn", "content": [["type": "text", "text": "ok"]],
        ]))
        _ = try await corrector(.anthropic(baseURL: URL(string: "https://example.test")!, key: "k",
                                           model: "claude-haiku-4-5")).correct("글")
        XCTAssertNil(MockURLProtocol.lastRequest?.value(forHTTPHeaderField: "anthropic-beta"))
        XCTAssertNil(MockURLProtocol.lastBody["output_config"])
        XCTAssertNil(MockURLProtocol.lastBody["fallbacks"])
    }

    func testAnthropicRefusalKeepsOriginal() async throws {
        MockURLProtocol.reply = .init(body: try JSONSerialization.data(withJSONObject: [
            "stop_reason": "refusal", "content": [],
        ]))
        do {
            _ = try await corrector(.anthropic(baseURL: URL(string: "https://example.test")!, key: "k",
                                               model: "claude-opus-5-5")).correct("글")
            XCTFail("expected an error")
        } catch CorrectorError.refused {
        } catch {
            XCTFail("unexpected \(error)")
        }
    }

    // MARK: OpenAI-compatible

    func testChatCompletionsStripsThinkingAndSendsKey() async throws {
        MockURLProtocol.reply = .init(body: try JSONSerialization.data(withJSONObject: [
            "choices": [["message": ["content": "<think>음…</think>\n볼게요."], "finish_reason": "stop"]],
        ]))
        let result = try await corrector(.chatCompletions(baseURL: base, key: "or-key", model: "qwen3")).correct("볼께요.")
        XCTAssertEqual(result.trimmingCharacters(in: .whitespacesAndNewlines), "볼게요.")
        XCTAssertEqual(MockURLProtocol.lastRequest?.url?.absoluteString, "https://example.test/v1/chat/completions")
        XCTAssertEqual(MockURLProtocol.lastRequest?.value(forHTTPHeaderField: "Authorization"), "Bearer or-key")
        let messages = MockURLProtocol.lastBody["messages"] as? [[String: Any]]
        XCTAssertEqual(messages?.first?["role"] as? String, "system")
    }

    func testChatCompletionsCutOffIsRejected() async throws {
        MockURLProtocol.reply = .init(body: try JSONSerialization.data(withJSONObject: [
            "choices": [["message": ["content": "반쪽"], "finish_reason": "length"]],
        ]))
        do {
            _ = try await corrector(.chatCompletions(baseURL: base, key: nil, model: "m")).correct("글")
            XCTFail("expected an error")
        } catch CorrectorError.incomplete {
        } catch {
            XCTFail("unexpected \(error)")
        }
    }
}

final class ChatGPTAuthTests: XCTestCase {
    func testPKCEChallengeMatchesRFC7636() {
        XCTAssertEqual(ChatGPTAuth.challenge(for: "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk"),
                       "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM")
    }

    func testAuthorizeURLEncodesEveryValue() throws {
        let url = ChatGPTAuth.authorizeURL([("scope", "openid email"), ("resource", "https://api.openai.com/v1")])
        XCTAssertEqual(url.absoluteString,
                       "https://auth.openai.com/api/accounts/authorize?scope=openid%20email&resource=https%3A%2F%2Fapi.openai.com%2Fv1")
    }

    func testLoopbackServerReturnsCallbackParameters() async throws {
        let server = try await LoopbackServer.start(preferredPort: 0)
        defer { server.stop() }
        let waiting = Task { try await server.waitForCallback(timeout: 10) }

        // The browser may ask for other paths first; they must not end the wait.
        _ = try? await URLSession.shared.data(from: URL(string: "http://127.0.0.1:\(server.port)/favicon.ico")!)
        let (data, response) = try await URLSession.shared.data(
            from: URL(string: "http://127.0.0.1:\(server.port)/auth/callback?code=abc&state=s1&client_id=oaiapp_1")!)
        XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 200)
        XCTAssertTrue(String(decoding: data, as: UTF8.self).contains("연결이 끝났습니다"))

        let params = try await waiting.value
        XCTAssertEqual(params["code"], "abc")
        XCTAssertEqual(params["state"], "s1")
        XCTAssertEqual(params["client_id"], "oaiapp_1")
    }

    // MARK: ID token

    private struct Signer {
        let privateKey: SecKey
        let jwk: [String: Any]

        init() throws {
            let attributes: [String: Any] = [kSecAttrKeyType as String: kSecAttrKeyTypeRSA,
                                             kSecAttrKeySizeInBits as String: 2048]
            var error: Unmanaged<CFError>?
            privateKey = try XCTUnwrap(SecKeyCreateRandomKey(attributes as CFDictionary, &error))
            let publicKey = try XCTUnwrap(SecKeyCopyPublicKey(privateKey))
            let der = try XCTUnwrap(SecKeyCopyExternalRepresentation(publicKey, nil) as Data?)
            let (n, e) = try Self.parseRSAPublicKey(der)
            jwk = ["kty": "RSA", "kid": "k1", "n": ChatGPTAuth.base64URL(n), "e": ChatGPTAuth.base64URL(e)]
        }

        func token(_ claims: [String: Any], kid: String = "k1") throws -> String {
            let header = try JSONSerialization.data(withJSONObject: ["alg": "RS256", "kid": kid])
            let payload = try JSONSerialization.data(withJSONObject: claims)
            let input = "\(ChatGPTAuth.base64URL(header)).\(ChatGPTAuth.base64URL(payload))"
            let signature = try XCTUnwrap(SecKeyCreateSignature(privateKey, .rsaSignatureMessagePKCS1v15SHA256,
                                                                Data(input.utf8) as CFData, nil) as Data?)
            return "\(input).\(ChatGPTAuth.base64URL(signature))"
        }

        /// Reads SEQUENCE { INTEGER n, INTEGER e } from PKCS#1 DER.
        static func parseRSAPublicKey(_ der: Data) throws -> (Data, Data) {
            var index = der.startIndex
            func readLength() -> Int {
                let first = der[index]; index += 1
                if first < 0x80 { return Int(first) }
                var length = 0
                for _ in 0..<Int(first & 0x7F) { length = length << 8 | Int(der[index]); index += 1 }
                return length
            }
            func readInteger() -> Data {
                index += 1 // INTEGER tag
                let length = readLength()
                defer { index += length }
                return der[index..<index + length]
            }
            index += 1 // SEQUENCE tag
            _ = readLength()
            return (readInteger(), readInteger())
        }
    }

    private func claims(_ overrides: [String: Any] = [:]) -> [String: Any] {
        var claims: [String: Any] = [
            "iss": "https://auth.openai.com", "aud": ["oaiapp_1"], "sub": "user-1", "email": "me@example.com",
            "nonce": "n1", "exp": Date().timeIntervalSince1970 + 3600,
        ]
        for (key, value) in overrides { claims[key] = value }
        return claims
    }

    func testValidIDTokenPasses() async throws {
        let signer = try Signer()
        let result = try await IDToken.validate(try signer.token(claims()), clientID: "oaiapp_1", nonce: "n1",
                                                keys: [signer.jwk])
        XCTAssertEqual(result.subject, "user-1")
        XCTAssertEqual(result.email, "me@example.com")
    }

    func testIDTokenChecksNonceAudienceExpiryAndSignature() async throws {
        let signer = try Signer()
        let bad: [(String, String)] = [
            ("nonce", try signer.token(claims(["nonce": "other"]))),
            ("audience", try signer.token(claims(["aud": "oaiapp_2"]))),
            ("expiry", try signer.token(claims(["exp": Date().timeIntervalSince1970 - 3600]))),
            ("issuer", try signer.token(claims(["iss": "https://evil.example"]))),
        ]
        for (name, token) in bad {
            do {
                _ = try await IDToken.validate(token, clientID: "oaiapp_1", nonce: "n1", keys: [signer.jwk])
                XCTFail("\(name) should fail")
            } catch ChatGPTError.invalidIDToken {
            }
        }

        // Swap the payload but keep the signature.
        let good = try signer.token(claims()).split(separator: ".")
        let forgedPayload = ChatGPTAuth.base64URL(try JSONSerialization.data(withJSONObject: claims(["sub": "attacker"])))
        let forged = "\(good[0]).\(forgedPayload).\(good[2])"
        do {
            _ = try await IDToken.validate(forged, clientID: "oaiapp_1", nonce: "n1", keys: [signer.jwk])
            XCTFail("a forged payload must fail")
        } catch ChatGPTError.invalidIDToken {
        }
    }
}

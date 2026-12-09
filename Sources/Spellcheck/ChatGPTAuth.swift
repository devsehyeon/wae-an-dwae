import AppKit
import CryptoKit
import Foundation
import Network
import Security

// Sign in with ChatGPT, open-source flow: the user's own ChatGPT plan pays for corrections.
// https://developers.openai.com/siwc/token-sharing-open-source/sign-in

enum ChatGPTError: LocalizedError {
    case notSignedIn
    case signInExpired
    case planNotEnabled
    case denied
    case cancelled
    case timedOut
    case stateMismatch
    case registrationIncomplete
    case clientMismatch
    case accountMismatch
    case invalidIDToken(String)
    case oauth(String, String?)
    case network(String)

    var errorDescription: String? {
        switch self {
        case .notSignedIn: return "ChatGPT 계정이 연결되어 있지 않습니다. 설정에서 ChatGPT로 계속하기를 눌러 주세요."
        case .signInExpired: return "ChatGPT 로그인이 만료됐습니다. 설정에서 다시 로그인해 주세요."
        case .planNotEnabled: return "ChatGPT 플랜 사용을 허용하지 않아 교정할 수 없습니다. 다시 로그인해서 허용해 주세요."
        case .denied: return "ChatGPT 로그인을 취소했습니다."
        case .cancelled: return "ChatGPT 로그인을 멈췄습니다."
        case .timedOut: return "5분 안에 로그인이 끝나지 않아 멈췄습니다. 다시 시도해 주세요."
        case .stateMismatch, .registrationIncomplete, .clientMismatch:
            return "ChatGPT 로그인 응답이 올바르지 않습니다. 다시 시도해 주세요."
        case .accountMismatch:
            return "전에 연결한 계정과 다른 계정입니다. 다른 계정을 쓰려면 '다른 계정 사용'을 눌러 주세요."
        case let .invalidIDToken(reason): return "ChatGPT 로그인 정보를 확인하지 못했습니다 (\(reason))."
        case let .oauth(code, description): return "ChatGPT 로그인 오류: \(description ?? code)"
        case let .network(message): return "ChatGPT에 연결하지 못했습니다: \(message)"
        }
    }
}

struct ChatGPTModel: Identifiable, Hashable {
    let slug: String
    let displayName: String
    var id: String { slug }
}

/// The signed-in ChatGPT account, its tokens and its model list.
@MainActor
final class ChatGPTAccount: ObservableObject {
    static let shared = ChatGPTAccount()

    struct Credentials: Codable, Equatable {
        var clientID: String
        var subject: String
        var email: String?
        var idToken: String?
        var accessToken: String?
        var refreshToken: String?
        var expiresAt: Date?
        var scopes: [String]

        var planEnabled: Bool { scopes.contains(ChatGPTAuth.planScope) }
    }

    @Published private(set) var credentials: Credentials?
    @Published private(set) var isSigningIn = false
    @Published private(set) var models: [ChatGPTModel] = []
    /// Shown once, after the first sign-in that allows plan usage.
    @Published var showsPlanNotice = false

    private let persists: Bool
    private var refreshTask: Task<String, Error>?
    private var pendingServer: LoopbackServer?

    private static let keychainAccount = "chatgpt-credentials"
    private static let noticeShownKey = "chatgptPlanNoticeShown"

    private init() {
        persists = true
        credentials = Keychain.readData(Self.keychainAccount)
            .flatMap { try? JSONDecoder().decode(Credentials.self, from: $0) }
    }

    /// An in-memory account for previews and snapshots.
    init(preview email: String?, models: [ChatGPTModel] = []) {
        persists = false
        if let email {
            credentials = Credentials(clientID: "oaiapp_preview", subject: "preview", email: email,
                                      idToken: nil, accessToken: "preview", refreshToken: nil,
                                      expiresAt: .distantFuture, scopes: [ChatGPTAuth.planScope])
        }
        self.models = models
    }

    var isSignedIn: Bool { credentials?.accessToken != nil && credentials?.planEnabled == true }
    var email: String? { credentials?.email }

    // MARK: - Sign in

    func signIn() async throws {
        guard !isSigningIn else { return }
        isSigningIn = true
        defer { isSigningIn = false; pendingServer = nil }

        // Reuse the issued client for the account registered on this Mac.
        let previous = credentials
        let state = ChatGPTAuth.randomToken()
        let nonce = ChatGPTAuth.randomToken()
        let verifier = ChatGPTAuth.randomToken(bytes: 48)

        let server = try await LoopbackServer.start(preferredPort: 1455)
        pendingServer = server
        defer { server.stop() }
        let redirectURI = "http://127.0.0.1:\(server.port)/auth/callback"

        var query: [(String, String)] = [
            ("client_id", previous?.clientID ?? ChatGPTAuth.registrationClientID),
            ("ext_agent_host_id", ChatGPTAuth.hostID),
            ("response_type", "code"),
            ("redirect_uri", redirectURI),
            ("scope", ChatGPTAuth.scopes),
            ("resource", ChatGPTAuth.resource),
            ("state", state),
            ("nonce", nonce),
            ("code_challenge_method", "S256"),
            ("code_challenge", ChatGPTAuth.challenge(for: verifier)),
        ]
        if let previous {
            if let hint = previous.idToken { query.append(("id_token_hint", hint)) }
            if let email = previous.email { query.append(("login_hint", email)) }
            // The user declined plan usage before and is now turning it on.
            if !previous.planEnabled { query.append(("prompt", "consent")) }
        } else {
            query.append(("agent_name_hint", ChatGPTAuth.appName))
        }
        NSWorkspace.shared.open(ChatGPTAuth.authorizeURL(query))

        let callback = try await server.waitForCallback(timeout: 300)
        guard callback["state"] == state else { throw ChatGPTError.stateMismatch }
        if let error = callback["error"] {
            throw error == "access_denied" ? ChatGPTError.denied : ChatGPTError.oauth(error, callback["error_description"])
        }
        guard let code = callback["code"] else { throw ChatGPTError.registrationIncomplete }

        let clientID: String
        if let previous {
            if let returned = callback["client_id"], returned != previous.clientID { throw ChatGPTError.clientMismatch }
            clientID = previous.clientID
        } else {
            guard let issued = callback["client_id"], issued != ChatGPTAuth.registrationClientID else {
                throw ChatGPTError.registrationIncomplete
            }
            clientID = issued
        }

        let token = try await ChatGPTAuth.tokenRequest([
            "grant_type": "authorization_code",
            "client_id": clientID,
            "code": code,
            "code_verifier": verifier,
            "redirect_uri": redirectURI,
            "resource": ChatGPTAuth.resource,
        ])
        guard let idToken = token.idToken else { throw ChatGPTError.invalidIDToken("ID 토큰 없음") }
        let claims = try await IDToken.validate(idToken, clientID: clientID, nonce: nonce)
        if let previous, previous.subject != claims.subject { throw ChatGPTError.accountMismatch }

        let granted = token.scope ?? callback["scope"]?.replacingOccurrences(of: "+", with: " ") ?? ""
        let updated = Credentials(
            clientID: clientID, subject: claims.subject, email: claims.email ?? previous?.email,
            idToken: idToken, accessToken: token.accessToken, refreshToken: token.refreshToken,
            expiresAt: Date().addingTimeInterval(token.expiresIn),
            scopes: granted.split(separator: " ").map(String.init)
        )
        save(updated)
        Log.info("chatgpt: signed in, plan=\(updated.planEnabled)")
        guard updated.planEnabled else { throw ChatGPTError.planNotEnabled }

        if !UserDefaults.standard.bool(forKey: Self.noticeShownKey) {
            UserDefaults.standard.set(true, forKey: Self.noticeShownKey)
            showsPlanNotice = true
        }
        await loadModels()
    }

    /// Stops a sign-in that is waiting for the browser.
    func cancelSignIn() {
        pendingServer?.cancel()
    }

    /// Signs out but keeps this Mac's registration, so the next sign-in is one click.
    /// Returns false when OpenAI could not confirm the session was revoked.
    @discardableResult
    func signOut() async -> Bool {
        guard var current = credentials else { return true }
        var revoked = true
        if let refresh = current.refreshToken {
            revoked = await ChatGPTAuth.revoke(refreshToken: refresh, clientID: current.clientID)
        }
        current.accessToken = nil
        current.refreshToken = nil
        current.idToken = nil
        current.expiresAt = nil
        save(current)
        models = []
        Log.info("chatgpt: signed out, revoked=\(revoked)")
        return revoked
    }

    /// Signs out and forgets the registration, so the next sign-in can pick another account.
    func forgetAccount() async {
        await signOut()
        credentials = nil
        if persists { Keychain.delete(Self.keychainAccount) }
    }

    // MARK: - Tokens

    /// A valid access token, refreshed when it is about to expire.
    func accessToken() async throws -> String {
        guard let current = credentials, let token = current.accessToken else { throw ChatGPTError.notSignedIn }
        guard current.planEnabled else { throw ChatGPTError.planNotEnabled }
        if let expiry = current.expiresAt, expiry.timeIntervalSinceNow > 120 { return token }
        // Refresh tokens rotate, so only one refresh may run at a time.
        if let refreshTask { return try await refreshTask.value }
        let task = Task { try await self.refresh() }
        refreshTask = task
        defer { refreshTask = nil }
        return try await task.value
    }

    private func refresh() async throws -> String {
        guard let current = credentials, let refreshToken = current.refreshToken else {
            throw ChatGPTError.notSignedIn
        }
        do {
            let token = try await ChatGPTAuth.tokenRequest([
                "grant_type": "refresh_token",
                "client_id": current.clientID,
                "refresh_token": refreshToken,
                "resource": ChatGPTAuth.resource,
            ])
            var updated = current
            updated.accessToken = token.accessToken
            updated.refreshToken = token.refreshToken ?? refreshToken
            updated.expiresAt = Date().addingTimeInterval(token.expiresIn)
            if let scope = token.scope { updated.scopes = scope.split(separator: " ").map(String.init) }
            if let idToken = token.idToken { updated.idToken = idToken }
            save(updated)
            return token.accessToken
        } catch let ChatGPTError.oauth(code, _) where ChatGPTAuth.unusableRefreshCodes.contains(code) {
            var cleared = current
            cleared.accessToken = nil
            cleared.refreshToken = nil
            cleared.expiresAt = nil
            save(cleared)
            Log.info("chatgpt: refresh rejected (\(code))")
            throw ChatGPTError.signInExpired
        }
    }

    func loadModels() async {
        guard persists, isSignedIn else { return }
        do {
            let token = try await accessToken()
            let list = try await ChatGPTAuth.fetchModels(accessToken: token)
            if !list.isEmpty { models = list }
        } catch {
            Log.info("chatgpt: model list failed: \(error.localizedDescription)")
        }
    }

    private func save(_ value: Credentials) {
        credentials = value
        guard persists, let data = try? JSONEncoder().encode(value) else { return }
        Keychain.saveData(data, account: Self.keychainAccount)
    }
}

/// Endpoints and protocol details of the open-source Sign in with ChatGPT flow.
enum ChatGPTAuth {
    static let issuer = "https://auth.openai.com"
    static let resource = "https://api.openai.com/v1"
    static let apiBase = URL(string: "https://api.openai.com/v1")!
    static let registrationClientID = "dynamic_agent_client"
    static let planScope = "chatgpt.tokens.use.direct"
    static let scopes = "openid profile email offline_access resource.invoke \(planScope)"
    static let usagePage = URL(string: "https://chatgpt.com/settings/usage")!
    static let unusableRefreshCodes: Set<String> = [
        "invalid_grant", "invalid_refresh_token", "token_expired",
        "refresh_token_expired", "refresh_token_invalidated", "refresh_token_reused",
    ]

    /// The app's name as the user sees it, sent once at registration.
    static var appName: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? "외않되"
    }

    /// A stable identifier for this Mac's installation, created before the first sign-in.
    static var hostID: String {
        let key = "chatgptHostID"
        if let saved = UserDefaults.standard.string(forKey: key) { return saved }
        let created = "urn:uuid:\(UUID().uuidString.lowercased())"
        UserDefaults.standard.set(created, forKey: key)
        return created
    }

    static func authorizeURL(_ query: [(String, String)]) -> URL {
        var components = URLComponents(string: "\(issuer)/api/accounts/authorize")!
        components.percentEncodedQuery = query.map { "\(formEncode($0.0))=\(formEncode($0.1))" }.joined(separator: "&")
        return components.url!
    }

    static func randomToken(bytes count: Int = 32) -> String {
        var bytes = [UInt8](repeating: 0, count: count)
        _ = SecRandomCopyBytes(kSecRandomDefault, count, &bytes)
        return base64URL(Data(bytes))
    }

    static func challenge(for verifier: String) -> String {
        base64URL(Data(SHA256.hash(data: Data(verifier.utf8))))
    }

    static func base64URL(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    static func base64URLDecode(_ text: Substring) -> Data? {
        var value = text.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        value += String(repeating: "=", count: (4 - value.count % 4) % 4)
        return Data(base64Encoded: value)
    }

    static func formEncode(_ value: String) -> String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        return value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
    }

    struct TokenResponse {
        let accessToken: String
        let refreshToken: String?
        let idToken: String?
        let expiresIn: TimeInterval
        let scope: String?
    }

    static func tokenRequest(_ form: [String: String]) async throws -> TokenResponse {
        var request = URLRequest(url: URL(string: "\(issuer)/api/accounts/oauth/token")!)
        request.httpMethod = "POST"
        request.timeoutInterval = 30
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data(form.map { "\(formEncode($0.key))=\(formEncode($0.value))" }
            .joined(separator: "&").utf8)
        let (data, response): (Data, URLResponse)
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch {
            throw ChatGPTError.network(error.localizedDescription)
        }
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            // Errors come as {"error": "invalid_grant"} or {"error": {"code": ..., "message": ...}}.
            if let code = json["error"] as? String {
                throw ChatGPTError.oauth(code, json["error_description"] as? String)
            }
            if let error = json["error"] as? [String: Any] {
                let code = error["code"] as? String ?? error["type"] as? String ?? "unknown_error"
                throw ChatGPTError.oauth(code, error["message"] as? String)
            }
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            throw ChatGPTError.oauth("http_\(status)", json["detail"] as? String)
        }
        guard let access = json["access_token"] as? String else { throw ChatGPTError.oauth("no_access_token", nil) }
        return TokenResponse(
            accessToken: access,
            refreshToken: json["refresh_token"] as? String,
            idToken: json["id_token"] as? String,
            expiresIn: (json["expires_in"] as? NSNumber)?.doubleValue ?? 3600,
            scope: json["scope"] as? String
        )
    }

    static func openIDConfiguration() async throws -> [String: Any] {
        let url = URL(string: "\(issuer)/.well-known/openid-configuration")!
        let (data, _) = try await URLSession.shared.data(from: url)
        return (try JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
    }

    /// Ends the renewable session. An empty 200 means success, also for an already-invalid token.
    static func revoke(refreshToken: String, clientID: String) async -> Bool {
        guard let config = try? await openIDConfiguration(),
              let endpoint = (config["revocation_endpoint"] as? String).flatMap(URL.init(string:))
        else { return false }
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.timeoutInterval = 15
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data([
            "token=\(formEncode(refreshToken))",
            "token_type_hint=refresh_token",
            "client_id=\(formEncode(clientID))",
        ].joined(separator: "&").utf8)
        guard let (_, response) = try? await URLSession.shared.data(for: request) else { return false }
        return (response as? HTTPURLResponse)?.statusCode == 200
    }

    /// The account's model catalog, keeping the entries meant for display in server order.
    static func fetchModels(accessToken: String) async throws -> [ChatGPTModel] {
        var request = URLRequest(url: apiBase.appendingPathComponent("models"))
        request.timeoutInterval = 15
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200,
              let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let models = json["models"] as? [[String: Any]]
        else { return [] }
        return models.compactMap { item in
            guard item["visibility"] as? String == "list", let slug = item["slug"] as? String else { return nil }
            return ChatGPTModel(slug: slug, displayName: item["display_name"] as? String ?? slug)
        }
    }
}

/// Checks an OpenID Connect ID token: RS256 signature against OpenAI's published keys,
/// then issuer, audience, expiry and nonce.
enum IDToken {
    struct Claims {
        let subject: String
        let email: String?
    }

    static func validate(_ jwt: String, clientID: String, nonce: String, now: Date = Date(),
                         keys: [[String: Any]]? = nil) async throws -> Claims {
        let parts = jwt.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 3,
              let headerData = ChatGPTAuth.base64URLDecode(parts[0]),
              let payloadData = ChatGPTAuth.base64URLDecode(parts[1]),
              let signature = ChatGPTAuth.base64URLDecode(parts[2]),
              let header = try? JSONSerialization.jsonObject(with: headerData) as? [String: Any],
              let payload = try? JSONSerialization.jsonObject(with: payloadData) as? [String: Any]
        else { throw ChatGPTError.invalidIDToken("형식") }

        guard header["alg"] as? String == "RS256" else { throw ChatGPTError.invalidIDToken("알고리즘") }
        let jwks: [[String: Any]]
        if let keys { jwks = keys } else { jwks = try await fetchKeys() }
        let kid = header["kid"] as? String
        guard let jwk = jwks.first(where: { kid == nil || $0["kid"] as? String == kid }),
              let n = (jwk["n"] as? String).flatMap({ ChatGPTAuth.base64URLDecode(Substring($0)) }),
              let e = (jwk["e"] as? String).flatMap({ ChatGPTAuth.base64URLDecode(Substring($0)) }),
              let key = rsaPublicKey(modulus: n, exponent: e)
        else { throw ChatGPTError.invalidIDToken("서명 키") }

        let signingInput = Data("\(parts[0]).\(parts[1])".utf8)
        guard SecKeyVerifySignature(key, .rsaSignatureMessagePKCS1v15SHA256,
                                    signingInput as CFData, signature as CFData, nil)
        else { throw ChatGPTError.invalidIDToken("서명") }

        guard payload["iss"] as? String == ChatGPTAuth.issuer else { throw ChatGPTError.invalidIDToken("발급자") }
        let audience = (payload["aud"] as? [String]) ?? [(payload["aud"] as? String) ?? ""]
        guard audience.contains(clientID) else { throw ChatGPTError.invalidIDToken("대상") }
        guard let exp = (payload["exp"] as? NSNumber)?.doubleValue, exp > now.timeIntervalSince1970 - 60 else {
            throw ChatGPTError.invalidIDToken("만료")
        }
        guard payload["nonce"] as? String == nonce else { throw ChatGPTError.invalidIDToken("nonce") }
        guard let subject = payload["sub"] as? String, !subject.isEmpty else { throw ChatGPTError.invalidIDToken("sub") }
        return Claims(subject: subject, email: payload["email"] as? String)
    }

    private static func fetchKeys() async throws -> [[String: Any]] {
        let config = try await ChatGPTAuth.openIDConfiguration()
        guard let uri = (config["jwks_uri"] as? String).flatMap(URL.init(string:)) else {
            throw ChatGPTError.invalidIDToken("키 주소")
        }
        let (data, _) = try await URLSession.shared.data(from: uri)
        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        return json?["keys"] as? [[String: Any]] ?? []
    }

    /// Builds a SecKey from a JWK's modulus and exponent (PKCS#1 RSAPublicKey DER).
    static func rsaPublicKey(modulus: Data, exponent: Data) -> SecKey? {
        func integer(_ bytes: Data) -> Data {
            var value = Data(bytes.drop(while: { $0 == 0 }))
            if let first = value.first, first & 0x80 != 0 { value.insert(0, at: 0) }
            if value.isEmpty { value = Data([0]) }
            return Data([0x02]) + length(value.count) + value
        }
        func length(_ count: Int) -> Data {
            if count < 0x80 { return Data([UInt8(count)]) }
            var bytes: [UInt8] = []
            var remaining = count
            while remaining > 0 {
                bytes.insert(UInt8(remaining & 0xFF), at: 0)
                remaining >>= 8
            }
            return Data([0x80 | UInt8(bytes.count)] + bytes)
        }
        let body = integer(modulus) + integer(exponent)
        let der = Data([0x30]) + length(body.count) + body
        let attributes: [String: Any] = [
            kSecAttrKeyType as String: kSecAttrKeyTypeRSA,
            kSecAttrKeyClass as String: kSecAttrKeyClassPublic,
            kSecAttrKeySizeInBits as String: modulus.drop(while: { $0 == 0 }).count * 8,
        ]
        return SecKeyCreateWithData(der as CFData, attributes as CFDictionary, nil)
    }
}

/// A one-shot HTTP listener on 127.0.0.1 that receives the OAuth redirect.
final class LoopbackServer: @unchecked Sendable {
    private let listener: NWListener
    private let queue = DispatchQueue(label: "spellcheck.oauth-callback")
    private var continuation: CheckedContinuation<[String: String], Error>?
    private var result: Result<[String: String], Error>?
    private(set) var port: UInt16 = 0

    private init(port: UInt16) throws {
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: NWEndpoint.Port(rawValue: port) ?? .any)
        listener = try NWListener(using: parameters)
    }

    /// Listens on `preferredPort`, or any free port if it is taken (Codex CLI also uses 1455).
    static func start(preferredPort: UInt16) async throws -> LoopbackServer {
        do {
            return try await open(port: preferredPort)
        } catch {
            return try await open(port: 0)
        }
    }

    private static func open(port: UInt16) async throws -> LoopbackServer {
        let server = try LoopbackServer(port: port)
        try await withCheckedThrowingContinuation { (ready: CheckedContinuation<Void, Error>) in
            var resumed = false
            server.listener.stateUpdateHandler = { state in
                guard !resumed else { return }
                switch state {
                case .ready:
                    resumed = true
                    server.port = server.listener.port?.rawValue ?? port
                    ready.resume()
                case let .failed(error):
                    resumed = true
                    ready.resume(throwing: error)
                case .cancelled:
                    resumed = true
                    ready.resume(throwing: ChatGPTError.cancelled)
                default:
                    break
                }
            }
            server.listener.newConnectionHandler = { [weak server] connection in server?.handle(connection) }
            server.listener.start(queue: server.queue)
        }
        return server
    }

    func waitForCallback(timeout: TimeInterval) async throws -> [String: String] {
        try await withCheckedThrowingContinuation { continuation in
            queue.async {
                if let result = self.result {
                    continuation.resume(with: result)
                    return
                }
                self.continuation = continuation
                self.queue.asyncAfter(deadline: .now() + timeout) { self.finish(.failure(ChatGPTError.timedOut)) }
            }
        }
    }

    func cancel() {
        queue.async { self.finish(.failure(ChatGPTError.cancelled)) }
    }

    func stop() {
        listener.stateUpdateHandler = nil
        listener.newConnectionHandler = nil
        listener.cancel()
    }

    private func finish(_ result: Result<[String: String], Error>) {
        guard self.result == nil else { return }
        self.result = result
        continuation?.resume(with: result)
        continuation = nil
    }

    private func handle(_ connection: NWConnection) {
        connection.start(queue: queue)
        connection.receive(minimumIncompleteLength: 1, maximumLength: 16_384) { [weak self] data, _, _, _ in
            guard let self else { return }
            let request = data.flatMap { String(data: $0, encoding: .utf8) } ?? ""
            let target = request.split(separator: "\r\n").first?.split(separator: " ").dropFirst().first ?? ""
            let components = URLComponents(string: "http://127.0.0.1\(target)")
            guard components?.path == "/auth/callback" else {
                self.respond(connection, status: "404 Not Found", body: "")
                return
            }
            var params: [String: String] = [:]
            for item in components?.queryItems ?? [] { params[item.name] = item.value ?? "" }
            let succeeded = params["code"] != nil
            let message = succeeded
                ? "ChatGPT 연결이 끝났습니다. 이 탭을 닫고 외않되로 돌아가세요."
                : "ChatGPT 연결이 완료되지 않았습니다. 외않되에서 다시 시도해 주세요."
            let html = """
            <!doctype html><html lang="ko"><meta charset="utf-8"><title>외않되</title>
            <body style="font: 15px -apple-system, sans-serif; display: grid; place-items: center; height: 90vh; color: #1d1d1f">
            <p>\(message)</p></body></html>
            """
            self.respond(connection, status: "200 OK", body: html)
            self.finish(.success(params))
        }
    }

    private func respond(_ connection: NWConnection, status: String, body: String) {
        let payload = Data(body.utf8)
        let head = "HTTP/1.1 \(status)\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: \(payload.count)\r\nConnection: close\r\n\r\n"
        connection.send(content: Data(head.utf8) + payload, completion: .contentProcessed { _ in connection.cancel() })
    }
}

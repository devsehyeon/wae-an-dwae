import Foundation

enum CorrectorError: LocalizedError {
    case notConfigured(String)
    case http(service: String, status: Int, message: String)
    case usageLimit
    case refused(String)
    case emptyResponse(String)
    case badResponse(String)
    case incomplete(String, String)
    case missingInstructions

    var errorDescription: String? {
        switch self {
        case let .notConfigured(message): return message
        case let .http(service, status, message): return "\(service) 오류 \(status): \(message)"
        case .usageLimit:
            return "ChatGPT 플랜 사용 한도에 도달했습니다. ChatGPT 설정의 사용량에서 확인해 주세요."
        case let .refused(service): return "\(service)가 이 글의 교정을 거절했습니다. 원문은 그대로 두었습니다."
        case let .emptyResponse(service): return "\(service)가 빈 답을 보냈습니다."
        case let .badResponse(service): return "\(service) 응답을 읽지 못했습니다."
        case let .incomplete(service, reason): return "\(service) 답이 중간에 끊겼습니다(\(reason)). 원문은 그대로 두었습니다."
        case .missingInstructions: return "앱 안에 교정 지침 파일이 없습니다. 앱을 다시 빌드해 주세요."
        }
    }
}

/// Corrects Korean spelling and spacing with whichever model the user connected.
struct Corrector {
    /// OpenAI models offered for an API key: (model id, display name).
    static let openAIModels: [(id: String, label: String)] = [
        ("gpt-6.2-sol", "정확하게"),
        ("gpt-6-luna", "빠르고 저렴하게"),
    ]

    /// The system prompt. It lives in Resources/instructions.txt so the eval in
    /// eval/quiz.py tests exactly what the app sends.
    static let bundledInstructions: String? = Bundle.main
        .url(forResource: "instructions", withExtension: "txt")
        .flatMap { try? String(contentsOf: $0, encoding: .utf8) }

    enum Backend {
        /// OpenAI Responses API, streamed. Used for a ChatGPT plan and for an OpenAI key.
        case responses(baseURL: URL, token: String, model: String, service: String)
        /// Anthropic Messages API with the user's Claude key.
        case anthropic(baseURL: URL, key: String, model: String)
        /// Chat Completions on any OpenAI-compatible server.
        case chatCompletions(baseURL: URL, key: String?, model: String)
    }

    let backend: Backend
    var instructions: String?
    var session: URLSession = .shared

    init(backend: Backend, instructions: String? = Corrector.bundledInstructions) {
        self.backend = backend
        self.instructions = instructions
    }

    var modelName: String {
        switch backend {
        case let .responses(_, _, model, _), let .anthropic(_, _, model), let .chatCompletions(_, _, model):
            return model
        }
    }

    /// Builds a corrector for the connection chosen in settings, refreshing a ChatGPT token if needed.
    @MainActor
    static func current(settings: AppSettings = .shared, account: ChatGPTAccount? = nil) async throws -> Corrector {
        let account = account ?? .shared
        if let missing = settings.missingSetup(account: account) { throw CorrectorError.notConfigured(missing) }
        let model = settings.model
        switch settings.provider {
        case .chatgpt:
            let token = try await account.accessToken()
            return Corrector(backend: .responses(baseURL: ChatGPTAuth.apiBase, token: token, model: model, service: "ChatGPT"))
        case .openai:
            let key = settings.apiKey(for: .openai) ?? ""
            return Corrector(backend: .responses(baseURL: ChatGPTAuth.apiBase, token: key, model: model, service: "OpenAI"))
        case .anthropic:
            let key = settings.apiKey(for: .anthropic) ?? ""
            return Corrector(backend: .anthropic(baseURL: URL(string: "https://api.anthropic.com")!, key: key, model: model))
        case .compatible:
            let base = URL(string: settings.compatibleBaseURL.trimmingCharacters(in: CharacterSet(charactersIn: "/ ")))!
            return Corrector(backend: .chatCompletions(baseURL: base, key: settings.apiKey(for: .compatible), model: model))
        }
    }

    /// Opens a connection to the provider ahead of time, so the first correction
    /// doesn't also pay for DNS and the TLS handshake. URLSession.shared reuses it.
    @MainActor
    static func warmUp(settings: AppSettings = .shared) {
        let host: String
        switch settings.provider {
        case .chatgpt, .openai: host = "https://api.openai.com/v1"
        case .anthropic: host = "https://api.anthropic.com"
        case .compatible: host = settings.compatibleBaseURL
        }
        guard let url = URL(string: host), url.scheme == "https" else { return }
        var request = URLRequest(url: url)
        request.httpMethod = "HEAD"
        request.timeoutInterval = 5
        URLSession.shared.dataTask(with: request) { _, _, _ in }.resume()
    }

    func correct(_ text: String) async throws -> String {
        guard let instructions else { throw CorrectorError.missingInstructions }
        let output: String
        switch backend {
        case let .responses(baseURL, token, model, service):
            output = try await responses(baseURL: baseURL, token: token, model: model, service: service,
                                         instructions: instructions, text: text)
        case let .anthropic(baseURL, key, model):
            output = try await anthropic(baseURL: baseURL, key: key, model: model, instructions: instructions, text: text)
        case let .chatCompletions(baseURL, key, model):
            output = try await chatCompletions(baseURL: baseURL, key: key, model: model,
                                               instructions: instructions, text: text)
        }
        guard !output.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw CorrectorError.emptyResponse(serviceName)
        }
        return output
    }

    private var serviceName: String {
        switch backend {
        case let .responses(_, _, _, service): return service
        case .anthropic: return "Claude"
        case .chatCompletions: return "AI 서버"
        }
    }

    // MARK: - OpenAI Responses (streamed)

    private func responses(baseURL: URL, token: String, model: String, service: String,
                           instructions: String, text: String) async throws -> String {
        var request = URLRequest(url: baseURL.appendingPathComponent("responses"))
        request.httpMethod = "POST"
        request.timeoutInterval = 60
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        // A ChatGPT plan requires store=false and stream=true, and rejects temperature,
        // max_output_tokens and similar fields, so the request stays this small.
        let body: [String: Any] = [
            "model": model,
            "instructions": instructions,
            "input": [["role": "user", "content": text]],
            "store": false,
            "stream": true,
            "reasoning": ["effort": "low"],
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (bytes, response) = try await session.bytes(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else {
            var data = Data()
            for try await byte in bytes {
                data.append(byte)
                if data.count > 65_536 { break }
            }
            throw Self.responsesError(status: status, data: data, service: service)
        }

        var output = ""
        var completed = false
        for try await line in bytes.lines {
            guard line.hasPrefix("data:") else { continue }
            let payload = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
            if payload == "[DONE]" { break }
            guard let event = try? JSONSerialization.jsonObject(with: Data(payload.utf8)) as? [String: Any],
                  let type = event["type"] as? String
            else { continue }
            switch type {
            case "response.output_text.delta":
                output += event["delta"] as? String ?? ""
            case "response.completed":
                completed = true
            case "response.incomplete":
                let details = (event["response"] as? [String: Any])?["incomplete_details"] as? [String: Any]
                throw CorrectorError.incomplete(service, details?["reason"] as? String ?? "unknown")
            case "response.failed":
                let error = (event["response"] as? [String: Any])?["error"] as? [String: Any]
                throw Self.mapped(code: error?["code"] as? String, message: error?["message"] as? String,
                                  status: 200, service: service)
            case "error":
                let error = event["error"] as? [String: Any] ?? event
                throw Self.mapped(code: error["code"] as? String, message: error["message"] as? String,
                                  status: 200, service: service)
            default:
                break
            }
            if completed { break }
        }
        // A cut-off stream would replace the whole selection with half a sentence.
        guard completed else { throw CorrectorError.incomplete(service, "연결 끊김") }
        return output
    }

    static func responsesError(status: Int, data: Data, service: String) -> Error {
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        if let error = json?["error"] as? [String: Any] {
            return mapped(code: error["code"] as? String, message: error["message"] as? String,
                          status: status, service: service)
        }
        // Direct-route admission errors look like {"detail": "..."}.
        let message = json?["detail"] as? String
            ?? String(data: data.prefix(300), encoding: .utf8).flatMap { $0.isEmpty ? nil : $0 }
            ?? HTTPURLResponse.localizedString(forStatusCode: status)
        if status == 401 {
            return service == "ChatGPT" ? ChatGPTError.signInExpired
                : CorrectorError.http(service: service, status: status, message: "API 키가 올바르지 않습니다.")
        }
        return CorrectorError.http(service: service, status: status, message: message)
    }

    static func mapped(code: String?, message: String?, status: Int, service: String) -> Error {
        switch code {
        case "subscription_sharing_usage_limit_exceeded":
            return CorrectorError.usageLimit
        case "subscription_sharing_user_not_eligible":
            return CorrectorError.http(service: service, status: status,
                                       message: "이 ChatGPT 계정이나 워크스페이스는 다른 앱에서 플랜을 쓸 수 없습니다.")
        case "subscription_sharing_invalid_user":
            return ChatGPTError.signInExpired
        case "subscription_sharing_usage_unavailable", "subscription_sharing_user_unavailable":
            return CorrectorError.http(service: service, status: status,
                                       message: "ChatGPT 사용량을 지금 확인할 수 없습니다. 잠시 뒤에 다시 시도해 주세요.")
        default:
            return CorrectorError.http(service: service, status: status, message: message ?? code ?? "알 수 없는 오류")
        }
    }

    // MARK: - Anthropic Messages

    /// Models that accept `output_config.effort`.
    private static let effortModels = [
        "claude-opus-5", "claude-opus-4-8", "claude-opus-4-7", "claude-opus-4-6",
        "claude-sonnet-5", "claude-sonnet-4-6", "claude-haiku-5", "claude-fable", "claude-mythos",
    ]
    /// Models that support the server-side refusal fallback.
    private static let fallbackModels: Set<String> = [
        "claude-opus-5-5", "claude-opus-5", "claude-fable-5-1", "claude-fable-5-2", "claude-sonnet-5-5",
    ]

    private func anthropic(baseURL: URL, key: String, model: String,
                           instructions: String, text: String) async throws -> String {
        var request = URLRequest(url: baseURL.appendingPathComponent("v1/messages"))
        request.httpMethod = "POST"
        request.timeoutInterval = 60
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(key, forHTTPHeaderField: "x-api-key")
        request.setValue("2026-10-21", forHTTPHeaderField: "anthropic-version")
        var body: [String: Any] = [
            "model": model,
            "max_tokens": 16_000,
            "system": instructions,
            "messages": [["role": "user", "content": text]],
        ]
        // Spelling fixes are simple and latency-sensitive: low effort is enough.
        if Self.effortModels.contains(where: { model.hasPrefix($0) }) {
            body["output_config"] = ["effort": "low"]
        }
        // If a safety classifier declines, retry on a fallback model inside the same call.
        if Self.fallbackModels.contains(model) {
            request.setValue("server-side-fallback-2026-07-01", forHTTPHeaderField: "anthropic-beta")
            body["fallbacks"] = "default"
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        guard status == 200 else {
            let error = json?["error"] as? [String: Any]
            let message = status == 401 ? "API 키가 올바르지 않습니다."
                : error?["message"] as? String ?? HTTPURLResponse.localizedString(forStatusCode: status)
            throw CorrectorError.http(service: "Claude", status: status, message: message)
        }
        switch json?["stop_reason"] as? String {
        case "refusal": throw CorrectorError.refused("Claude")
        case "max_tokens": throw CorrectorError.incomplete("Claude", "max_tokens")
        default: break
        }
        guard let content = json?["content"] as? [[String: Any]] else { throw CorrectorError.badResponse("Claude") }
        return content
            .filter { $0["type"] as? String == "text" }
            .compactMap { $0["text"] as? String }
            .joined()
    }

    // MARK: - OpenAI-compatible Chat Completions

    private func chatCompletions(baseURL: URL, key: String?, model: String,
                                 instructions: String, text: String) async throws -> String {
        var request = URLRequest(url: baseURL.appendingPathComponent("chat/completions"))
        request.httpMethod = "POST"
        // Models on this Mac can take a while to load on first use.
        request.timeoutInterval = 120
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let key, !key.isEmpty { request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization") }
        let body: [String: Any] = [
            "model": model,
            "messages": [
                ["role": "system", "content": instructions],
                ["role": "user", "content": text],
            ],
            "stream": false,
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response): (Data, URLResponse)
        do {
            (data, response) = try await session.data(for: request)
        } catch let error as URLError where error.code == .cannotConnectToHost {
            throw CorrectorError.http(service: "AI 서버", status: 0,
                                      message: "\(baseURL.host ?? "서버")에 연결할 수 없습니다. 서버가 켜져 있는지 확인해 주세요.")
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        guard status == 200 else {
            let error = json?["error"] as? [String: Any]
            let message = error?["message"] as? String ?? json?["error"] as? String ?? json?["detail"] as? String
                ?? HTTPURLResponse.localizedString(forStatusCode: status)
            throw CorrectorError.http(service: "AI 서버", status: status, message: message)
        }
        guard let choice = (json?["choices"] as? [[String: Any]])?.first,
              let message = choice["message"] as? [String: Any]
        else { throw CorrectorError.badResponse("AI 서버") }
        if choice["finish_reason"] as? String == "length" { throw CorrectorError.incomplete("AI 서버", "length") }
        return Self.strippingThinking(message["content"] as? String ?? "")
    }

    /// Some local reasoning models put their thinking in <think>…</think> before the answer.
    static func strippingThinking(_ text: String) -> String {
        guard text.hasPrefix("<think>"), let end = text.range(of: "</think>") else { return text }
        return String(text[end.upperBound...])
    }
}

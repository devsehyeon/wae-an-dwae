import Foundation

/// How the app reaches a language model. The user brings their own account or key.
enum ProviderKind: String, CaseIterable, Identifiable {
    /// Sign in with ChatGPT: corrections use the user's own ChatGPT plan.
    case chatgpt
    /// The user's OpenAI API key.
    case openai
    /// The user's Claude API key.
    case anthropic
    /// Any OpenAI-compatible server: Gemini, OpenRouter, or a model on this Mac (Ollama, LM Studio).
    case compatible

    var id: Self { self }

    var title: String {
        switch self {
        case .chatgpt: return "ChatGPT 계정"
        case .openai: return "OpenAI API 키"
        case .anthropic: return "Claude API 키"
        case .compatible: return "다른 서비스나 내 컴퓨터 모델"
        }
    }

    /// Name used in error messages.
    var serviceName: String {
        switch self {
        case .chatgpt: return "ChatGPT"
        case .openai: return "OpenAI"
        case .anthropic: return "Claude"
        case .compatible: return "AI 서버"
        }
    }

    /// Keychain account holding this provider's API key.
    var keyAccount: String? {
        switch self {
        case .chatgpt: return nil
        case .openai: return "openai-api-key"
        case .anthropic: return "anthropic-api-key"
        case .compatible: return "compatible-api-key"
        }
    }

    var defaultModel: String {
        switch self {
        case .chatgpt, .openai: return "gpt-6.2-sol"
        case .anthropic: return "claude-opus-5-5"
        case .compatible: return ""
        }
    }

    /// Where to create a key, shown next to the key field.
    var keyPage: URL? {
        switch self {
        case .openai: return URL(string: "https://platform.openai.com/api-keys")
        case .anthropic: return URL(string: "https://platform.claude.com/settings/keys")
        case .chatgpt, .compatible: return nil
        }
    }
}

/// Ready-made addresses for the OpenAI-compatible connection.
struct CompatiblePreset: Identifiable, Hashable {
    let name: String
    let baseURL: String
    let keyPage: URL?

    var id: String { name }
    var needsKey: Bool { keyPage != nil }

    static let all: [CompatiblePreset] = [
        CompatiblePreset(name: "Gemini", baseURL: "https://generativelanguage.googleapis.com/v1beta/openai",
                         keyPage: URL(string: "https://aistudio.google.com/apikey")),
        CompatiblePreset(name: "OpenRouter", baseURL: "https://openrouter.ai/api/v1",
                         keyPage: URL(string: "https://openrouter.ai/keys")),
        CompatiblePreset(name: "Ollama (내 컴퓨터)", baseURL: "http://127.0.0.1:11434/v1", keyPage: nil),
        CompatiblePreset(name: "LM Studio (내 컴퓨터)", baseURL: "http://127.0.0.1:1234/v1", keyPage: nil),
    ]

    static func matching(_ baseURL: String) -> CompatiblePreset? {
        let trimmed = baseURL.trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
        return all.first { $0.baseURL == trimmed }
    }
}

/// Lists the models an OpenAI-compatible server offers (`GET /models`).
enum ModelCatalog {
    static func compatibleModels(baseURL: String, key: String?) async throws -> [String] {
        guard let base = URL(string: baseURL.trimmingCharacters(in: .whitespaces)) else { return [] }
        var request = URLRequest(url: base.appendingPathComponent("models"))
        request.timeoutInterval = 10
        if let key, !key.isEmpty { request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization") }
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200,
              let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let list = json["data"] as? [[String: Any]]
        else { return [] }
        return list.compactMap { $0["id"] as? String }
            .map { $0.hasPrefix("models/") ? String($0.dropFirst("models/".count)) : $0 }
            .sorted()
    }
}

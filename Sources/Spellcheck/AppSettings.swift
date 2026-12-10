import AppKit
import ServiceManagement

/// App-wide settings shared by the menu, the settings window, onboarding and the correction flow.
final class AppSettings: ObservableObject {
    static let shared = AppSettings()

    @Published var provider: ProviderKind {
        didSet { store?.set(provider.rawValue, forKey: Keys.provider) }
    }

    /// The chosen model for each provider, so switching providers keeps each choice.
    @Published private var models: [String: String] {
        didSet { store?.set(models, forKey: Keys.models) }
    }

    /// Base URL of the OpenAI-compatible server, e.g. http://127.0.0.1:11434/v1.
    @Published var compatibleBaseURL: String {
        didSet { store?.set(compatibleBaseURL, forKey: Keys.compatibleBaseURL) }
    }

    @Published var onboardingDone: Bool {
        didSet { store?.set(onboardingDone, forKey: Keys.onboardingDone) }
    }

    @Published private(set) var hotKey: HotKeySetting

    /// Keep the correction history on disk so it survives restarts.
    @Published var keepHistory: Bool {
        didSet {
            store?.set(keepHistory, forKey: Keys.keepHistory)
            if store != nil { History.shared.storageSettingChanged(keepOnDisk: keepHistory) }
        }
    }

    @Published private(set) var launchAtLogin: Bool

    /// Where the dog shows up while a correction runs.
    @Published var hudPlacement: HUDPlacement {
        didSet { store?.set(hudPlacement.rawValue, forKey: Keys.hudPlacement) }
    }

    /// Bumped whenever an API key is saved or removed, so views re-read it.
    @Published private(set) var keyRevision = 0

    /// Set by the app delegate: registers a hotkey and reports whether it worked.
    var registerHotKey: ((HotKeySetting) -> Bool)?
    /// Set by the app delegate: unregisters the hotkey while a new one is being recorded.
    var suspendHotKey: (() -> Void)?

    /// nil for previews and snapshots, which must not touch the user's settings or keychain.
    private let store: UserDefaults?
    private var previewKeys: [ProviderKind: String] = [:]

    private enum Keys {
        static let provider = "provider"
        static let models = "models"
        static let legacyModel = "model"
        static let compatibleBaseURL = "compatibleBaseURL"
        static let onboardingDone = "onboardingDone"
        static let keepHistory = "keepHistory"
        static let hudPlacement = "hudPlacement"
    }

    private init() {
        let defaults = UserDefaults.standard
        store = defaults
        let hasOpenAIKey = Keychain.readString(ProviderKind.openai.keyAccount!) != nil
            || ProcessInfo.processInfo.environment["OPENAI_API_KEY"] != nil

        if let saved = defaults.string(forKey: Keys.provider).flatMap(ProviderKind.init(rawValue:)) {
            provider = saved
        } else {
            // Earlier versions only had an OpenAI key; keep those users working as they were.
            provider = hasOpenAIKey ? .openai : .chatgpt
        }
        var models = defaults.dictionary(forKey: Keys.models) as? [String: String] ?? [:]
        if models.isEmpty, let legacy = defaults.string(forKey: Keys.legacyModel) {
            models[ProviderKind.openai.rawValue] = legacy
        }
        self.models = models
        compatibleBaseURL = defaults.string(forKey: Keys.compatibleBaseURL) ?? ""
        onboardingDone = defaults.object(forKey: Keys.onboardingDone) as? Bool ?? hasOpenAIKey
        hotKey = HotKeySetting.load()
        keepHistory = defaults.object(forKey: Keys.keepHistory) as? Bool ?? true
        launchAtLogin = SMAppService.mainApp.status == .enabled
        hudPlacement = defaults.string(forKey: Keys.hudPlacement).flatMap(HUDPlacement.init(rawValue:)) ?? .selection
    }

    /// Settings that live only in memory, for previews and the snapshot command.
    init(preview provider: ProviderKind, keys: [ProviderKind: String] = [:], baseURL: String = "",
         models: [String: String] = [:], hotKey: HotKeySetting = .default, hudPlacement: HUDPlacement = .selection) {
        store = nil
        self.provider = provider
        self.models = models
        compatibleBaseURL = baseURL
        onboardingDone = false
        self.hotKey = hotKey
        keepHistory = true
        launchAtLogin = false
        self.hudPlacement = hudPlacement
        previewKeys = keys
    }

    static var keepHistoryOnDisk: Bool {
        UserDefaults.standard.object(forKey: Keys.keepHistory) as? Bool ?? true
    }

    // MARK: - Model

    var model: String {
        get { model(for: provider) }
        set { setModel(newValue, for: provider) }
    }

    func model(for kind: ProviderKind) -> String {
        let saved = models[kind.rawValue]?.trimmingCharacters(in: .whitespaces) ?? ""
        return saved.isEmpty ? kind.defaultModel : saved
    }

    func setModel(_ model: String, for kind: ProviderKind) {
        models[kind.rawValue] = model
    }

    // MARK: - API keys

    func apiKey(for kind: ProviderKind) -> String? {
        guard let account = kind.keyAccount else { return nil }
        if store == nil { return previewKeys[kind] }
        if let key = Keychain.readString(account) { return key }
        if kind == .openai { return ProcessInfo.processInfo.environment["OPENAI_API_KEY"] }
        return nil
    }

    /// True when the key comes from the OPENAI_API_KEY environment variable, not the keychain.
    func usesEnvironmentKey(for kind: ProviderKind) -> Bool {
        guard store != nil, kind == .openai, let account = kind.keyAccount else { return false }
        return Keychain.readString(account) == nil && ProcessInfo.processInfo.environment["OPENAI_API_KEY"] != nil
    }

    @discardableResult
    func saveAPIKey(_ key: String, for kind: ProviderKind) -> Bool {
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let account = kind.keyAccount, !trimmed.isEmpty else { return false }
        defer { keyRevision += 1 }
        if store == nil {
            previewKeys[kind] = trimmed
            return true
        }
        return Keychain.saveString(trimmed, account: account)
    }

    func removeAPIKey(for kind: ProviderKind) {
        guard let account = kind.keyAccount else { return }
        if store == nil { previewKeys[kind] = nil } else { Keychain.delete(account) }
        keyRevision += 1
    }

    // MARK: - Readiness

    /// What is still missing before a correction can run, or nil when everything is set.
    @MainActor
    func missingSetup(account: ChatGPTAccount? = nil) -> String? {
        let account = account ?? .shared
        switch provider {
        case .chatgpt:
            return account.isSignedIn ? nil : "ChatGPT 계정을 연결해 주세요."
        case .openai, .anthropic:
            return apiKey(for: provider) == nil ? "\(provider.serviceName) API 키를 넣어 주세요." : nil
        case .compatible:
            if URL(string: compatibleBaseURL.trimmingCharacters(in: .whitespaces))?.host == nil {
                return "AI 서버 주소를 넣어 주세요."
            }
            return model.isEmpty ? "사용할 모델 이름을 넣어 주세요." : nil
        }
    }

    // MARK: - Hotkey and login item

    /// Switches to `setting`, or keeps the current hotkey if another app already uses it.
    @discardableResult
    func setHotKey(_ setting: HotKeySetting) -> Bool {
        guard let register = registerHotKey else { return false }
        if register(setting) {
            hotKey = setting
            setting.save()
            return true
        }
        _ = register(hotKey)
        return false
    }

    /// Re-registers the current hotkey, e.g. after recording was cancelled.
    func resumeHotKey() {
        _ = registerHotKey?(hotKey)
    }

    /// Returns an error message, or nil on success.
    func setLaunchAtLogin(_ enabled: Bool) -> String? {
        guard store != nil else { return nil }
        defer { launchAtLogin = SMAppService.mainApp.status == .enabled }
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            return nil
        } catch {
            return error.localizedDescription
        }
    }
}

import AppKit
import ApplicationServices
import Combine
import SwiftUI

// Settings laid out like System Settings: a white sidebar with a search field and
// colored page icons, and pages of titled grey cards on a light background. The window,
// split view and toolbar are AppKit (SettingsWindowController); these are the two halves.

/// The pages of the settings window, listed in its sidebar.
enum SettingsPane: String, CaseIterable, Identifiable {
    case general
    case connection
    case shortcut
    case history

    var id: Self { self }

    /// The sidebar's groups, separated by a little space.
    static let groups: [[SettingsPane]] = [[.general, .connection], [.shortcut, .history]]

    var title: String {
        switch self {
        case .general: return "일반"
        case .connection: return "AI 연결"
        case .shortcut: return "단축키"
        case .history: return "변경 기록"
        }
    }

    var symbol: String {
        switch self {
        case .general: return "gearshape.fill"
        case .connection: return "sparkles"
        case .shortcut: return "command"
        case .history: return "clock.arrow.circlepath"
        }
    }

    /// The icon tile's color, top to bottom.
    var tile: [Color] {
        switch self {
        case .general: return [Color(white: 0.64), Color(white: 0.47)]
        case .connection: return [Color(red: 0.70, green: 0.46, blue: 0.99), Color(red: 0.43, green: 0.27, blue: 0.87)]
        case .shortcut: return [Color(red: 0.38, green: 0.63, blue: 1.00), Color(red: 0.15, green: 0.41, blue: 0.94)]
        case .history: return [Color(red: 1.00, green: 0.69, blue: 0.25), Color(red: 0.97, green: 0.47, blue: 0.11)]
        }
    }

    /// Words the sidebar search matches besides the title.
    var keywords: [String] {
        switch self {
        case .general: return ["권한", "손쉬운 사용", "로그인", "실행", "업데이트", "버전", "로그", "문제"]
        case .connection: return ["ChatGPT", "OpenAI", "Claude", "API", "키", "모델", "계정", "서버", "Ollama"]
        case .shortcut: return ["단축키", "키", "교정", "표시", "위치", "강아지", "팝업"]
        case .history: return ["기록", "지우기", "저장"]
        }
    }

    func matches(_ query: String) -> Bool {
        let search = query.trimmingCharacters(in: .whitespaces)
        guard !search.isEmpty else { return true }
        return ([title] + keywords).contains { $0.localizedCaseInsensitiveContains(search) }
    }
}

/// Which page settings shows, with back and forward as in a browser.
@MainActor
final class SettingsNavigator: ObservableObject {
    static let shared = SettingsNavigator()

    @Published private(set) var pane: SettingsPane
    private var back: [SettingsPane] = []
    private var forward: [SettingsPane] = []

    init(pane: SettingsPane = .general) {
        self.pane = pane
    }

    var canGoBack: Bool { !back.isEmpty }
    var canGoForward: Bool { !forward.isEmpty }

    func go(_ next: SettingsPane) {
        guard next != pane else { return }
        back.append(pane)
        forward.removeAll()
        pane = next
    }

    func goBack() {
        guard let previous = back.popLast() else { return }
        forward.append(pane)
        pane = previous
    }

    func goForward() {
        guard let next = forward.popLast() else { return }
        back.append(pane)
        pane = next
    }
}

/// Whether the app may read and paste text in other apps, checked again whenever it comes forward.
@MainActor
final class AccessibilityStatus: ObservableObject {
    static let shared = AccessibilityStatus()
    @Published private(set) var trusted = AXIsProcessTrusted()
    private var observer: AnyCancellable?

    private init() {
        observer = NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)
            .sink { [weak self] _ in MainActor.assumeIsolated { self?.trusted = AXIsProcessTrusted() } }
    }
}

enum Accessibility {
    /// Asks macOS to list the app under Accessibility, then opens that pane.
    static func openSettings() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        if !AXIsProcessTrustedWithOptions(options) {
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
        }
    }
}

// MARK: - Look

enum SettingsLook {
    static let windowSize = NSSize(width: 720, height: 560)
    static let minimumSize = NSSize(width: 640, height: 440)
    static let sidebarWidth: CGFloat = 215

    static let sidebar = adaptive(0xFFFFFF, 0x262628)
    static let page = adaptive(0xF9F9F9, 0x1E1E1F)
    static let card = adaptive(0xF2F2F3, 0x2B2B2D)
    static let divider = adaptive(0xE4E5E6, 0x3A3A3D)
    static let selection = adaptive(0xEDEDEE, 0x3A3A3D)
    static let search = adaptive(0xF0F0F1, 0x333336)

    private static func adaptive(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let value = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: CGFloat((value >> 16) & 255) / 255, green: CGFloat((value >> 8) & 255) / 255,
                           blue: CGFloat(value & 255) / 255, alpha: 1)
        })
    }
}

/// A titled group of rows on a grey card.
struct SettingsSection<Content: View>: View {
    var title: String?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let title {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .padding(.leading, 10)
            }
            SettingsCard { content }
        }
    }
}

/// Rows on a grey rounded card, grouped as in System Settings.
struct SettingsCard<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(SettingsLook.card, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

/// The hairline between two rows of a card.
struct CardDivider: View {
    @Environment(\.displayScale) private var scale

    var body: some View {
        Rectangle()
            .fill(SettingsLook.divider)
            .frame(height: 1 / max(scale, 1))
            .padding(.horizontal, 10)
    }
}

/// One row of a card: a title with an optional grey line under it, and its control on the right.
struct SettingsRow<Control: View>: View {
    let title: String
    var subtitle: String?
    var subtitleColor: Color?
    var link: (title: String, url: URL)?
    let control: Control

    init(_ title: String, subtitle: String? = nil, subtitleColor: Color? = nil,
         link: (title: String, url: URL)? = nil, @ViewBuilder control: () -> Control) {
        self.title = title
        self.subtitle = subtitle
        self.subtitleColor = subtitleColor
        self.link = link
        self.control = control()
    }

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                if let subtitle {
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(subtitleColor.map(AnyShapeStyle.init) ?? AnyShapeStyle(.secondary))
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let link {
                    Link(link.title, destination: link.url)
                        .font(.subheadline)
                }
            }
            .layoutPriority(1)
            Spacer(minLength: 12)
            control
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(minHeight: 40)
    }
}

extension SettingsRow where Control == EmptyView {
    init(_ title: String, subtitle: String? = nil, subtitleColor: Color? = nil) {
        self.init(title, subtitle: subtitle, subtitleColor: subtitleColor) { EmptyView() }
    }
}

/// A sidebar icon: a white symbol on a colored rounded square.
struct IconTile: View {
    let symbol: String
    let colors: [Color]

    var body: some View {
        RoundedRectangle(cornerRadius: 5, style: .continuous)
            .fill(LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom))
            .frame(width: 20, height: 20)
            .overlay {
                Image(systemName: symbol)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white)
            }
            .accessibilityHidden(true)
    }
}

/// The app's icon with a small green check when it is ready, or an orange mark when not.
struct AppIconBadge: View {
    let size: CGFloat
    let ready: Bool

    var body: some View {
        Image(nsImage: NSApp.applicationIconImage ?? NSImage())
            .resizable()
            .interpolation(.high)
            .frame(width: size, height: size)
            .overlay(alignment: .bottomTrailing) {
                Image(systemName: ready ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(.white, ready ? Color.green : Color.orange)
                    .font(.system(size: size * 0.38, weight: .bold))
                    .background(Circle().fill(.white).padding(1))
                    .offset(x: size * 0.06, y: size * 0.06)
            }
            .accessibilityHidden(true)
    }
}

// MARK: - Sidebar

struct LiveSettingsSidebar: View {
    @ObservedObject private var settings = AppSettings.shared
    @ObservedObject private var account = ChatGPTAccount.shared
    @ObservedObject private var access = AccessibilityStatus.shared

    var body: some View {
        SettingsSidebar(navigator: .shared, ready: access.trusted && settings.missingSetup(account: account) == nil)
    }
}

/// Search, the app's own status, then the pages in groups.
struct SettingsSidebar: View {
    @ObservedObject var navigator: SettingsNavigator
    var ready: Bool
    @State private var query = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField("설정 검색", text: $query)
                    .textFieldStyle(.plain)
            }
            .padding(.horizontal, 10)
            .frame(height: 28)
            .background(SettingsLook.search, in: Capsule())
            .padding(.bottom, 16)

            Button { navigator.go(.general) } label: {
                HStack(spacing: 10) {
                    AppIconBadge(size: 26, ready: ready)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(appName)
                        Text(ready ? "교정 준비됨" : "설정이 필요합니다")
                            .font(.subheadline)
                            .foregroundStyle(ready ? AnyShapeStyle(.secondary) : AnyShapeStyle(Color.orange))
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 5)
                .frame(height: 34)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.bottom, 18)

            ForEach(SettingsPane.groups.indices, id: \.self) { index in
                let panes = SettingsPane.groups[index].filter { $0.matches(query) }
                if !panes.isEmpty {
                    VStack(spacing: 2) {
                        ForEach(panes) { row($0) }
                    }
                    .padding(.bottom, 13)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.top, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(SettingsLook.sidebar.ignoresSafeArea())
    }

    private func row(_ pane: SettingsPane) -> some View {
        Button { navigator.go(pane) } label: {
            HStack(spacing: 7) {
                IconTile(symbol: pane.symbol, colors: pane.tile)
                Text(pane.title)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 6)
            .frame(height: 30)
            .background(navigator.pane == pane ? SettingsLook.selection : .clear,
                        in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(navigator.pane == pane ? .isSelected : [])
    }
}

// MARK: - Pages

struct LiveSettingsDetail: View {
    @ObservedObject private var settings = AppSettings.shared
    @ObservedObject private var account = ChatGPTAccount.shared
    @ObservedObject private var history = History.shared
    @ObservedObject private var access = AccessibilityStatus.shared
    @ObservedObject private var updates = Updates.shared

    var body: some View {
        SettingsDetail(
            settings: settings,
            account: account,
            navigator: .shared,
            trusted: access.trusted,
            historyCount: history.entries.count,
            recorderActions: .init(
                suspend: { AppSettings.shared.suspendHotKey?() },
                resume: { AppSettings.shared.resumeHotKey() },
                apply: { AppSettings.shared.setHotKey($0) }
            ),
            openAccessibility: Accessibility.openSettings,
            openHistory: { WindowController.shared.showHistory() },
            openLog: { NSWorkspace.shared.open(Log.url) },
            clearHistory: { History.shared.clear() },
            checksForUpdates: updates.isAvailable ? $updates.checksAutomatically : nil,
            checkForUpdates: updates.isAvailable ? { Updates.shared.checkNow() } : nil
        )
    }
}

/// The page the sidebar points at.
struct SettingsDetail: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var account: ChatGPTAccount
    @ObservedObject var navigator: SettingsNavigator
    var trusted: Bool
    var historyCount = 0
    var recorderActions: HotKeyRecorderControl.Actions?
    var openAccessibility: () -> Void = {}
    var openHistory: () -> Void = {}
    var openLog: () -> Void = {}
    var clearHistory: () -> Void = {}
    var version = Updates.currentVersion
    /// Whether Sparkle checks by itself; nil when this copy can't update itself.
    var checksForUpdates: Binding<Bool>?
    var checkForUpdates: (() -> Void)?
    @State var recorderState: HotKeyRecorderState = .idle

    @State private var loginItemError: String?
    @State private var confirmsClear = false

    private var missingSetup: String? { settings.missingSetup(account: account) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                switch navigator.pane {
                case .general: general
                case .connection: connection
                case .shortcut: shortcut
                case .history: historyPage
                }
            }
            .padding(.leading, 19)
            .padding(.trailing, 20)
            .padding(.top, 10)
            .padding(.bottom, 24)
        }
        .background(SettingsLook.page.ignoresSafeArea())
        .chatGPTPlanNotice(account)
        .alert("변경 기록을 모두 지울까요?", isPresented: $confirmsClear) {
            Button("취소", role: .cancel) {}
            Button("모두 지우기", role: .destructive, action: clearHistory)
        } message: {
            Text("지운 기록은 되살릴 수 없습니다.")
        }
    }

    // MARK: 일반

    @ViewBuilder private var general: some View {
        SettingsSection {
            statusRow
            CardDivider()
            SettingsRow("손쉬운 사용", subtitle: "선택한 글을 복사하고 고친 글을 붙여 넣는 데 씁니다.") {
                // The button to allow it is in the status row above.
                Label {
                    Text(trusted ? "허용됨" : "꺼져 있음").foregroundStyle(.secondary)
                } icon: {
                    Image(systemName: trusted ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .foregroundStyle(trusted ? Color.green : Color.orange)
                }
            }
        }
        SettingsSection(title: "실행") {
            SettingsRow("로그인할 때 실행", subtitle: loginItemError ?? "Mac을 켜면 메뉴 막대에서 바로 기다립니다.",
                        subtitleColor: loginItemError == nil ? nil : .red) {
                Toggle("로그인할 때 실행", isOn: Binding(
                    get: { settings.launchAtLogin },
                    set: { loginItemError = settings.setLaunchAtLogin($0) }
                ))
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
            }
        }
        SettingsSection(title: "업데이트") {
            SettingsRow("버전 \(version)", subtitle: checkForUpdates == nil
                        ? "직접 빌드해 실행한 앱은 스스로 업데이트하지 않습니다."
                        : "새 버전이 나오면 알려 주고, 누르면 설치합니다.") {
                if let checkForUpdates {
                    Button("업데이트 확인", action: checkForUpdates)
                }
            }
            if let checksForUpdates {
                CardDivider()
                SettingsRow("자동으로 확인", subtitle: "하루에 한 번 GitHub에서 새 버전이 있는지 봅니다.") {
                    Toggle("자동으로 확인", isOn: checksForUpdates)
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.small)
                }
            }
        }
        SettingsSection(title: "문제 해결") {
            SettingsRow("로그", subtitle: "앱이 한 일을 기록합니다. 고친 글의 내용은 남기지 않습니다.") {
                Button("로그 보기", action: openLog)
            }
        }
    }

    /// Whether the app can correct now, and the one thing to do if not.
    private var statusRow: some View {
        HStack(spacing: 12) {
            AppIconBadge(size: 32, ready: trusted && missingSetup == nil)
            VStack(alignment: .leading, spacing: 2) {
                Group {
                    if !trusted {
                        Text("손쉬운 사용 권한이 필요합니다")
                    } else if missingSetup != nil {
                        Text("AI 연결이 필요합니다")
                    } else {
                        Text("교정할 준비가 됐습니다")
                    }
                }
                .fontWeight(.semibold)
                Text(!trusted ? "허용해야 다른 앱에서 선택한 글을 고칠 수 있습니다."
                     : missingSetup ?? "다른 앱에서 글을 선택하고 \(settings.hotKey.label)를 누르세요.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 12)
            if !trusted {
                Button("허용하기…", action: openAccessibility)
            } else if missingSetup != nil {
                Button("연결하기") { navigator.go(.connection) }
            } else {
                Button("변경 기록 열기", action: openHistory)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 12)
    }

    // MARK: AI 연결

    @ViewBuilder private var connection: some View {
        SettingsSection {
            ConnectionForm(settings: settings, account: account)
        }
    }

    // MARK: 단축키

    @ViewBuilder private var shortcut: some View {
        SettingsSection {
            SettingsRow("교정",
                        subtitle: recorderState.isIdle
                            ? "다른 앱에서 글을 선택하고 누르면 그 자리에서 고친 글로 바뀝니다."
                            : recorderState.hint,
                        subtitleColor: recorderState.tint) {
                HotKeyRecorder(hotKey: settings.hotKey, state: $recorderState, actions: recorderActions)
            }
        }
        SettingsSection(title: "교정 중 표시") {
            SettingsRow("표시 위치", subtitle: settings.hudPlacement.detail) {
                Picker("표시 위치", selection: $settings.hudPlacement) {
                    ForEach(HUDPlacement.allCases) { placement in
                        Text(placement.title).tag(placement)
                    }
                }
                .labelsHidden()
                .fixedSize()
            }
        }
    }

    // MARK: 변경 기록

    @ViewBuilder private var historyPage: some View {
        SettingsSection {
            SettingsRow("기록 남기기",
                        subtitle: settings.keepHistory ? "고친 글을 이 Mac에만 저장합니다." : "고친 글을 저장하지 않고, 앱을 끄면 지웁니다.") {
                Toggle("기록 남기기", isOn: $settings.keepHistory)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.small)
            }
            CardDivider()
            SettingsRow("변경 기록", subtitle: historyCount == 0 ? "아직 고친 글이 없습니다." : "고친 글 \(historyCount)개") {
                Button("열기", action: openHistory)
            }
        }
        SettingsSection {
            SettingsRow("기록 모두 지우기", subtitle: "지운 기록은 되살릴 수 없습니다.") {
                Button("모두 지우기…") { confirmsClear = true }
                    .disabled(historyCount == 0)
            }
        }
    }
}

/// The settings window as one view, for snapshots: sidebar and page side by side.
struct SettingsPreview: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var account: ChatGPTAccount
    var pane: SettingsPane
    var trusted = true
    var historyCount = 0
    var recorderState: HotKeyRecorderState = .idle

    var body: some View {
        let navigator = SettingsNavigator(pane: pane)
        HStack(spacing: 0) {
            SettingsSidebar(navigator: navigator, ready: trusted && settings.missingSetup(account: account) == nil)
                .frame(width: SettingsLook.sidebarWidth)
            SettingsDetail(settings: settings, account: account, navigator: navigator, trusted: trusted,
                           historyCount: historyCount, checksForUpdates: .constant(true), checkForUpdates: {},
                           recorderState: recorderState)
        }
    }
}

// MARK: - AI connection

/// Picks the provider and fills in what it needs, as rows of a card. Used in settings and onboarding.
struct ConnectionForm: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var account: ChatGPTAccount

    @State private var signInError: String?
    @State private var newKey = ""
    @State private var editingKey = false
    @State private var keyError: String?
    @State private var serverModels: [String] = []

    private static let fieldWidth: CGFloat = 220

    var body: some View {
        SettingsRow("연결 방법") {
            Picker("연결 방법", selection: $settings.provider) {
                ForEach(ProviderKind.allCases) { Text($0.title).tag($0) }
            }
            .labelsHidden()
            .fixedSize()
        }
        .onChange(of: settings.provider) { _, _ in
            editingKey = false
            newKey = ""
            keyError = nil
        }

        switch settings.provider {
        case .chatgpt:
            chatGPTRows
        case .openai:
            CardDivider()
            keyRow(.openai)
            CardDivider()
            SettingsRow("모델") {
                Picker("모델", selection: modelBinding) {
                    ForEach(Corrector.openAIModels, id: \.id) { Text($0.label).tag($0.id) }
                }
                .labelsHidden()
                .fixedSize()
            }
        case .anthropic:
            CardDivider()
            keyRow(.anthropic)
            CardDivider()
            SettingsRow("모델") {
                TextField("모델", text: modelBinding, prompt: Text(ProviderKind.anthropic.defaultModel))
                    .labelsHidden()
                    .textFieldStyle(.roundedBorder)
                    .frame(width: Self.fieldWidth)
            }
        case .compatible:
            compatibleRows
        }
    }

    private var modelBinding: Binding<String> {
        Binding(get: { settings.model }, set: { settings.model = $0 })
    }

    // MARK: ChatGPT

    @ViewBuilder private var chatGPTRows: some View {
        CardDivider()
        if account.isSignedIn {
            SettingsRow("계정", subtitle: account.email ?? "연결됨") {
                Button("로그아웃") { Task { await account.signOut() } }
            }
            CardDivider()
            SettingsRow("모델") {
                Picker("모델", selection: modelBinding) {
                    if !account.models.contains(where: { $0.slug == settings.model }) {
                        Text(settings.model).tag(settings.model)
                    }
                    ForEach(account.models) { Text($0.displayName).tag($0.slug) }
                }
                .labelsHidden()
                .fixedSize()
            }
            .task { await account.loadModels() }
            .onChange(of: account.models) { _, models in
                // Keep a model this account can use.
                if let first = models.first, !models.contains(where: { $0.slug == settings.model }) {
                    settings.model = first.slug
                }
            }
            CardDivider()
            SettingsRow("ChatGPT 플랜 사용 중", subtitle: "교정 요청은 ChatGPT 플랜 사용량에서 빠집니다.") {
                Link("사용량 관리", destination: ChatGPTAuth.usagePage)
            }
        } else {
            SettingsRow("ChatGPT 계정",
                        subtitle: signInError ?? (account.isSigningIn
                            ? "브라우저에서 로그인을 마쳐 주세요."
                            : "API 키 없이 내 ChatGPT 계정으로 연결합니다."),
                        subtitleColor: signInError == nil ? nil : .red) {
                HStack(spacing: 8) {
                    if account.isSigningIn {
                        Button("멈추기") { account.cancelSignIn() }
                    }
                    ContinueWithChatGPTButton(isBusy: account.isSigningIn, action: signIn)
                }
            }
            if account.credentials != nil, !account.isSigningIn {
                CardDivider()
                SettingsRow("전에 연결한 계정", subtitle: account.email ?? "알 수 없음") {
                    Button("다른 계정 사용") { Task { await account.forgetAccount() } }
                }
            }
        }
    }

    private func signIn() {
        signInError = nil
        Task {
            do {
                try await account.signIn()
                settings.provider = .chatgpt
            } catch ChatGPTError.cancelled {
                // The user stopped it; nothing to report.
            } catch {
                signInError = error.localizedDescription
            }
        }
    }

    // MARK: API keys

    @ViewBuilder private func keyRow(_ kind: ProviderKind, optional: Bool = false) -> some View {
        let _ = settings.keyRevision
        let keyPage = kind.keyPage ?? CompatiblePreset.matching(settings.compatibleBaseURL)?.keyPage
        if let saved = settings.apiKey(for: kind), !editingKey {
            SettingsRow("API 키",
                        subtitle: settings.usesEnvironmentKey(for: kind)
                            ? "환경 변수 OPENAI_API_KEY의 키를 쓰고 있습니다."
                            : "키체인에 저장했습니다.") {
                HStack(spacing: 8) {
                    Text("••••\(String(saved.suffix(4)))").foregroundStyle(.secondary).monospaced()
                    Button("바꾸기") { editingKey = true }
                    if optional, !settings.usesEnvironmentKey(for: kind) {
                        Button("지우기") { settings.removeAPIKey(for: kind) }
                    }
                }
            }
        } else {
            SettingsRow("API 키", subtitle: keyError ?? (optional ? "필요한 서비스만 넣으면 됩니다." : nil),
                        subtitleColor: keyError == nil ? nil : .red,
                        link: keyPage.map { (title: "키 만들기", url: $0) }) {
                HStack(spacing: 8) {
                    SecureField("API 키", text: $newKey, prompt: Text("붙여 넣기"))
                        .labelsHidden()
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 180)
                        .onSubmit { saveKey(kind) }
                    if editingKey { Button("취소") { editingKey = false; newKey = "" } }
                    Button("저장") { saveKey(kind) }
                        .disabled(newKey.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }

    private func saveKey(_ kind: ProviderKind) {
        if settings.saveAPIKey(newKey, for: kind) {
            newKey = ""
            editingKey = false
            keyError = nil
        } else {
            keyError = "키체인에 저장하지 못했습니다."
        }
    }

    // MARK: OpenAI-compatible

    @ViewBuilder private var compatibleRows: some View {
        CardDivider()
        SettingsRow("서비스") {
            Menu(CompatiblePreset.matching(settings.compatibleBaseURL)?.name ?? "직접 입력") {
                ForEach(CompatiblePreset.all) { preset in
                    Button(preset.name) { settings.compatibleBaseURL = preset.baseURL }
                }
            }
            .fixedSize()
        }
        CardDivider()
        SettingsRow("주소") {
            TextField("주소", text: $settings.compatibleBaseURL, prompt: Text("https://…/v1"))
                .labelsHidden()
                .textFieldStyle(.roundedBorder)
                .frame(width: Self.fieldWidth)
        }
        CardDivider()
        keyRow(.compatible, optional: true)
        CardDivider()
        SettingsRow("모델") {
            HStack(spacing: 4) {
                if !serverModels.isEmpty {
                    Menu {
                        ForEach(serverModels, id: \.self) { name in
                            Button(name) { settings.model = name }
                        }
                    } label: {
                        Image(systemName: "list.bullet")
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                    .help("서버에 있는 모델에서 고르기")
                }
                TextField("모델", text: modelBinding, prompt: Text("모델 이름"))
                    .labelsHidden()
                    .textFieldStyle(.roundedBorder)
                    .frame(width: Self.fieldWidth)
            }
        }
        .task(id: "\(settings.compatibleBaseURL)#\(settings.keyRevision)") {
            serverModels = (try? await ModelCatalog.compatibleModels(
                baseURL: settings.compatibleBaseURL, key: settings.apiKey(for: .compatible))) ?? []
        }
    }
}

/// The sign-in button, labeled as OpenAI's guidelines ask.
struct ContinueWithChatGPTButton: View {
    var isBusy = false
    var large = false
    let action: () -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if isBusy {
                    ProgressView().controlSize(.small)
                }
                Text("ChatGPT로 계속하기")
                    .font(.system(size: large ? 14 : 12, weight: .semibold))
            }
            .foregroundStyle(scheme == .dark ? Color.black : Color.white)
            .padding(.horizontal, large ? 22 : 14)
            .frame(height: large ? 40 : 26)
            .background(scheme == .dark ? Color.white : Color.black, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(isBusy)
        .opacity(isBusy ? 0.6 : 1)
    }
}

extension View {
    /// Shown once, after the first sign-in that allows ChatGPT plan usage.
    func chatGPTPlanNotice(_ account: ChatGPTAccount) -> some View {
        alert("ChatGPT 플랜을 사용하고 있어요", isPresented: Binding(
            get: { account.showsPlanNotice },
            set: { account.showsPlanNotice = $0 }
        )) {
            Button("확인") {}
            Button("사용량 관리") { NSWorkspace.shared.open(ChatGPTAuth.usagePage) }
        } message: {
            Text("이 앱의 교정 요청은 ChatGPT 플랜 사용량에서 빠집니다. 사용량과 이 앱의 한도는 ChatGPT 설정에서 관리할 수 있습니다.")
        }
    }
}

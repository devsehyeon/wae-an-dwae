import AppKit
import ApplicationServices
import SwiftUI

/// First launch: turn on Accessibility, connect an AI, try one correction.
struct OnboardingView: View {
    static let contentSize = NSSize(width: 540, height: 500)

    enum Step: Int, CaseIterable {
        case permission, connect, tryIt
    }

    @ObservedObject var settings: AppSettings
    @ObservedObject var account: ChatGPTAccount
    @State var step: Step = .permission
    @State var trusted: Bool
    var checksPermission = true
    var openAccessibility: () -> Void = {}
    var finish: () -> Void = {}
    @State var showsOtherMethods = false

    @State private var signInError: String?
    @State private var sample = "다음주 쯤 회의자료를 보내 드릴께요."
    @State private var trying = false
    @State private var tryResult: String?
    @State private var tryError: String?

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "text.badge.checkmark")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(Color.accentColor)
                Text("\(appName) 시작하기")
                    .font(.headline)
                Spacer()
                Text("\(step.rawValue + 1) / \(Step.allCases.count)")
                    .font(.callout)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 24)
            .padding(.top, 36)
            .padding(.bottom, 14)
            Divider()

            Group {
                switch step {
                case .permission: permission
                case .connect: connect
                case .tryIt: tryIt
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

            Divider()
            footer
        }
        .frame(width: Self.contentSize.width, height: Self.contentSize.height)
        .background(Color(nsColor: .windowBackgroundColor))
        .onReceive(Timer.publish(every: 1, on: .main, in: .common).autoconnect()) { _ in
            if checksPermission, step == .permission { trusted = AXIsProcessTrusted() }
        }
    }

    // MARK: Steps

    private var permission: some View {
        VStack(alignment: .leading, spacing: 14) {
            title("손쉬운 사용 권한을 켜 주세요")
            Text("단축키를 누르면 선택한 글을 복사하고, 고친 글을 그 자리에 붙여 넣습니다. 이 동작에 손쉬운 사용 권한이 필요합니다. 글은 단축키를 누를 때만 읽습니다.")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if trusted {
                Label("허용됨", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                    .font(.body.weight(.medium))
                    .padding(.top, 6)
            } else {
                Button("시스템 설정 열기", action: openAccessibility)
                    .controlSize(.large)
                    .padding(.top, 6)
                Text("목록에서 \(appName)을 켜고 이 창으로 돌아오세요.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(28)
    }

    @ViewBuilder private var connect: some View {
        if showsOtherMethods {
            VStack(alignment: .leading, spacing: 0) {
                title("어떤 AI로 교정할까요?")
                    .padding(.horizontal, 28)
                    .padding(.top, 28)
                ScrollView {
                    SettingsCard {
                        ConnectionForm(settings: settings, account: account)
                    }
                    .padding(.horizontal, 28)
                    .padding(.vertical, 16)
                }
                Button("ChatGPT 계정으로 연결하기") {
                    showsOtherMethods = false
                    settings.provider = .chatgpt
                }
                .buttonStyle(.link)
                .padding(.horizontal, 28)
                .padding(.bottom, 16)
            }
        } else {
            VStack(alignment: .leading, spacing: 14) {
                title("어떤 AI로 교정할까요?")
                if settings.provider == .chatgpt, account.isSignedIn {
                    Label("ChatGPT 플랜을 사용하고 있어요", systemImage: "checkmark.circle.fill")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.green)
                        .padding(.top, 4)
                    Text("교정 요청은 \(account.email ?? "연결한") 계정의 ChatGPT 플랜 사용량에서 빠집니다. 사용량과 이 앱의 한도는 ChatGPT 설정에서 관리할 수 있습니다.")
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Link("사용량 관리", destination: ChatGPTAuth.usagePage)
                } else {
                    Text("ChatGPT 계정이 있다면 API 키 없이 바로 연결할 수 있습니다. 교정에 드는 사용량은 ChatGPT 플랜에서 빠집니다.")
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    ContinueWithChatGPTButton(isBusy: account.isSigningIn, large: true, action: signIn)
                        .padding(.top, 6)
                    if account.isSigningIn {
                        HStack {
                            Text("브라우저에서 로그인을 마쳐 주세요.").foregroundStyle(.secondary)
                            Button("멈추기") { account.cancelSignIn() }.buttonStyle(.link)
                        }
                        .font(.callout)
                    }
                    if let signInError {
                        Text(signInError).font(.callout).foregroundStyle(.red)
                    }
                    Spacer().frame(height: 10)
                    Button("API 키나 내 컴퓨터 모델로 연결하기") {
                        showsOtherMethods = true
                        if settings.provider == .chatgpt { settings.provider = .openai }
                    }
                    .buttonStyle(.link)
                }
            }
            .padding(28)
        }
    }

    private var tryIt: some View {
        VStack(alignment: .leading, spacing: 14) {
            title("시험해 보기")
            Text("다른 앱에서는 글을 선택하고 \(settings.hotKey.label)를 누르면 그 자리에서 고쳐집니다. 여기서 먼저 한 번 해 보세요.")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            TextEditor(text: $sample)
                .font(.body)
                .scrollContentBackground(.hidden)
                .padding(8)
                .frame(height: 64)
                .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 8))
                .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(Color(nsColor: .separatorColor)) }
            HStack(spacing: 10) {
                Button("교정해 보기", action: runTry)
                    .disabled(trying || sample.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                if trying { ProgressView().controlSize(.small) }
            }
            if let tryResult {
                VStack(alignment: .leading, spacing: 6) {
                    Text(Diff.summary(Diff.changes(from: sample, to: tryResult)))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    Text(tryResult)
                        .textSelection(.enabled)
                }
            }
            if let tryError {
                Text(tryError).font(.callout).foregroundStyle(.red)
            }
        }
        .padding(28)
    }

    private func title(_ text: String) -> some View {
        Text(text).font(.title2.weight(.semibold))
    }

    // MARK: Footer

    private var footer: some View {
        HStack {
            if step != .permission {
                Button("이전") { move(-1) }
            }
            Spacer()
            switch step {
            case .permission:
                if !trusted { Button("나중에") { move(1) } }
                Button("다음") { move(1) }
                    .keyboardShortcut(.defaultAction)
                    .disabled(!trusted)
            case .connect:
                if settings.missingSetup(account: account) != nil { Button("나중에") { move(1) } }
                Button("다음") { move(1) }
                    .keyboardShortcut(.defaultAction)
                    .disabled(settings.missingSetup(account: account) != nil)
            case .tryIt:
                Button("시작하기") {
                    settings.onboardingDone = true
                    finish()
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
    }

    private func move(_ delta: Int) {
        step = Step(rawValue: step.rawValue + delta) ?? step
    }

    private func signIn() {
        signInError = nil
        Task {
            do {
                try await account.signIn()
                settings.provider = .chatgpt
                // This step already says the plan is in use, so skip the one-time alert.
                account.showsPlanNotice = false
            } catch ChatGPTError.cancelled {
            } catch {
                signInError = error.localizedDescription
            }
        }
    }

    private func runTry() {
        trying = true
        tryError = nil
        tryResult = nil
        let text = sample
        Task {
            defer { trying = false }
            do {
                let corrector = try await Corrector.current(settings: settings, account: account)
                tryResult = try await corrector.correct(text).trimmingCharacters(in: .whitespacesAndNewlines)
            } catch {
                tryError = error.localizedDescription
            }
        }
    }
}

import AppKit
import Carbon
import SwiftUI

/// The user's hotkey: a virtual key code plus Carbon modifier flags, saved in UserDefaults.
struct HotKeySetting: Equatable {
    let keyCode: Int
    let modifiers: Int // Carbon mask: cmdKey | optionKey | controlKey | shiftKey

    static let `default` = HotKeySetting(keyCode: kVK_ANSI_S, modifiers: cmdKey | optionKey | controlKey)

    private static let keyCodeKey = "hotKeyCode"
    private static let modifiersKey = "hotKeyModifiers"

    static func load() -> HotKeySetting {
        let defaults = UserDefaults.standard
        guard defaults.object(forKey: keyCodeKey) != nil else { return .default }
        return HotKeySetting(
            keyCode: defaults.integer(forKey: keyCodeKey),
            modifiers: defaults.integer(forKey: modifiersKey)
        )
    }

    func save() {
        UserDefaults.standard.set(keyCode, forKey: Self.keyCodeKey)
        UserDefaults.standard.set(modifiers, forKey: Self.modifiersKey)
    }

    /// "⌃⌥⌘S", in the order macOS menus use.
    var label: String {
        var text = ""
        if modifiers & controlKey != 0 { text += "⌃" }
        if modifiers & optionKey != 0 { text += "⌥" }
        if modifiers & shiftKey != 0 { text += "⇧" }
        if modifiers & cmdKey != 0 { text += "⌘" }
        return text + (Self.keyNames[keyCode] ?? "키 \(keyCode)")
    }

    /// What a key press would become.
    enum Check {
        /// Usable. `note` is optional information shown under the field.
        case ok(HotKeySetting, note: String?)
        /// Usable, but macOS already uses it; ask before taking it.
        case confirm(HotKeySetting, reason: String)
        case rejected(String)
    }

    private static let functionKeyCodes: Set<Int> = [
        kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6,
        kVK_F7, kVK_F8, kVK_F9, kVK_F10, kVK_F11, kVK_F12,
    ]

    static func check(_ event: NSEvent) -> Check {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        var modifiers = 0
        if flags.contains(.command) { modifiers |= cmdKey }
        if flags.contains(.option) { modifiers |= optionKey }
        if flags.contains(.control) { modifiers |= controlKey }
        if flags.contains(.shift) { modifiers |= shiftKey }

        let keyCode = Int(event.keyCode)
        guard keyNames[keyCode] != nil else { return .rejected("이 키는 쓸 수 없습니다.") }
        let setting = HotKeySetting(keyCode: keyCode, modifiers: modifiers)

        // A plain key or ⇧ alone would stop that character from being typed anywhere.
        // Function keys are fine on their own.
        if modifiers & ~shiftKey == 0, !functionKeyCodes.contains(keyCode) {
            return .rejected("⌘, ⌃, ⌥ 중 하나를 함께 눌러 주세요.")
        }
        // The app sends ⌘C and ⌘V itself to copy the selection and paste the result.
        if modifiers == cmdKey, keyCode == kVK_ANSI_C || keyCode == kVK_ANSI_V {
            return .rejected(setting.copyPasteRejection)
        }
        if setting.isTakenBySystem {
            return .confirm(setting, reason: setting.systemConflictReason)
        }
        return .ok(setting, note: "앱이 켜져 있는 동안 모든 앱에서 \(setting.label)를 이 앱이 받습니다.")
    }

    var copyPasteRejection: String {
        "\(label)는 이 앱이 복사·붙여넣기에 쓰는 키라 쓸 수 없습니다."
    }

    var systemConflictReason: String {
        "\(label)는 macOS에서 이미 사용 중입니다."
    }

    /// Whether an enabled macOS shortcut (Spotlight, Mission Control, screenshots…) uses this key.
    /// Reads the same list System Settings › Keyboard › Keyboard Shortcuts shows.
    var isTakenBySystem: Bool {
        var unmanaged: Unmanaged<CFArray>?
        guard CopySymbolicHotKeys(&unmanaged) == noErr,
              let hotKeys = unmanaged?.takeRetainedValue() as? [[String: Any]]
        else { return false }
        let mask = cmdKey | optionKey | controlKey | shiftKey
        return hotKeys.contains { hotKey in
            guard (hotKey[kHISymbolicHotKeyEnabled as String] as? Bool) == true,
                  let code = hotKey[kHISymbolicHotKeyCode as String] as? Int,
                  let mods = hotKey[kHISymbolicHotKeyModifiers as String] as? Int
            else { return false }
            return code == keyCode && mods & mask == modifiers & mask
        }
    }

    /// Names for keys as they read on a US keyboard, independent of the input source
    /// (so the label stays "S" even while typing in Korean).
    static let keyNames: [Int: String] = {
        var names: [Int: String] = [
            kVK_ANSI_A: "A", kVK_ANSI_B: "B", kVK_ANSI_C: "C", kVK_ANSI_D: "D", kVK_ANSI_E: "E",
            kVK_ANSI_F: "F", kVK_ANSI_G: "G", kVK_ANSI_H: "H", kVK_ANSI_I: "I", kVK_ANSI_J: "J",
            kVK_ANSI_K: "K", kVK_ANSI_L: "L", kVK_ANSI_M: "M", kVK_ANSI_N: "N", kVK_ANSI_O: "O",
            kVK_ANSI_P: "P", kVK_ANSI_Q: "Q", kVK_ANSI_R: "R", kVK_ANSI_S: "S", kVK_ANSI_T: "T",
            kVK_ANSI_U: "U", kVK_ANSI_V: "V", kVK_ANSI_W: "W", kVK_ANSI_X: "X", kVK_ANSI_Y: "Y",
            kVK_ANSI_Z: "Z",
            kVK_ANSI_0: "0", kVK_ANSI_1: "1", kVK_ANSI_2: "2", kVK_ANSI_3: "3", kVK_ANSI_4: "4",
            kVK_ANSI_5: "5", kVK_ANSI_6: "6", kVK_ANSI_7: "7", kVK_ANSI_8: "8", kVK_ANSI_9: "9",
            kVK_ANSI_Minus: "-", kVK_ANSI_Equal: "=", kVK_ANSI_LeftBracket: "[",
            kVK_ANSI_RightBracket: "]", kVK_ANSI_Semicolon: ";", kVK_ANSI_Quote: "'",
            kVK_ANSI_Comma: ",", kVK_ANSI_Period: ".", kVK_ANSI_Slash: "/",
            kVK_ANSI_Backslash: "\\", kVK_ANSI_Grave: "`",
            kVK_Space: "Space", kVK_Return: "↩", kVK_Tab: "⇥", kVK_Delete: "⌫",
            kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓",
        ]
        let functionKeys = [kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6,
                            kVK_F7, kVK_F8, kVK_F9, kVK_F10, kVK_F11, kVK_F12]
        for (index, code) in functionKeys.enumerated() { names[code] = "F\(index + 1)" }
        return names
    }()
}

enum HotKeyRecorderState {
    case idle
    case recording
    case rejected(String)
    case conflict(HotKeySetting, reason: String)
    case saved(String)
    case unavailable(String)

    var hint: String {
        switch self {
        case .idle:
            return "단축키 칸을 클릭한 뒤 새 조합을 누르세요."
        case .recording:
            return "새 단축키를 누르세요. Esc를 누르면 취소합니다."
        case .rejected(let reason):
            return "\(reason) 다른 조합을 눌러 다시 시도하세요."
        case .conflict(_, let reason):
            return "\(reason) 확인 창에서 계속 사용할지 선택하세요."
        case .saved(let note), .unavailable(let note):
            return note
        }
    }

    var hintIcon: String {
        switch self {
        case .idle, .recording: return "info.circle"
        case .rejected, .unavailable: return "exclamationmark.circle"
        case .conflict: return "exclamationmark.triangle"
        case .saved: return "checkmark.circle"
        }
    }

    /// The color of the field's border and the note under it; nil leaves both as usual.
    var tint: Color? {
        switch self {
        case .idle, .recording, .saved: return nil
        case .rejected, .unavailable: return Color(nsColor: .systemRed)
        case .conflict: return Color(nsColor: .systemOrange)
        }
    }

    var isIdle: Bool {
        if case .idle = self { return true }
        return false
    }

    var isCapturing: Bool {
        switch self {
        case .recording, .rejected: return true
        default: return false
        }
    }

    func buttonLabel(for hotKey: HotKeySetting) -> (title: String, icon: String) {
        switch self {
        case .recording: return ("새 단축키 입력", "record.circle")
        case .rejected: return ("다시 입력", "exclamationmark.circle")
        case .conflict(let candidate, _): return (candidate.label, "exclamationmark.triangle")
        default: return (hotKey.label, "keyboard")
        }
    }
}

struct HotKeyRecorder: View {
    let hotKey: HotKeySetting
    @Binding var state: HotKeyRecorderState
    let actions: HotKeyRecorderControl.Actions?

    /// Drawn like a text field: the shortcut in a white box, the system focus ring while recording.
    /// The text is the base view so the row's label lines up with it on the baseline; the
    /// button that takes clicks and keys sits behind it.
    var body: some View {
        let label = state.buttonLabel(for: hotKey)
        let tint = state.tint
        let shape = RoundedRectangle(cornerRadius: HotKeyRecorderControl.radius)
        Text(label.title)
            .font(.body.weight(state.isCapturing ? .regular : .medium))
            .foregroundStyle(state.isCapturing ? AnyShapeStyle(.secondary) : AnyShapeStyle(tint ?? .primary))
            .lineLimit(1)
            .frame(width: HotKeyRecorderControl.size.width, height: HotKeyRecorderControl.size.height)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .background {
                HotKeyInput(hotKey: hotKey, state: $state, actions: actions)
                    .background(Color(nsColor: .textBackgroundColor), in: shape)
                    .overlay {
                        shape.strokeBorder(tint ?? Color.primary.opacity(0.2), lineWidth: 1)
                            .allowsHitTesting(false)
                    }
            }
    }
}

private struct HotKeyInput: NSViewRepresentable {
    let hotKey: HotKeySetting
    @Binding var state: HotKeyRecorderState
    let actions: HotKeyRecorderControl.Actions?

    func makeNSView(context: Context) -> HotKeyRecorderControl {
        HotKeyRecorderControl(hotKey: hotKey, state: state)
    }

    func updateNSView(_ view: HotKeyRecorderControl, context: Context) {
        view.configure(hotKey: hotKey, actions: actions) { state = $0 }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: HotKeyRecorderControl, context: Context) -> CGSize? {
        let size = nsView.intrinsicContentSize
        return CGSize(width: min(proposal.width ?? size.width, size.width), height: size.height)
    }
}

/// While this button captures keys, the live global shortcut is suspended.
final class HotKeyRecorderControl: NSButton {
    struct Actions {
        let suspend: () -> Void
        let resume: () -> Void
        let apply: (HotKeySetting) -> Bool
    }

    private var hotKey: HotKeySetting
    private var captureState: HotKeyRecorderState
    private var actions: Actions?
    private var onStateChange: ((HotKeyRecorderState) -> Void)?
    private var didSuspendHotKey = false

    init(hotKey: HotKeySetting, state: HotKeyRecorderState) {
        self.hotKey = hotKey
        self.captureState = state
        super.init(frame: .zero)
        setButtonType(.momentaryChange)
        title = ""
        isBordered = false
        focusRingType = .exterior
        target = self
        action = #selector(beginRecording)
        setAccessibilityLabel("교정 단축키 변경")
        updateAccessibilityValue()
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    static let radius: CGFloat = 6

    static let size = NSSize(width: 130, height: 24)

    override var intrinsicContentSize: NSSize { Self.size }
    override var acceptsFirstResponder: Bool { true }
    override var focusRingMaskBounds: NSRect { bounds }

    override func drawFocusRingMask() {
        NSBezierPath(roundedRect: bounds, xRadius: Self.radius, yRadius: Self.radius).fill()
    }

    func configure(
        hotKey: HotKeySetting, actions: Actions?, onStateChange: @escaping (HotKeyRecorderState) -> Void
    ) {
        self.actions = actions
        self.onStateChange = onStateChange
        if self.hotKey != hotKey {
            self.hotKey = hotKey
            updateAccessibilityValue()
        }
    }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        if let window, window !== newWindow {
            NotificationCenter.default.removeObserver(self, name: NSWindow.didResignKeyNotification, object: window)
            NotificationCenter.default.removeObserver(self, name: NSWindow.willCloseNotification, object: window)
            if didSuspendHotKey {
                resumeHotKey()
                captureState = .idle
            }
        }
        super.viewWillMove(toWindow: newWindow)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard let window else { return }
        NotificationCenter.default.addObserver(
            self, selector: #selector(windowResignedKey(_:)),
            name: NSWindow.didResignKeyNotification, object: window
        )
        NotificationCenter.default.addObserver(
            self, selector: #selector(windowWillClose(_:)),
            name: NSWindow.willCloseNotification, object: window
        )
    }

    @objc private func beginRecording() {
        guard let actions, !didSuspendHotKey, window?.makeFirstResponder(self) == true else { return }
        actions.suspend()
        didSuspendHotKey = true
        transition(to: .recording)
    }

    override func resignFirstResponder() -> Bool {
        let resigned = super.resignFirstResponder()
        if resigned, captureState.isCapturing { cancelRecording() }
        return resigned
    }

    @objc private func windowResignedKey(_ notification: Notification) {
        if captureState.isCapturing { cancelRecording() }
    }

    @objc private func windowWillClose(_ notification: Notification) {
        cancelRecording()
    }

    override func keyDown(with event: NSEvent) {
        if !record(event) { super.keyDown(with: event) }
    }

    // Command combinations can arrive as key equivalents before keyDown.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard event.type == .keyDown, window?.firstResponder === self else { return false }
        return record(event)
    }

    private func record(_ event: NSEvent) -> Bool {
        guard captureState.isCapturing else { return false }
        if event.isARepeat { return true }
        if event.keyCode == UInt16(kVK_Escape) {
            cancelRecording()
            return true
        }
        switch HotKeySetting.check(event) {
        case let .ok(setting, note):
            apply(setting, note: note)
        case let .confirm(setting, reason):
            confirm(setting, reason: reason)
        case let .rejected(reason):
            NSSound.beep()
            transition(to: .rejected(reason))
        }
        return true
    }

    private func confirm(_ setting: HotKeySetting, reason: String) {
        guard let window else { cancelRecording(); return }
        transition(to: .conflict(setting, reason: reason))
        let alert = NSAlert()
        alert.messageText = reason
        alert.informativeText = "이 앱이 켜져 있는 동안에는 macOS 대신 이 앱이 \(setting.label)를 받습니다. 시스템 설정의 키보드 단축키에서 macOS 쪽 조합을 바꿀 수도 있습니다."
        alert.addButton(withTitle: "취소").keyEquivalent = "\u{1B}"
        alert.addButton(withTitle: "그래도 사용")
        alert.beginSheetModal(for: window) { [weak self] response in
            guard let self, case .conflict = self.captureState else { return }
            if response == .alertSecondButtonReturn {
                self.apply(setting, note: "macOS 단축키 대신 이 앱이 \(setting.label)를 받습니다.")
            } else {
                self.cancelRecording()
            }
        }
    }

    private func apply(_ setting: HotKeySetting, note: String?) {
        guard let actions else { cancelRecording(); return }
        // The settings service restores the previous shortcut if registration fails.
        let applied = actions.apply(setting)
        didSuspendHotKey = false
        if applied {
            hotKey = setting
            transition(to: .saved(note ?? "\(setting.label)로 바꿨습니다."))
        } else {
            NSSound.beep()
            transition(to: .unavailable("\(setting.label)는 다른 앱이 쓰고 있습니다."))
        }
    }

    private func cancelRecording() {
        guard didSuspendHotKey else { return }
        resumeHotKey()
        transition(to: .idle)
    }

    private func resumeHotKey() {
        didSuspendHotKey = false
        actions?.resume()
    }

    private func transition(to state: HotKeyRecorderState) {
        captureState = state
        updateAccessibilityValue()
        onStateChange?(state)
    }

    private func updateAccessibilityValue() {
        setAccessibilityValue(captureState.buttonLabel(for: hotKey).title)
    }
}

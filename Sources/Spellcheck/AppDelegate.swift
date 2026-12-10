import AppKit
import ApplicationServices
import Combine

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!
    private var statusLine: NSMenuItem!
    private var hotKey: HotKey?
    private var isWorking = false
    private let hud = HUD()
    private let settings = AppSettings.shared
    private var subscriptions: Set<AnyCancellable> = []

    static let maxLength = 8000
    /// How many recent corrections the menu bar menu lists.
    static let recentCount = 5
    private static let recentTag = 7

    // MARK: - Lifecycle

    func applicationDidFinishLaunching(_ notification: Notification) {
        Log.info("launched, provider=\(settings.provider.rawValue) model=\(settings.model)")
        installMainMenu()
        buildStatusMenu()
        hud.menuBarIconFrame = { [weak self] in self?.statusItem.button?.window?.frame }
        _ = Updates.shared
        setIcon(.idle)
        Corrector.warmUp()

        settings.registerHotKey = { [weak self] setting in self?.registerHotKey(setting) ?? false }
        settings.suspendHotKey = { [weak self] in self?.hotKey = nil }
        if !registerHotKey(settings.hotKey) {
            setStatus("단축키 \(settings.hotKey.label)를 등록하지 못했습니다. 설정에서 다른 단축키를 골라 주세요.")
        }
        settings.$hotKey
            .sink { [weak self] setting in self?.setStatus("글을 선택하고 \(setting.label)를 누르세요", log: false) }
            .store(in: &subscriptions)

        if settings.provider == .chatgpt {
            Task { await ChatGPTAccount.shared.loadModels() }
        }
        // First launch walks through permission, AI connection and a test run. After that,
        // opening the app shows its history, but starting at login stays in the menu bar.
        if !settings.onboardingDone {
            WindowController.shared.showOnboarding()
        } else if let missing = settings.missingSetup() {
            setStatus(missing)
            WindowController.shared.showSettings(.connection)
        } else if !AXIsProcessTrusted() {
            setStatus("손쉬운 사용 권한을 허용해 주세요.")
            WindowController.shared.showSettings(.general)
        } else if !Self.launchedAtLogin() {
            WindowController.shared.showHistory()
        }
    }

    /// Opening the app again (Finder, Spotlight, Launchpad, the Dock) brings up its main window.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        // `flag` also counts the menu bar item's own window, so ask the window controller.
        guard !WindowController.shared.hasOpenWindow else { return true }
        if settings.onboardingDone {
            WindowController.shared.showHistory()
        } else {
            WindowController.shared.showOnboarding()
        }
        return false
    }

    /// Whether macOS started the app as a login item rather than the user opening it.
    private static func launchedAtLogin() -> Bool {
        guard let event = NSAppleEventManager.shared().currentAppleEvent,
              event.eventID == kAEOpenApplication
        else { return false }
        return event.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
    }

    // MARK: - Menus

    /// Shown while one of the app's windows is open. Also gives the windows ⌘C/⌘V/⌘A/⌘W.
    private func installMainMenu() {
        let main = NSMenu()
        let name = appName

        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "\(name)에 관하여", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "설정…", action: #selector(openSettings), keyEquivalent: ",").target = self
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "\(name) 가리기", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        appMenu.addItem(withTitle: "기타 가리기", action: #selector(NSApplication.hideOtherApplications(_:)), keyEquivalent: "h")
            .keyEquivalentModifierMask = [.command, .option]
        appMenu.addItem(withTitle: "모두 보기", action: #selector(NSApplication.unhideAllApplications(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "\(name) 종료", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        main.addItem(appItem)

        let editItem = NSMenuItem()
        let editMenu = NSMenu(title: "편집")
        editMenu.addItem(withTitle: "실행 취소", action: Selector(("undo:")), keyEquivalent: "z")
        editMenu.addItem(withTitle: "실행 복귀", action: Selector(("redo:")), keyEquivalent: "Z")
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: "오려두기", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "복사하기", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "붙여넣기", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "모두 선택", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editMenu.addItem(withTitle: "찾기", action: #selector(NSResponder.performTextFinderAction(_:)), keyEquivalent: "f")
            .tag = NSTextFinder.Action.showFindInterface.rawValue
        editItem.submenu = editMenu
        main.addItem(editItem)

        let windowItem = NSMenuItem()
        let windowMenu = NSMenu(title: "윈도우")
        windowMenu.addItem(withTitle: "최소화", action: #selector(NSWindow.miniaturize(_:)), keyEquivalent: "m")
        windowMenu.addItem(withTitle: "닫기", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        windowMenu.addItem(.separator())
        windowMenu.addItem(withTitle: "변경 기록 열기", action: #selector(openHistory), keyEquivalent: "y").target = self
        windowItem.submenu = windowMenu
        main.addItem(windowItem)

        NSApp.mainMenu = main
        NSApp.windowsMenu = windowMenu
    }

    private func buildStatusMenu() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let menu = NSMenu()

        statusLine = NSMenuItem(title: "", action: nil, keyEquivalent: "")
        statusLine.isEnabled = false
        menu.addItem(statusLine)
        menu.addItem(.separator())
        // Recent corrections go here, refreshed each time the menu opens.
        menu.addItem(withTitle: "변경 기록 열기", action: #selector(openHistory), keyEquivalent: "y").target = self
        menu.addItem(withTitle: "설정…", action: #selector(openSettings), keyEquivalent: ",").target = self
        if Updates.shared.isAvailable {
            menu.addItem(withTitle: "업데이트 확인…", action: #selector(checkForUpdates), keyEquivalent: "").target = self
        }
        menu.addItem(.separator())
        menu.addItem(withTitle: "종료", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")

        menu.delegate = self
        statusItem.menu = menu
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        guard menu === statusItem.menu else { return }
        for item in menu.items where item.tag == Self.recentTag {
            menu.removeItem(item)
        }
        let recent = History.shared.entries.prefix(Self.recentCount)
        guard !recent.isEmpty else { return }

        // Right after the status line and its separator.
        var index = 2
        func insert(_ item: NSMenuItem) {
            item.tag = Self.recentTag
            menu.insertItem(item, at: index)
            index += 1
        }
        insert(.sectionHeader(title: "최근 고친 글"))
        for entry in recent {
            let item = NSMenuItem(title: Self.menuTitle(entry.corrected), action: #selector(openRecent(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = entry.id
            if #available(macOS 14.4, *) {
                item.subtitle = Diff.summary(entry.changes, limit: 1)
            } else {
                item.toolTip = Diff.summary(entry.changes, limit: 1)
            }
            insert(item)
        }
        insert(.separator())
    }

    /// The first line, short enough to keep the menu narrow.
    static func menuTitle(_ text: String, limit: Int = 28) -> String {
        let line = text.split(whereSeparator: \.isNewline).first.map(String.init) ?? text
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        return trimmed.count > limit ? String(trimmed.prefix(limit)) + "…" : trimmed
    }

    @objc private func openSettings() { WindowController.shared.showSettings() }
    @objc private func checkForUpdates() { Updates.shared.checkNow() }
    @objc private func openHistory() { WindowController.shared.showHistory() }
    @objc private func openRecent(_ sender: NSMenuItem) {
        WindowController.shared.showHistory(select: sender.representedObject as? History.Entry.ID)
    }

    private enum IconState { case idle, working, happy, error }
    private var iconTimer: Timer?
    private var iconFrame = 0
    /// Counts icon changes, so a delayed return to idle skips an icon set after it.
    private var iconChanges = 0

    private func setIcon(_ state: IconState) {
        iconTimer?.invalidate()
        iconTimer = nil
        iconChanges += 1
        guard let button = statusItem.button else { return }
        button.title = ""
        switch state {
        case .idle: button.image = MenuBarIcon.image()
        case .happy: button.image = MenuBarIcon.image(face: .happy, description: "고침")
        case .error: button.image = MenuBarIcon.image(alert: true, description: "오류")
        case .working:
            let frames = MenuBarIcon.workingFrames
            if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                button.image = frames[frames.count / 4]
                return
            }
            iconFrame = 0
            button.image = frames[0]
            let timer = Timer(timeInterval: MenuBarIcon.frameInterval, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.iconFrame = (self.iconFrame + 1) % frames.count
                    self.statusItem.button?.image = frames[self.iconFrame]
                }
            }
            // Common modes: keep moving while the menu is open.
            RunLoop.main.add(timer, forMode: .common)
            iconTimer = timer
        }
    }

    /// Shows a state for a moment, then goes back to idle unless something else came first.
    private func flashIcon(_ state: IconState, for seconds: TimeInterval) {
        setIcon(state)
        let change = iconChanges
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in
            guard let self, self.iconChanges == change else { return }
            self.setIcon(.idle)
        }
    }

    private func setStatus(_ text: String, log: Bool = true) {
        statusLine.title = text
        guard log else { return }
        // Error messages from the API can quote part of a key; keep it out of the log file.
        let redacted = text.replacingOccurrences(
            of: "sk-[A-Za-z0-9_\\-*.]+", with: "sk-…", options: .regularExpression
        )
        Log.info("status: \(redacted)")
    }

    // MARK: - Hotkey

    private func registerHotKey(_ setting: HotKeySetting) -> Bool {
        hotKey = nil // unregister the old one first
        hotKey = HotKey(keyCode: setting.keyCode, modifiers: setting.modifiers) { [weak self] in
            self?.hotKeyPressed()
        }
        return hotKey != nil
    }

    // MARK: - Correction

    private func hotKeyPressed() {
        let target = NSWorkspace.shared.frontmostApplication
        Log.info("hotkey pressed, app=\(target?.bundleIdentifier ?? "?") working=\(isWorking)")
        guard !isWorking else { return }
        guard AXIsProcessTrusted() else {
            fail("손쉬운 사용 권한이 없어 글을 복사할 수 없습니다.")
            WindowController.shared.showSettings(.general)
            return
        }
        if let missing = settings.missingSetup() {
            fail(missing)
            WindowController.shared.showSettings(.connection)
            return
        }

        isWorking = true
        setIcon(.working)
        Corrector.warmUp()
        Log.info("hud: \(hud.begin(settings.hudPlacement, app: target))")

        Task { @MainActor in
            defer { self.isWorking = false }
            let saved = Clipboard.snapshot()
            await Clipboard.waitForModifiersReleased()

            guard let selected = await Clipboard.copySelection(), !selected.isEmpty else {
                Clipboard.restore(saved)
                self.fail("선택한 글이 없습니다.")
                return
            }
            let copiedCount = Clipboard.changeCount
            guard selected.count <= Self.maxLength else {
                Clipboard.restore(saved, ifUnchangedSince: copiedCount)
                self.fail("글이 너무 깁니다. \(Self.maxLength)자 이하로 선택해 주세요.")
                return
            }

            // Keep the selection's leading and trailing whitespace as it was.
            let (leading, core, trailing) = Self.splitWhitespace(selected)
            guard !core.isEmpty else {
                Clipboard.restore(saved, ifUnchangedSince: copiedCount)
                self.finish("선택한 글이 공백뿐입니다.")
                return
            }

            let started = Date()
            do {
                let corrector = try await Corrector.current()
                let model = "\(self.settings.provider.rawValue)/\(corrector.modelName)"
                let corrected = try await corrector.correct(core)
                let result = leading + corrected.trimmingCharacters(in: .whitespacesAndNewlines) + trailing
                let elapsed = String(format: "%.1f", Date().timeIntervalSince(started))
                Log.info("corrected chars=\(selected.count) model=\(model) \(elapsed)s changed=\(result != selected)")

                if result == selected {
                    Clipboard.restore(saved, ifUnchangedSince: copiedCount)
                    self.finish("고칠 곳이 없었습니다 (\(elapsed)초)", badge: "고칠 곳이 없습니다")
                    return
                }
                History.shared.add(original: selected, corrected: result,
                                   app: target?.localizedName, bundleID: target?.bundleIdentifier)

                if NSWorkspace.shared.frontmostApplication?.processIdentifier != target?.processIdentifier {
                    // The user moved to another app while waiting: pasting there would
                    // overwrite something else. Leave the result on the clipboard instead.
                    Clipboard.put(result)
                    self.fail("다른 앱으로 옮겨서 붙여넣지 않았습니다. 고친 글은 클립보드에 있습니다.")
                } else {
                    let pastedCount = Clipboard.paste(result)
                    // Give the app time to read the pasteboard before restoring it.
                    try? await Task.sleep(nanoseconds: 600_000_000)
                    Clipboard.restore(saved, ifUnchangedSince: pastedCount)
                    let changes = Diff.changes(from: selected, to: result)
                    // The menu line may show the words; the log file must not.
                    self.finish("\(changes.count)곳 고쳤습니다 (\(elapsed)초): \(Diff.summary(changes))",
                                logAs: "\(changes.count)곳 고쳤습니다 (\(elapsed)초)", badge: "\(changes.count)곳 고쳤습니다")
                }
            } catch {
                Clipboard.restore(saved, ifUnchangedSince: copiedCount)
                self.fail(error.localizedDescription)
                // A lapsed sign-in or a missing setting is fixed in settings.
                if Self.needsSettings(error) { WindowController.shared.showSettings(.connection) }
            }
        }
    }

    /// Success: the dog smiles for a moment with a short line (`badge`), in the menu bar and
    /// next to the text. The details are in the menu and the history window.
    private func finish(_ message: String, logAs logMessage: String? = nil, badge: String? = nil) {
        setStatus(message, log: false)
        Log.info("status: \(logMessage ?? message)")
        if let badge {
            flashIcon(.happy, for: 1.5)
            hud.finish(badge)
        } else {
            setIcon(.idle)
            hud.hide()
        }
    }

    /// Failure: say why next to the text, since nothing changed in the document.
    private func fail(_ message: String) {
        setStatus(message)
        hud.fail(message, placement: settings.hudPlacement, app: NSWorkspace.shared.frontmostApplication)
        NSSound.beep()
        flashIcon(.error, for: 3)
    }

    static func needsSettings(_ error: Error) -> Bool {
        if error is ChatGPTError { return true }
        if case CorrectorError.notConfigured = error { return true }
        return false
    }

    static func splitWhitespace(_ text: String) -> (String, String, String) {
        let isSpace: (Character) -> Bool = { $0.isWhitespace }
        let leading = String(text.prefix(while: isSpace))
        let rest = text.dropFirst(leading.count)
        let trailingCount = rest.reversed().prefix(while: isSpace).count
        let core = String(rest.dropLast(trailingCount))
        let trailing = String(rest.suffix(trailingCount))
        return (leading, core, trailing)
    }
}

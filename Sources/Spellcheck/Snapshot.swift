import AppKit
import Carbon
import SwiftUI
import UniformTypeIdentifiers

/// `Spellcheck --snapshot <folder>` renders each window to PNG without running the app:
/// no menu bar icon, global hotkey, keychain or network. Used to check layouts.
@MainActor
enum Snapshot {
    static func write(to directory: URL) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        _ = NSApplication.shared

        let entries = sampleHistory()
        let paste = HotKeySetting(keyCode: kVK_ANSI_V, modifiers: cmdKey)
        let signedOut = ChatGPTAccount(preview: nil)
        let signedIn = ChatGPTAccount(preview: "you@example.com", models: [
            ChatGPTModel(slug: "gpt-6.2-sol", displayName: "GPT-6.2 Sol"),
            ChatGPTModel(slug: "gpt-6-luna", displayName: "GPT-6 Luna"),
        ])

        for theme in Theme.allCases {
            let size = SettingsLook.windowSize
            try render("settings-general", theme, size, in: directory) {
                SettingsPreview(settings: AppSettings(preview: .chatgpt), account: signedIn, pane: .general)
            }
            try render("settings-general-setup", theme, size, in: directory) {
                SettingsPreview(settings: AppSettings(preview: .openai), account: signedOut, pane: .general, trusted: false)
            }
            try render("settings-chatgpt", theme, size, in: directory) {
                SettingsPreview(settings: AppSettings(preview: .chatgpt), account: signedOut, pane: .connection)
            }
            try render("settings-chatgpt-connected", theme, size, in: directory) {
                SettingsPreview(settings: AppSettings(preview: .chatgpt), account: signedIn, pane: .connection)
            }
            try render("settings-openai", theme, size, in: directory) {
                SettingsPreview(settings: AppSettings(preview: .openai, keys: [.openai: "sk-preview-7K2M"]),
                                account: signedOut, pane: .connection)
            }
            try render("settings-anthropic", theme, size, in: directory) {
                SettingsPreview(settings: AppSettings(preview: .anthropic), account: signedOut, pane: .connection)
            }
            try render("settings-compatible", theme, size, in: directory) {
                SettingsPreview(settings: AppSettings(preview: .compatible, baseURL: "http://127.0.0.1:11434/v1",
                                                      models: ["compatible": "qwen3:8b"]),
                                account: signedOut, pane: .connection)
            }
            try render("settings-shortcut", theme, size, in: directory) {
                SettingsPreview(settings: AppSettings(preview: .chatgpt), account: signedIn, pane: .shortcut)
            }
            try render("settings-shortcut-rejected", theme, size, in: directory) {
                SettingsPreview(settings: AppSettings(preview: .chatgpt), account: signedIn, pane: .shortcut,
                                recorderState: .rejected(paste.copyPasteRejection))
            }
            try render("settings-history", theme, size, in: directory) {
                SettingsPreview(settings: AppSettings(preview: .chatgpt), account: signedIn, pane: .history,
                                historyCount: 6)
            }

            try render("onboarding-1-permission", theme, OnboardingView.contentSize, in: directory) {
                OnboardingView(settings: AppSettings(preview: .chatgpt), account: signedOut,
                               trusted: false, checksPermission: false)
            }
            try render("onboarding-2-connect", theme, OnboardingView.contentSize, in: directory) {
                OnboardingView(settings: AppSettings(preview: .chatgpt), account: signedOut,
                               step: .connect, trusted: true, checksPermission: false)
            }
            try render("onboarding-2-connected", theme, OnboardingView.contentSize, in: directory) {
                OnboardingView(settings: AppSettings(preview: .chatgpt), account: signedIn,
                               step: .connect, trusted: true, checksPermission: false)
            }
            try render("onboarding-2-other", theme, OnboardingView.contentSize, in: directory) {
                OnboardingView(settings: AppSettings(preview: .anthropic), account: signedOut,
                               step: .connect, trusted: true, checksPermission: false, showsOtherMethods: true)
            }
            try render("onboarding-3-try", theme, OnboardingView.contentSize, in: directory) {
                OnboardingView(settings: AppSettings(preview: .chatgpt), account: signedIn,
                               step: .tryIt, trusted: true, checksPermission: false)
            }

            try render("history", theme, HistoryView.contentSize, in: directory) {
                HistoryView(entries: entries, selection: .constant(entries.first?.id),
                            hotKeyLabel: "⇧⌘S", onDelete: { _ in })
            }
            try render("history-lines", theme, HistoryView.contentSize, in: directory) {
                HistoryView(entries: entries, selection: .constant(entries[1].id),
                            hotKeyLabel: "⇧⌘S", onDelete: { _ in })
            }
            try render("history-spacing", theme, HistoryView.contentSize, in: directory) {
                HistoryView(entries: entries, selection: .constant(entries[3].id),
                            hotKeyLabel: "⇧⌘S", onDelete: { _ in })
            }
            try render("history-empty", theme, HistoryView.contentSize, in: directory) {
                HistoryView(entries: [], selection: .constant(nil), hotKeyLabel: "⇧⌘S",
                            keepsHistory: false, onDelete: { _ in })
            }

            // The correction bubble, at a few moments of each mood. The app's bundle holds the
            // dog's pictures, so run this from build/오타댕.app to see it.
            let badges: [(String, HUDMood, String, TimeInterval)] = [
                ("hud-working-a", .working, "고치는 중…", 0.25),
                ("hud-working-b", .working, "고치는 중…", 0.8),
                ("hud-working-blink", .working, "고치는 중…", HUDMotion.cycle + 1.18),
                ("hud-happy", .happy, "3곳 고쳤습니다", 0.16),
                ("hud-worried", .worried, "다른 앱으로 옮겨서 붙여넣지 않았습니다. 고친 글은 클립보드에 있습니다.", 1),
            ]
            for (name, mood, text, time) in badges {
                try render(name, theme, NSSize(width: 380, height: 96), in: directory) {
                    HUDView(mood: mood, text: text, frozenTime: time)
                        .shadow(color: .black.opacity(theme == .dark ? 0.45 : 0.14), radius: 5, y: 1.5)
                }
            }
            try renderBadgeAnimation(theme, in: directory)

            // Whole windows, title bar and toolbar included, for the README.
            let label = HotKeySetting.default.label
            let history = NSHostingController(rootView: HistoryView(
                entries: entries, selection: .constant(entries.first?.id), hotKeyLabel: label, onDelete: { _ in }))
            history.sizingOptions = []
            let historyWindow = RenderWindow(contentViewController: history)
            historyWindow.styleMask = [.titled, .closable, .miniaturizable]
            historyWindow.title = "변경 기록"
            historyWindow.setContentSize(HistoryView.contentSize)
            WindowController.styleHistoryWindow(historyWindow)
            try renderWindow("window-history", theme, historyWindow, in: directory)

            for pane in [SettingsPane.general, .connection] {
                let navigator = SettingsNavigator(pane: pane)
                let settings = AppSettings(preview: .chatgpt)
                let controller = SettingsWindowController(
                    navigator: navigator,
                    sidebar: SettingsSidebar(navigator: navigator, ready: true),
                    detail: SettingsDetail(settings: settings, account: signedIn, navigator: navigator, trusted: true,
                                           checksForUpdates: .constant(true), checkForUpdates: {}),
                    makeWindow: { RenderWindow(contentViewController: $0) })
                try withExtendedLifetime(controller) {
                    try renderWindow("window-settings-\(pane.rawValue)", theme, controller.window, in: directory)
                }
            }
        }
    }

    /// Renders `window` as it looks on screen: title bar, toolbar, rounded corners and shadow,
    /// on a transparent margin.
    static func renderWindow(_ name: String, _ theme: Theme, _ window: NSWindow, in directory: URL) throws {
        let fileName = "\(name)-\(theme.rawValue).png"
        try autoreleasepool {
            window.appearance = NSAppearance(named: theme.appearance)
            guard let frame = window.contentView?.superview else { throw RenderError(fileName: fileName) }
            // Draw it as the front window: on screen, far from every display, and key. Only then
            // does the sidebar list move its first row up to the title bar and show its
            // selection in the accent color. The run loop has to turn a few times for that.
            window.setFrameOrigin(NSPoint(x: -20_000, y: -20_000))
            window.orderFront(nil)
            defer { window.orderOut(nil) }
            window.becomeKey()
            window.becomeMain()
            // The app's windows open without the cursor in a text field.
            if window.firstResponder is NSText { window.makeFirstResponder(nil) }
            for _ in 0..<5 {
                frame.layoutSubtreeIfNeeded()
                RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
            }
            guard let shot = frame.bitmapImageRepForCachingDisplay(in: frame.bounds) else {
                throw RenderError(fileName: fileName)
            }
            frame.cacheDisplay(in: frame.bounds, to: shot)

            let size = frame.bounds.size
            let margin: CGFloat = 40
            let radius: CGFloat = 16
            let canvas = NSSize(width: size.width + margin * 2, height: size.height + margin * 2)
            guard let output = NSBitmapImageRep(
                bitmapDataPlanes: nil,
                pixelsWide: Int(canvas.width * RenderWindow.scale),
                pixelsHigh: Int(canvas.height * RenderWindow.scale),
                bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
            ) else { throw RenderError(fileName: fileName) }
            output.size = canvas

            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: output)
            let rect = NSRect(x: margin, y: margin, width: size.width, height: size.height)
            let outline = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)

            NSGraphicsContext.saveGraphicsState()
            let shadow = NSShadow()
            shadow.shadowColor = .black.withAlphaComponent(theme == .light ? 0.25 : 0.55)
            shadow.shadowBlurRadius = 24
            shadow.shadowOffset = NSSize(width: 0, height: -8)
            shadow.set()
            NSColor.black.setFill()
            outline.fill()
            NSGraphicsContext.restoreGraphicsState()

            NSGraphicsContext.saveGraphicsState()
            outline.addClip()
            shot.draw(in: rect)
            NSGraphicsContext.restoreGraphicsState()

            // The thin edge macOS draws around windows: dark outside, and a light inner line in dark mode.
            NSColor.black.withAlphaComponent(theme == .light ? 0.15 : 0.7).setStroke()
            outline.lineWidth = 1
            outline.stroke()
            if theme == .dark {
                let inner = NSBezierPath(roundedRect: rect.insetBy(dx: 1, dy: 1), xRadius: radius - 1, yRadius: radius - 1)
                NSColor.white.withAlphaComponent(0.15).setStroke()
                inner.lineWidth = 1
                inner.stroke()
            }
            NSGraphicsContext.restoreGraphicsState()

            guard let png = output.representation(using: .png, properties: [:]) else {
                throw RenderError(fileName: fileName)
            }
            try png.write(to: directory.appendingPathComponent(fileName), options: .atomic)
        }
    }

    /// `hud-<theme>.gif` for the README: a line of text being corrected, with the bubble under
    /// it pointing at the text, scribbling twice and then smiling.
    static func renderBadgeAnimation(_ theme: Theme, in directory: URL) throws {
        let fileName = "hud-\(theme.rawValue).gif"
        let dark = theme == .dark
        func scene(_ mood: HUDMood, _ line: String, _ badge: String, _ time: TimeInterval) -> CGImage? {
            let view = VStack(alignment: .leading, spacing: HUDLayout.gap) {
                Text(line)
                    .font(.system(size: 14))
                    .foregroundStyle(dark ? Color.white : Color.black)
                    .padding(.horizontal, 1)
                    .background(mood == .working ? Color.accentColor.opacity(0.28) : Color.clear)
                HUDView(mood: mood, text: badge, frozenTime: time, tail: HUDTail())
                    // The panel's window shadow, which an image of the view alone doesn't have.
                    .shadow(color: .black.opacity(dark ? 0.45 : 0.14), radius: 5, y: 1.5)
                    .offset(x: HUDLayout.textAim - HUDTail.inset)
            }
            .frame(width: 260, height: 82, alignment: .topLeading)
            .padding(.leading, 20)
            .padding(.top, 18)
            .background(dark ? Color(white: 0.12) : Color.white)
            .environment(\.colorScheme, theme.colorScheme)
            let renderer = ImageRenderer(content: view)
            renderer.scale = RenderWindow.scale
            return renderer.cgImage
        }

        let fps = 25.0
        var frames: [CGImage?] = []
        for i in 0..<Int(HUDMotion.cycle * 2 * fps) {
            frames.append(scene(.working, "이거 외않되? 어의없네.", "고치는 중…", Double(i) / fps))
        }
        for i in 0..<Int(1.6 * fps) {
            frames.append(scene(.happy, "이거 왜 안 돼? 어이없네.", "2곳 고쳤습니다", Double(i) / fps))
        }
        let url = directory.appendingPathComponent(fileName)
        guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.gif.identifier as CFString,
                                                                frames.count, nil)
        else { throw RenderError(fileName: fileName) }
        CGImageDestinationSetProperties(destination, [
            kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0],
        ] as CFDictionary)
        for frame in frames {
            guard let frame else { throw RenderError(fileName: fileName) }
            CGImageDestinationAddImage(destination, frame, [
                kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: 1 / fps],
            ] as CFDictionary)
        }
        guard CGImageDestinationFinalize(destination) else { throw RenderError(fileName: fileName) }
    }

    enum Theme: String, CaseIterable {
        case light, dark

        var appearance: NSAppearance.Name { self == .light ? .aqua : .darkAqua }
        var colorScheme: ColorScheme { self == .light ? .light : .dark }
    }

    /// SwiftUI's nested AppKit views use the host window's backing scale. This window
    /// is never ordered on screen, so they can draw at Retina scale in the bitmap.
    private final class RenderWindow: NSWindow {
        static let scale: CGFloat = 2
        override var backingScaleFactor: CGFloat { Self.scale }
        // Draw controls (switches, segmented controls) the way they look in the front window.
        override var isKeyWindow: Bool { true }
        override var isMainWindow: Bool { true }
    }

    static func render<Content: View>(
        _ name: String, _ theme: Theme, _ size: NSSize, in directory: URL,
        @ViewBuilder content: () -> Content
    ) throws {
        let fileName = "\(name)-\(theme.rawValue).png"
        try autoreleasepool {
            let bounds = NSRect(origin: .zero, size: size)
            let appearance = NSAppearance(named: theme.appearance)
            let view = NSHostingView(rootView: content()
                .frame(width: size.width, height: size.height)
                .background(Color(nsColor: .windowBackgroundColor))
                .environment(\.colorScheme, theme.colorScheme)
                .environment(\.displayScale, RenderWindow.scale)
                .environment(\.controlActiveState, .key))
            view.sizingOptions = []
            view.appearance = appearance
            view.frame = bounds

            let window = RenderWindow(contentRect: bounds, styleMask: .borderless, backing: .buffered, defer: true)
            window.appearance = appearance
            window.contentView = view
            defer { window.contentView = nil }
            view.layoutSubtreeIfNeeded()

            guard let bitmap = NSBitmapImageRep(
                bitmapDataPlanes: nil,
                pixelsWide: Int(size.width * RenderWindow.scale),
                pixelsHigh: Int(size.height * RenderWindow.scale),
                bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
            ) else { throw RenderError(fileName: fileName) }
            bitmap.size = size
            view.cacheDisplay(in: view.bounds, to: bitmap)
            guard let png = bitmap.representation(using: .png, properties: [:]) else {
                throw RenderError(fileName: fileName)
            }
            try png.write(to: directory.appendingPathComponent(fileName), options: .atomic)
        }
    }

    private struct RenderError: LocalizedError {
        let fileName: String
        var errorDescription: String? { "\(fileName) 이미지 렌더링에 실패했습니다." }
    }

    static func sampleHistory() -> [History.Entry] {
        let now = Date()
        let samples: [(TimeInterval, String, String, String, String)] = [
            (120, "Slack", "com.tinyspeck.slackmacgap",
             "외않되, 외승모, 궂이",
             "왜 안 돼, 외숙모, 굳이"),
            (600, "메모", "com.apple.Notes",
             "내일 회의자료를 확인해 주세요.\n수정할 부분이 있으면 회의전에 알려주시면 됩니다.",
             "내일 회의 자료를 확인해 주세요.\n수정할 부분이 있으면 회의 전에 알려 주시면 됩니다."),
            (960, "메시지", "com.apple.MobileSMS",
             "잠깐 통화해도 될가요?",
             "잠깐 통화해도 될까요?"),
            (7_200, "Mail", "com.apple.mail",
             "안녕하세요저는김하늘입니다.잘부탁드립니다",
             "안녕하세요 저는 김하늘입니다. 잘 부탁드립니다"),
            (86_400, "텍스트 편집기", "com.apple.TextEdit",
             "이번주 작업 목록을 정리했습니다.",
             "이번 주 작업 목록을 정리했습니다."),
            (172_800, "Safari", "com.apple.Safari",
             "다음주 쯤 다시 확인해 볼께요.",
             "다음 주쯤 다시 확인해 볼게요."),
        ]
        return samples.map { age, app, bundleID, original, corrected in
            History.Entry(id: UUID(), date: now.addingTimeInterval(-age), original: original,
                          corrected: corrected, app: app, bundleID: bundleID)
        }
    }
}

import AppKit
import ApplicationServices
import Combine
import SwiftUI

/// Opens the onboarding, settings and history windows.
///
/// The app lives in the menu bar. While one of its windows is open it also shows in the Dock
/// and the app switcher, so the window is easy to get back to; closing the last window puts
/// it back in the menu bar only.
@MainActor
final class WindowController {
    static let shared = WindowController()

    private var onboardingWindow: NSWindow?
    private var settingsWindow: NSWindow?
    private var settingsController: SettingsWindowController?
    private var historyWindow: NSWindow?

    private var windows: [NSWindow] {
        [onboardingWindow, settingsWindow, historyWindow].compactMap { $0 }
    }

    /// Whether any of the app's windows is on screen or in the Dock.
    var hasOpenWindow: Bool {
        windows.contains { $0.isVisible || $0.isMiniaturized }
    }

    func showOnboarding() {
        if onboardingWindow == nil {
            let window = makeWindow(title: "\(appName) 시작하기", size: OnboardingView.contentSize) {
                OnboardingView(
                    settings: .shared,
                    account: .shared,
                    trusted: AXIsProcessTrusted(),
                    openAccessibility: Accessibility.openSettings,
                    finish: { [weak self] in self?.onboardingWindow?.close() }
                )
            }
            window.styleMask.insert(.fullSizeContentView)
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            onboardingWindow = window
        }
        present(onboardingWindow)
    }

    /// Opens settings, on `pane` when given, otherwise on the page last shown.
    func showSettings(_ pane: SettingsPane? = nil) {
        if let pane { SettingsNavigator.shared.go(pane) }
        var opening = false
        if settingsWindow == nil {
            let controller = SettingsWindowController()
            prepare(controller.window)
            settingsController = controller
            settingsWindow = controller.window
            opening = true
        }
        present(settingsWindow)
        // Don't start with the cursor in the search field.
        if opening, let window = settingsWindow {
            DispatchQueue.main.async { window.makeFirstResponder(nil) }
        }
    }

    /// Opens the history window, showing `entry` when given.
    func showHistory(select entry: History.Entry.ID? = nil) {
        if let entry { HistoryNavigator.shared.selection = entry }
        if historyWindow == nil {
            let window = makeWindow(title: "변경 기록", size: HistoryView.contentSize) { LiveHistoryView() }
            Self.styleHistoryWindow(window)
            window.center()
            historyWindow = window
        }
        present(historyWindow)
    }

    /// Makes `window` resizable and gives it the history window's title bar. Snapshots use it too.
    static func styleHistoryWindow(_ window: NSWindow) {
        window.styleMask.insert(.resizable)
        window.contentMinSize = HistoryView.minimumSize
        // An empty unified toolbar gives the window the standard tall title bar and
        // rounder corners; the sidebar and page run up under it. The title stays for the
        // Window menu and Mission Control, and the title bar is see-through so the page is
        // one surface with nothing above it to line up against.
        window.styleMask.insert(.fullSizeContentView)
        window.toolbar = NSToolbar(identifier: "history")
        window.toolbarStyle = .unified
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.titlebarSeparatorStyle = .none
    }

    private func makeWindow<Content: View>(
        title: String, size: NSSize, @ViewBuilder content: () -> Content
    ) -> NSWindow {
        let controller = NSHostingController(rootView: content())
        controller.sizingOptions = []
        let window = NSWindow(contentViewController: controller)
        window.title = title
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.setContentSize(size)
        window.center()
        prepare(window)
        return window
    }

    private func prepare(_ window: NSWindow) {
        window.isReleasedWhenClosed = false
        NotificationCenter.default.addObserver(
            forName: NSWindow.willCloseNotification, object: window, queue: .main
        ) { [weak self] note in
            guard let closing = note.object as? NSWindow else { return }
            MainActor.assumeIsolated { self?.windowWillClose(closing) }
        }
    }

    private func present(_ window: NSWindow?) {
        if NSApp.activationPolicy() != .regular {
            NSApp.setActivationPolicy(.regular)
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    private func windowWillClose(_ closing: NSWindow) {
        // The closing window still counts as visible here.
        let others = windows.filter { $0 !== closing && ($0.isVisible || $0.isMiniaturized) }
        guard others.isEmpty else { return }
        NSApp.setActivationPolicy(.accessory)
    }
}

/// The settings window: a white sidebar and the page beside it, with back and forward and the
/// page's title in the toolbar at the page's left edge, as in Finder.
@MainActor
final class SettingsWindowController: NSObject, NSToolbarDelegate {
    let window: NSWindow
    private let navigator: SettingsNavigator
    private var arrows: NSToolbarItemGroup?
    private var subscription: AnyCancellable?

    private static let arrowsItem = NSToolbarItem.Identifier("settings.arrows")

    /// The app's settings window.
    override convenience init() {
        self.init(navigator: .shared, sidebar: LiveSettingsSidebar(), detail: LiveSettingsDetail())
    }

    /// A settings window holding `sidebar` and `detail`. Snapshots pass previews and their own window.
    init<Sidebar: View, Detail: View>(
        navigator: SettingsNavigator, sidebar sidebarView: Sidebar, detail detailView: Detail,
        makeWindow: @MainActor (NSViewController) -> NSWindow = { NSWindow(contentViewController: $0) }
    ) {
        self.navigator = navigator
        let split = NSSplitViewController()
        split.splitView = SeamlessSplitView()
        split.splitView.isVertical = true

        let sidebar = NSSplitViewItem(sidebarWithViewController: Self.host(sidebarView))
        sidebar.canCollapse = false
        sidebar.minimumThickness = SettingsLook.sidebarWidth
        sidebar.maximumThickness = SettingsLook.sidebarWidth
        sidebar.titlebarSeparatorStyle = .none
        let page = NSSplitViewItem(viewController: Self.host(detailView))
        page.titlebarSeparatorStyle = .none
        split.addSplitViewItem(sidebar)
        split.addSplitViewItem(page)

        window = makeWindow(split)
        super.init()

        window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
        window.titlebarAppearsTransparent = true
        window.titlebarSeparatorStyle = .none
        window.toolbarStyle = .unified
        let toolbar = NSToolbar(identifier: "settings")
        toolbar.delegate = self
        toolbar.displayMode = .iconOnly
        toolbar.allowsUserCustomization = false
        window.toolbar = toolbar
        window.setContentSize(SettingsLook.windowSize)
        window.contentMinSize = SettingsLook.minimumSize
        window.center()

        subscription = navigator.$pane.sink { [weak self] pane in
            MainActor.assumeIsolated { self?.show(pane) }
        }
    }

    private static func host<Content: View>(_ view: Content) -> NSViewController {
        let controller = NSHostingController(rootView: view)
        controller.sizingOptions = []
        return controller
    }

    /// The window title is the page's title; macOS draws it after the navigation buttons.
    private func show(_ pane: SettingsPane) {
        window.title = pane.title
        guard let arrows, arrows.subitems.count == 2 else { return }
        arrows.subitems[0].isEnabled = navigator.canGoBack
        arrows.subitems[1].isEnabled = navigator.canGoForward
    }

    @objc private func navigate(_ sender: NSToolbarItemGroup) {
        if sender.selectedIndex == 0 { navigator.goBack() } else { navigator.goForward() }
    }

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [.sidebarTrackingSeparator, Self.arrowsItem, .flexibleSpace]
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarDefaultItemIdentifiers(toolbar)
    }

    func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier identifier: NSToolbarItem.Identifier,
                 willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
        guard identifier == Self.arrowsItem else { return nil }
        // One capsule holding both arrows, as in Finder.
        let group = NSToolbarItemGroup(
            itemIdentifier: identifier,
            images: [NSImage(systemSymbolName: "chevron.left", accessibilityDescription: "뒤로")!,
                     NSImage(systemSymbolName: "chevron.right", accessibilityDescription: "앞으로")!],
            selectionMode: .momentary, labels: ["뒤로", "앞으로"], target: self, action: #selector(navigate(_:)))
        group.label = "탐색"
        group.isNavigational = true
        group.autovalidates = false
        group.subitems.forEach { $0.autovalidates = false }
        arrows = group
        show(navigator.pane)
        return group
    }
}

/// A split view without a visible line between the sidebar and the page.
private final class SeamlessSplitView: NSSplitView {
    override var dividerThickness: CGFloat { 0 }
    override var dividerColor: NSColor { .clear }
}

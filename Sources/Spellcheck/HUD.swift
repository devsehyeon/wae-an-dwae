import AppKit

/// A small floating label next to the mouse pointer that shows what the app is doing.
/// It never takes focus, so the target app keeps its selection.
final class HUD {
    enum Style { case working, success, failure }

    private let panel: NSPanel
    private let label = NSTextField(wrappingLabelWithString: "")
    private let spinner = NSProgressIndicator()
    private let icon = NSImageView()
    private var hideWork: DispatchWorkItem?

    init() {
        panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 200, height: 36),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: true
        )
        panel.level = .statusBar
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.hidesOnDeactivate = false

        let background = NSVisualEffectView()
        background.material = .hudWindow
        background.blendingMode = .behindWindow
        background.state = .active
        background.wantsLayer = true
        background.layer?.cornerRadius = 10
        background.layer?.masksToBounds = true

        spinner.style = .spinning
        spinner.controlSize = .small
        icon.symbolConfiguration = .init(pointSize: 14, weight: .semibold)
        label.font = .systemFont(ofSize: 13, weight: .medium)
        label.maximumNumberOfLines = 3
        label.lineBreakMode = .byTruncatingTail
        label.preferredMaxLayoutWidth = 420

        let stack = NSStackView(views: [spinner, icon, label])
        stack.orientation = .horizontal
        stack.spacing = 8
        stack.edgeInsets = NSEdgeInsets(top: 8, left: 12, bottom: 8, right: 14)
        stack.translatesAutoresizingMaskIntoConstraints = false

        background.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: background.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: background.trailingAnchor),
            stack.topAnchor.constraint(equalTo: background.topAnchor),
            stack.bottomAnchor.constraint(equalTo: background.bottomAnchor),
            label.widthAnchor.constraint(lessThanOrEqualToConstant: 420),
        ])
        panel.contentView = background
    }

    func show(_ text: String, style: Style) {
        hideWork?.cancel()
        label.stringValue = text

        switch style {
        case .working:
            spinner.isHidden = false
            spinner.startAnimation(nil)
            icon.isHidden = true
        case .success, .failure:
            spinner.stopAnimation(nil)
            spinner.isHidden = true
            icon.isHidden = false
            let symbol = style == .success ? "checkmark.circle.fill" : "exclamationmark.triangle.fill"
            icon.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
            icon.contentTintColor = style == .success ? .systemGreen : .systemOrange
        }

        // Size to fit, then place just below and right of the pointer, kept on screen.
        panel.contentView?.layoutSubtreeIfNeeded()
        let size = panel.contentView?.fittingSize ?? NSSize(width: 200, height: 36)
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main
        var origin = NSPoint(x: mouse.x + 14, y: mouse.y - size.height - 14)
        if let visible = screen?.visibleFrame {
            origin.x = min(max(origin.x, visible.minX + 8), visible.maxX - size.width - 8)
            origin.y = min(max(origin.y, visible.minY + 8), visible.maxY - size.height - 8)
        }
        // Keep the panel where it first appeared while one correction is in progress.
        if style == .working || !panel.isVisible {
            panel.setFrame(NSRect(origin: origin, size: size), display: true)
        } else {
            var frame = panel.frame
            frame.size = size
            panel.setFrame(frame, display: true)
        }
        panel.alphaValue = 1
        panel.orderFrontRegardless()

        if style != .working {
            // Long enough to read what changed.
            let delay: TimeInterval = style == .success ? 3.0 : 3.5
            let work = DispatchWorkItem { [weak self] in self?.hide() }
            hideWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
        }
    }

    func hide() {
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.2
            panel.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            self?.panel.orderOut(nil)
        })
    }
}

import AppKit
import ApplicationServices

/// Asks the focused app, through the Accessibility API, where the selected text is on screen,
/// so the correction badge can sit right under it. Native text views and web pages answer;
/// some apps don't, and then the caller falls back to the pointer. Uses the permission the app
/// already has for copying and pasting.
enum TextLocator {
    enum Found: Equatable {
        /// The selected text (or the caret's line).
        case selection(NSRect)
        /// The focused text field, when the app won't say where in it the selection is.
        case field(NSRect)
    }

    /// Fields taller than this are documents: their frame says little about where the text is.
    static let largestField: CGFloat = 160
    /// Each question to another app waits at most this long, so a busy app can't hold up the badge.
    private static let timeout: Float = 0.15
    private static var askedForTree = Set<pid_t>()

    /// Screen rectangles are in AppKit coordinates (origin at the bottom left of the main screen).
    static func locate(in app: NSRunningApplication?) -> Found? {
        if let pid = app?.processIdentifier, askedForTree.insert(pid).inserted {
            // Electron apps (Slack, Discord, VS Code…) build their accessibility tree only when
            // asked. Other apps ignore the attribute. The first press may still find nothing.
            let element = AXUIElementCreateApplication(pid)
            AXUIElementSetMessagingTimeout(element, timeout)
            AXUIElementSetAttributeValue(element, "AXManualAccessibility" as CFString, kCFBooleanTrue)
        }
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, timeout)
        guard let focused = element(system, kAXFocusedUIElementAttribute) else { return nil }
        AXUIElementSetMessagingTimeout(focused, timeout)

        if let rect = selectionBounds(focused) { return .selection(rect) }
        if let rect = frame(of: focused), rect.height <= largestField { return .field(rect) }
        return nil
    }

    // MARK: - Accessibility queries

    private static func selectionBounds(_ element: AXUIElement) -> NSRect? {
        // Text views and fields: a character range.
        if let range = value(element, kAXSelectedTextRangeAttribute),
           let bounds = parameterized(element, kAXBoundsForRangeParameterizedAttribute, range),
           let rect = screenRect(bounds) {
            return rect
        }
        // Web pages in Safari and Chromium: text markers instead of ranges.
        if let range = value(element, "AXSelectedTextMarkerRange"),
           let bounds = parameterized(element, "AXBoundsForTextMarkerRange", range),
           let rect = screenRect(bounds) {
            return rect
        }
        return nil
    }

    private static func frame(of element: AXUIElement) -> NSRect? {
        guard let position = value(element, kAXPositionAttribute),
              let size = value(element, kAXSizeAttribute),
              CFGetTypeID(position) == AXValueGetTypeID(), CFGetTypeID(size) == AXValueGetTypeID()
        else { return nil }
        var origin = CGPoint.zero, extent = CGSize.zero
        guard AXValueGetValue(position as! AXValue, .cgPoint, &origin),
              AXValueGetValue(size as! AXValue, .cgSize, &extent)
        else { return nil }
        return convert(CGRect(origin: origin, size: extent))
    }

    private static func element(_ element: AXUIElement, _ attribute: String) -> AXUIElement? {
        guard let value = value(element, attribute), CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return (value as! AXUIElement)
    }

    private static func value(_ element: AXUIElement, _ attribute: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else { return nil }
        return value
    }

    private static func parameterized(_ element: AXUIElement, _ attribute: String, _ parameter: CFTypeRef) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyParameterizedAttributeValue(element, attribute as CFString, parameter, &value) == .success
        else { return nil }
        return value
    }

    private static func screenRect(_ value: CFTypeRef) -> NSRect? {
        guard CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        var rect = CGRect.zero
        guard AXValueGetValue(value as! AXValue, .cgRect, &rect) else { return nil }
        return convert(rect)
    }

    /// Accessibility rectangles start at the top left of the main screen and grow downward.
    /// Some apps answer with an empty or made-up rectangle; those are dropped.
    static func convert(_ rect: CGRect, screens: [NSRect] = NSScreen.screens.map(\.frame)) -> NSRect? {
        guard let main = screens.first, rect.height >= 4, rect.height < 4000, rect.width >= 0,
              rect.origin != .zero || rect.width > 0
        else { return nil }
        let flipped = NSRect(x: rect.minX, y: main.maxY - rect.maxY, width: rect.width, height: rect.height)
        let probe = NSPoint(x: flipped.minX + 1, y: flipped.midY)
        return screens.contains { $0.insetBy(dx: -1, dy: -1).contains(probe) } ? flipped : nil
    }
}

import AppKit
import Carbon

/// Copies the selection out of the frontmost app and pastes text back into it,
/// by sending cmd+c / cmd+v. Needs the Accessibility permission.
enum Clipboard {
    private static var pasteboard: NSPasteboard { .general }

    typealias Snapshot = [[NSPasteboard.PasteboardType: Data]]

    static func snapshot() -> Snapshot {
        (pasteboard.pasteboardItems ?? []).map { item in
            var entry: [NSPasteboard.PasteboardType: Data] = [:]
            for type in item.types {
                if let data = item.data(forType: type) { entry[type] = data }
            }
            return entry
        }
    }

    static func restore(_ snapshot: Snapshot) {
        pasteboard.clearContents()
        guard !snapshot.isEmpty else { return }
        let items: [NSPasteboardItem] = snapshot.map { entry in
            let item = NSPasteboardItem()
            for (type, data) in entry { item.setData(data, forType: type) }
            return item
        }
        pasteboard.writeObjects(items)
    }

    /// Waits until ctrl, option, cmd and shift are released (at most `timeout` seconds),
    /// so the synthetic cmd+c isn't mixed with keys the user is still holding.
    static func waitForModifiersReleased(timeout: TimeInterval = 1.0) async {
        let held: CGEventFlags = [.maskCommand, .maskAlternate, .maskControl, .maskShift]
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            let flags = CGEventSource.flagsState(.combinedSessionState)
            if flags.intersection(held).isEmpty { return }
            try? await Task.sleep(nanoseconds: 20_000_000)
        }
    }

    /// Sends cmd+c and returns the copied text, or nil if nothing was copied.
    static func copySelection(timeout: TimeInterval = 0.6) async -> String? {
        let before = pasteboard.changeCount
        postCommandKey(CGKeyCode(kVK_ANSI_C))
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            try? await Task.sleep(nanoseconds: 20_000_000)
            if pasteboard.changeCount != before {
                return pasteboard.string(forType: .string)
            }
        }
        return nil
    }

    /// Puts `text` on the pasteboard and returns the pasteboard's change count after that.
    @discardableResult
    static func put(_ text: String) -> Int {
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
        return pasteboard.changeCount
    }

    /// Puts `text` on the pasteboard, sends cmd+v and returns the change count it set.
    static func paste(_ text: String) -> Int {
        let count = put(text)
        postCommandKey(CGKeyCode(kVK_ANSI_V))
        return count
    }

    /// Restores `snapshot` only if nobody copied anything since `expectedChangeCount`,
    /// so a copy the user made meanwhile isn't overwritten.
    static func restore(_ snapshot: Snapshot, ifUnchangedSince expectedChangeCount: Int) {
        guard pasteboard.changeCount == expectedChangeCount else {
            Log.info("clipboard changed meanwhile; not restoring")
            return
        }
        restore(snapshot)
    }

    static var changeCount: Int { pasteboard.changeCount }

    private static func postCommandKey(_ key: CGKeyCode) {
        let source = CGEventSource(stateID: .hidSystemState)
        let down = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: true)
        let up = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: false)
        down?.flags = .maskCommand
        up?.flags = .maskCommand
        down?.post(tap: .cghidEventTap)
        up?.post(tap: .cghidEventTap)
    }
}

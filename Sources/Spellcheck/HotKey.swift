import Carbon

/// A system-wide hotkey registered with Carbon. Fires when the key is released,
/// so the user has usually let go of the modifiers by then.
final class HotKey {
    private var hotKeyRef: EventHotKeyRef?
    private var handlerRef: EventHandlerRef?
    private let onRelease: () -> Void

    /// - Parameters:
    ///   - keyCode: a virtual key code such as `kVK_ANSI_S`.
    ///   - modifiers: Carbon modifier mask such as `cmdKey | optionKey | controlKey`.
    init?(keyCode: Int, modifiers: Int, onRelease: @escaping () -> Void) {
        self.onRelease = onRelease

        var spec = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyReleased)
        )
        let selfPtr = Unmanaged.passUnretained(self).toOpaque()
        let installStatus = InstallEventHandler(
            GetApplicationEventTarget(),
            { _, _, userData in
                guard let userData else { return OSStatus(eventNotHandledErr) }
                let hotKey = Unmanaged<HotKey>.fromOpaque(userData).takeUnretainedValue()
                DispatchQueue.main.async { hotKey.onRelease() }
                return noErr
            },
            1, &spec, selfPtr, &handlerRef
        )
        guard installStatus == noErr else {
            Log.info("InstallEventHandler failed: \(installStatus)")
            return nil
        }

        let id = EventHotKeyID(signature: OSType(0x5350_4C43), id: 1) // "SPLC"
        let registerStatus = RegisterEventHotKey(
            UInt32(keyCode), UInt32(modifiers), id,
            GetApplicationEventTarget(), 0, &hotKeyRef
        )
        guard registerStatus == noErr else {
            Log.info("RegisterEventHotKey failed: \(registerStatus) (another app may use this key)")
            if let handlerRef { RemoveEventHandler(handlerRef) }
            handlerRef = nil // deinit runs after a failed init; don't remove it twice
            return nil
        }
    }

    deinit {
        if let hotKeyRef { UnregisterEventHotKey(hotKeyRef) }
        if let handlerRef { RemoveEventHandler(handlerRef) }
    }
}

import AppKit

/// The menu bar icon: the mascot's head in its own line art, as a template image.
/// The faces are drawn by scripts/make-menubar-icon.swift into Resources/MenuBar (25 x 16 pt);
/// this adds the head tilt while correcting and the exclamation mark on errors.
enum MenuBarIcon {
    enum Face { case plain, happy }

    /// A little larger than the faces, so the head can tilt without being cut off.
    static let size = NSSize(width: 27, height: 20)

    /// Correcting: the head tilts from side to side, about once a second.
    static let workingFrames: [NSImage] = (0..<24).map { index in
        image(tilt: 7 * sin(CGFloat(index) / 24 * 2 * .pi), description: "교정 중")
    }
    static let frameInterval: TimeInterval = 1.2 / 24

    private static let plain = Bundle.main.image(forResource: "menubar-face")
    private static let happy = Bundle.main.image(forResource: "menubar-face-happy")

    static func image(face: Face = .plain, tilt: CGFloat = 0, alert: Bool = false,
                      description: String? = nil) -> NSImage {
        let label = [appName, description].compactMap { $0 }.joined(separator: ": ")
        // Outside the app bundle (swift run) the faces are missing.
        guard let base = face == .happy ? happy ?? plain : plain else {
            return NSImage(systemSymbolName: "dog", accessibilityDescription: label) ?? NSImage()
        }
        let image = NSImage(size: size, flipped: false) { bounds in
            NSGraphicsContext.saveGraphicsState()
            if alert {
                // Leave room for the exclamation mark at the top right, with a gap around it.
                let clip = NSBezierPath(rect: bounds)
                clip.append(NSBezierPath(roundedRect: NSRect(x: 21.6, y: 5, width: 6, height: 14.5),
                                         xRadius: 2.4, yRadius: 2.4))
                clip.windingRule = .evenOdd
                clip.addClip()
            }
            if tilt != 0 {
                let transform = NSAffineTransform()
                transform.translateX(by: bounds.midX, yBy: bounds.midY)
                transform.rotate(byDegrees: tilt)
                transform.translateX(by: -bounds.midX, yBy: -bounds.midY)
                transform.concat()
            }
            base.draw(in: NSRect(x: (bounds.width - base.size.width) / 2, y: (bounds.height - base.size.height) / 2,
                                 width: base.size.width, height: base.size.height))
            NSGraphicsContext.restoreGraphicsState()
            if alert {
                NSColor.black.setFill()
                NSBezierPath(roundedRect: NSRect(x: 23.75, y: 10.2, width: 1.7, height: 7.2), xRadius: 0.85, yRadius: 0.85).fill()
                NSBezierPath(ovalIn: NSRect(x: 23.7, y: 6.7, width: 1.8, height: 1.8)).fill()
            }
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = label
        return image
    }
}

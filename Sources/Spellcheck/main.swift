import AppKit

// Top-level code runs on the main thread; say so to the compiler.
MainActor.assumeIsolated {
    let arguments = CommandLine.arguments
    if arguments.dropFirst().first == "--snapshot" {
        guard arguments.count == 3, !arguments[2].isEmpty else {
            fputs("사용법 Spellcheck --snapshot <폴더>\n", stderr)
            exit(2)
        }
        do {
            try Snapshot.write(to: URL(fileURLWithPath: arguments[2], isDirectory: true))
        } catch {
            fputs("스냅샷을 저장하지 못했습니다. \(error.localizedDescription)\n", stderr)
            exit(1)
        }
    } else if OldBundleName.moveIfNeeded() {
        exit(0)
    } else {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { app.run() }
    }
}

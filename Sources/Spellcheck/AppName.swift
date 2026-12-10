import Foundation

/// The app's name as the user sees it: CFBundleDisplayName in Resources/Info.plist.
/// `swift run` and the tests have no Info.plist, hence the fallback. Sentences that put a
/// particle after the name are written for 오타댕, which ends in a consonant (오타댕을, 오타댕으로).
let appName = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? "오타댕"

/// Versions up to 0.1.1 shipped as 외않되.app, and Sparkle installs an update where the old
/// version was, under the old file name. On the first launch from there the app moves itself
/// to 오타댕.app in the same folder and opens again from the new place, so Finder, Spotlight
/// and the Applications folder show the new name. Anything unexpected (a 오타댕.app already
/// there, a folder it can't write to, a translocated copy) leaves the app where it is.
enum OldBundleName {
    static let fileName = "외않되.app"

    /// Moves the app and starts the moved copy once this process has quit. Returns true when
    /// the caller should quit now.
    static func moveIfNeeded(bundle: URL = Bundle.main.bundleURL) -> Bool {
        // Finder and ditto may store the name decomposed; compare it composed.
        guard bundle.lastPathComponent.precomposedStringWithCanonicalMapping
                == fileName.precomposedStringWithCanonicalMapping
        else { return false }
        let target = bundle.deletingLastPathComponent().appendingPathComponent("\(appName).app")
        let files = FileManager.default
        guard !files.fileExists(atPath: target.path) else { return false }
        do {
            try files.moveItem(at: bundle, to: target)
        } catch {
            Log.info("rename: could not move \(bundle.path): \(error.localizedDescription)")
            return false
        }

        // `open` waits for this process to exit, so the new copy can take the hot key.
        let reopen = Process()
        reopen.executableURL = URL(fileURLWithPath: "/bin/sh")
        reopen.arguments = [
            "-c", #"while /bin/kill -0 "$1" 2>/dev/null; do /bin/sleep 0.2; done; /usr/bin/open "$2""#,
            "sh", String(ProcessInfo.processInfo.processIdentifier), target.path,
        ]
        do {
            try reopen.run()
        } catch {
            // Without a way to reopen, keep running from the old name rather than vanish.
            try? files.moveItem(at: target, to: bundle)
            Log.info("rename: could not reopen \(target.path): \(error.localizedDescription)")
            return false
        }
        Log.info("rename: moved \(bundle.path) to \(target.path)")
        Log.flush()
        return true
    }
}

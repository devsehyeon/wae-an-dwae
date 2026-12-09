import AppKit
import Sparkle

/// Finds and installs new versions with Sparkle.
///
/// The feed is the `appcast.xml` attached to the latest GitHub release (`SUFeedURL` in
/// Info.plist); scripts/release.sh writes it next to the zip, signed with the key whose public
/// half is `SUPublicEDKey`. Sparkle asks on the second launch whether to check by itself, then
/// checks once a day if allowed.
@MainActor
final class Updates: ObservableObject {
    static let shared = Updates()

    /// The version the user sees, such as 0.1.0.
    static var currentVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
    }

    /// Nil outside an app bundle that names a feed, such as `swift run`.
    private let controller: SPUStandardUpdaterController?

    @Published var checksAutomatically: Bool {
        didSet { controller?.updater.automaticallyChecksForUpdates = checksAutomatically }
    }

    var isAvailable: Bool { controller != nil }

    private init() {
        if Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") != nil {
            controller = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: nil)
        } else {
            controller = nil
        }
        checksAutomatically = controller?.updater.automaticallyChecksForUpdates ?? false
    }

    /// Checks now and shows the result, even when there is nothing new.
    func checkNow() {
        // A menu bar app isn't active, and Sparkle's window would open behind the front app.
        NSApp.activate(ignoringOtherApps: true)
        controller?.checkForUpdates(nil)
    }
}

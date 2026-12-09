import Foundation

/// The correction history shown in the history window.
/// Kept on disk (readable only by the user) when "keep history" is on, otherwise in memory only.
final class History: ObservableObject {
    static let shared = History()
    static let limit = 200

    struct Entry: Codable, Identifiable, Hashable {
        let id: UUID
        let date: Date
        let original: String
        let corrected: String
        let app: String?
        /// The app's bundle identifier, for its icon. Missing in entries saved by older versions.
        var bundleID: String? = nil

        var changes: [Diff.Change] { Diff.changes(from: original, to: corrected) }
    }

    @Published private(set) var entries: [Entry] = []

    private let fileURL: URL = FileManager.default
        .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Spellcheck/history.json")

    private init() {
        guard AppSettings.keepHistoryOnDisk,
              let data = try? Data(contentsOf: fileURL)
        else { return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        entries = (try? decoder.decode([Entry].self, from: data)) ?? []
    }

    func add(original: String, corrected: String, app: String?, bundleID: String?) {
        let entry = Entry(id: UUID(), date: Date(), original: original, corrected: corrected, app: app, bundleID: bundleID)
        entries.insert(entry, at: 0)
        if entries.count > Self.limit { entries.removeLast(entries.count - Self.limit) }
        save()
    }

    func remove(_ id: Entry.ID) {
        entries.removeAll { $0.id == id }
        save()
    }

    func clear() {
        entries.removeAll()
        save()
    }

    func storageSettingChanged(keepOnDisk: Bool) {
        if keepOnDisk {
            save()
        } else {
            try? FileManager.default.removeItem(at: fileURL)
        }
    }

    private func save() {
        guard AppSettings.keepHistoryOnDisk else { return }
        do {
            let folder = fileURL.deletingLastPathComponent()
            try FileManager.default.createDirectory(
                at: folder, withIntermediateDirectories: true,
                attributes: [.posixPermissions: 0o700]
            )
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            try encoder.encode(entries).write(to: fileURL, options: .atomic)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: fileURL.path)
        } catch {
            Log.info("history save failed: \(error.localizedDescription)")
        }
    }
}

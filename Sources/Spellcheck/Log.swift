import Foundation

/// Appends lines to ~/Library/Logs/Spellcheck.log.
/// Never log the user's text: only lengths, timings and errors.
enum Log {
    static let url: URL = FileManager.default
        .homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Logs/Spellcheck.log")

    private static let queue = DispatchQueue(label: "spellcheck.log")
    private static let formatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    /// Waits until every line logged so far is written, for a process about to exit.
    static func flush() {
        queue.sync {}
    }

    static func info(_ message: String) {
        let line = "\(formatter.string(from: Date())) \(message)\n"
        queue.async {
            guard let data = line.data(using: .utf8) else { return }
            if let handle = try? FileHandle(forWritingTo: url) {
                handle.seekToEndOfFile()
                handle.write(data)
                try? handle.close()
            } else {
                try? data.write(to: url)
            }
        }
    }
}

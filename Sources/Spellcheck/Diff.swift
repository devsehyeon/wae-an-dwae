import Foundation

/// Word-level differences between the original and corrected text, for showing
/// the user what changed ("갈께요 → 갈게요").
enum Diff {
    struct Change: Equatable {
        let old: String
        let new: String

        var label: String {
            if old.isEmpty { return "+ \(new)" }
            if new.isEmpty { return "− \(old)" }
            return "\(old) → \(new)"
        }
    }

    /// The corrected text cut into unchanged runs and the changes between them.
    enum Piece: Equatable {
        case same(String)
        case change(Change)
    }

    /// Each run of differing words becomes one change, so a spacing fix such as
    /// "안될것" → "안 될 것" is one change. Punctuation counts as its own word, so
    /// "외않되, 외승모" → "왜 안 돼, 외숙모" is two changes split at the comma.
    static func changes(from original: String, to corrected: String) -> [Change] {
        guard let pieces = pieces(from: original, to: corrected) else {
            return original == corrected ? [] : [Change(old: "", new: "")]
        }
        return pieces.compactMap { if case .change(let change) = $0 { change } else { nil } }
    }

    /// The corrected text with each change marked. Nil when the texts are too long to compare.
    static func pieces(from original: String, to corrected: String) -> [Piece]? {
        let a = words(in: original), b = words(in: corrected)
        let n = a.count, m = b.count

        // Longest common subsequence table; skip it for huge inputs to keep memory bounded.
        guard n * m <= 2_000_000 else { return nil }
        var lcs = Array(repeating: Array(repeating: 0, count: m + 1), count: n + 1)
        for i in stride(from: n - 1, through: 0, by: -1) {
            for j in stride(from: m - 1, through: 0, by: -1) {
                lcs[i][j] = a[i].text == b[j].text ? lcs[i + 1][j + 1] + 1 : max(lcs[i + 1][j], lcs[i][j + 1])
            }
        }

        var pieces: [Piece] = []
        var cursor = corrected.startIndex
        var oldRun: [Word] = [], newRun: [Word] = []

        // Copies the corrected text up to `end` as unchanged, joining it to an unchanged run before it.
        func keep(upTo end: String.Index) {
            guard cursor < end else { return }
            let text = String(corrected[cursor..<end])
            if case .same(let previous)? = pieces.last {
                pieces[pieces.count - 1] = .same(previous + text)
            } else {
                pieces.append(.same(text))
            }
            cursor = end
        }
        func flush() {
            guard !oldRun.isEmpty || !newRun.isEmpty else { return }
            let old = oldRun.first.map { String(original[$0.range.lowerBound..<oldRun[oldRun.count - 1].range.upperBound]) } ?? ""
            if let first = newRun.first, let last = newRun.last {
                keep(upTo: first.range.lowerBound)
                pieces.append(.change(Change(old: old, new: String(corrected[first.range.lowerBound..<last.range.upperBound]))))
                cursor = last.range.upperBound
            } else {
                pieces.append(.change(Change(old: old, new: "")))
            }
            oldRun = []
            newRun = []
        }

        var i = 0, j = 0
        while i < n || j < m {
            if i < n, j < m, a[i].text == b[j].text {
                flush()
                keep(upTo: b[j].range.upperBound)
                i += 1
                j += 1
            } else if i < n, j == m || lcs[i + 1][j] >= lcs[i][j + 1] {
                // On a tie, drop the original word first so the corrected words that follow
                // can still match the earliest copy of a word, such as the first period.
                oldRun.append(a[i])
                i += 1
            } else {
                newRun.append(b[j])
                j += 1
            }
        }
        flush()
        keep(upTo: corrected.endIndex)
        return pieces
    }

    /// "갈께요 → 갈게요 · 됬으면 → 됐으면 외 2곳"
    static func summary(_ changes: [Change], limit: Int = 2) -> String {
        guard !changes.isEmpty else { return "줄바꿈·공백만 바뀌었습니다" }
        if changes == [Change(old: "", new: "")] { return "글이 길어 바뀐 곳을 표시하지 않았습니다" }
        let shown = changes.prefix(limit).map(\.label).joined(separator: " · ")
        let rest = changes.count - limit
        return rest > 0 ? "\(shown) 외 \(rest)곳" : shown
    }

    private struct Word {
        let text: Substring
        let range: Range<String.Index>
    }

    /// Runs of letters and digits, and each punctuation mark or symbol on its own. Spaces only separate.
    private static func words(in text: String) -> [Word] {
        var words: [Word] = []
        var start: String.Index?
        var index = text.startIndex
        func close() {
            if let begin = start { words.append(Word(text: text[begin..<index], range: begin..<index)) }
            start = nil
        }
        while index < text.endIndex {
            let character = text[index]
            if character.isWhitespace {
                close()
            } else if character.isPunctuation || character.isSymbol {
                close()
                let next = text.index(after: index)
                words.append(Word(text: text[index..<next], range: index..<next))
            } else if start == nil {
                start = index
            }
            index = text.index(after: index)
        }
        close()
        return words
    }
}

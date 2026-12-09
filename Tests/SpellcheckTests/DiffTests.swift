import XCTest
@testable import Spellcheck

final class DiffTests: XCTestCase {
    private func change(_ old: String, _ new: String) -> Diff.Change { Diff.Change(old: old, new: new) }

    func testPunctuationSplitsChanges() {
        XCTAssertEqual(Diff.changes(from: "외않되, 외승모, 궂이", to: "왜 안 돼, 외숙모, 굳이"), [
            change("외않되", "왜 안 돼"), change("외승모", "외숙모"), change("궂이", "굳이"),
        ])
    }

    func testSpacingFixIsOneChange() {
        XCTAssertEqual(Diff.changes(from: "이건 안될것 같아요", to: "이건 안 될 것 같아요"), [change("안될것", "안 될 것")])
    }

    func testEarliestMatchWinsOnTie() {
        XCTAssertEqual(Diff.changes(from: "안녕하세요저는김하늘입니다.잘부탁드립니다",
                                    to: "안녕하세요 저는 김하늘입니다. 잘 부탁드립니다."), [
            change("안녕하세요저는김하늘입니다", "안녕하세요 저는 김하늘입니다"),
            change("잘부탁드립니다", "잘 부탁드립니다."),
        ])
    }

    func testInsertionAndDeletion() {
        XCTAssertEqual(Diff.changes(from: "네 알겠습니다", to: "네, 알겠습니다"), [change("", ",")])
        XCTAssertEqual(Diff.changes(from: "아주 아주 좋다", to: "아주 좋다"), [change("아주", "")])
    }

    func testWhitespaceOnlyHasNoChanges() {
        XCTAssertEqual(Diff.changes(from: "첫 줄\n둘째 줄", to: "첫 줄\n\n둘째  줄"), [])
    }

    func testPiecesRebuildCorrectedText() throws {
        let samples = [
            ("외않되, 외승모, 궂이", "왜 안 돼, 외숙모, 굳이"),
            ("내일 회의자료를 확인해 주세요.\n회의전에 알려주시면 됩니다.", "내일 회의 자료를 확인해 주세요.\n회의 전에 알려 주시면 됩니다."),
            ("안녕하세요저는김하늘입니다.잘부탁드립니다", "안녕하세요 저는 김하늘입니다. 잘 부탁드립니다."),
            ("아주 아주 좋다", "아주 좋다"),
        ]
        for (original, corrected) in samples {
            let pieces = try XCTUnwrap(Diff.pieces(from: original, to: corrected))
            let rebuilt = pieces.map { piece -> String in
                switch piece {
                case .same(let text): text
                case .change(let change): change.new
                }
            }.joined()
            XCTAssertEqual(rebuilt, corrected)
        }
    }
}

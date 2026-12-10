import AppKit
import XCTest
@testable import Spellcheck

final class HUDLayoutTests: XCTestCase {
    // A 1440×900 screen with a 25 pt menu bar.
    let visible = NSRect(x: 0, y: 0, width: 1440, height: 875)
    let size = NSSize(width: 120, height: 36)

    func testPointsUpAtTheSelectionFromBelow() {
        let text = NSRect(x: 300, y: 500, width: 120, height: 18)
        let placement = HUDLayout.place(.text(text), size: size, visible: visible)
        XCTAssertEqual(placement.tail.edge, .top)
        XCTAssertEqual(placement.origin.y, 500 - HUDLayout.gap - 36)
        // The tail's tip lands just inside the text's first letters.
        XCTAssertEqual(placement.origin.x + placement.tail.x, 300 + HUDLayout.textAim)
    }

    func testGoesAboveAndPointsDownWhenThereIsNoRoomBelow() {
        let text = NSRect(x: 300, y: 30, width: 120, height: 18)  // a chat box at the bottom
        let placement = HUDLayout.place(.text(text), size: size, visible: visible)
        XCTAssertEqual(placement.tail.edge, .bottom)
        XCTAssertEqual(placement.origin.y, 48 + HUDLayout.gap)
    }

    func testStaysOnScreenAndKeepsPointingAtTheRightEdge() {
        let text = NSRect(x: 1400, y: 500, width: 30, height: 18)
        let placement = HUDLayout.place(.text(text), size: size, visible: visible)
        XCTAssertEqual(placement.origin.x, 1440 - 120 - HUDLayout.margin)
        XCTAssertEqual(placement.origin.x + placement.tail.x, 1400 + HUDLayout.textAim)
    }

    func testTailStaysOffTheRoundCorners() {
        let text = NSRect(x: 2, y: 500, width: 30, height: 18)  // at the left edge of the screen
        let placement = HUDLayout.place(.text(text), size: size, visible: visible)
        XCTAssertEqual(placement.origin.x, HUDLayout.margin)
        XCTAssertEqual(placement.tail.x, HUDView.cornerRadius + HUDTail.halfWidth)
    }

    func testPointsAtTheMenuBarIcon() {
        let icon = NSRect(x: 1200, y: 875, width: 32, height: 25)
        let placement = HUDLayout.place(.menuBar(icon), size: size, visible: visible)
        XCTAssertEqual(placement.origin.x + placement.tail.x, 1216)
        XCTAssertEqual(placement.origin.y, 875 - 36 - HUDLayout.margin)
        XCTAssertEqual(placement.tail.edge, .top)
    }

    func testSitsUnderThePointer() {
        let placement = HUDLayout.place(.pointer(NSPoint(x: 600, y: 400)), size: size, visible: visible)
        XCTAssertEqual(placement.origin.y, 400 - 20 - 36)
        XCTAssertEqual(placement.origin.x + placement.tail.x, 608)
    }

    /// The panel is sized to the bubble; a zero size would show nothing at all.
    @MainActor
    func testBubbleHasASizeForEveryMood() {
        let hud = HUD()
        let working = hud.layout(.working, "고치는 중…")
        XCTAssertGreaterThan(working.width, 80)
        XCTAssertGreaterThan(working.height, 30)
        // Small: one line of text next to the face, and the tail.
        XCTAssertLessThanOrEqual(working.height, 38)
        XCTAssertLessThan(working.width, 140)

        let done = hud.layout(.happy, "3곳 고쳤습니다")
        XCTAssertGreaterThan(done.width, working.width)
        XCTAssertEqual(done.height, working.height)

        // A long message wraps; the width stops at the wrapping limit.
        let long = hud.layout(.worried, "다른 앱으로 옮겨서 붙여넣지 않았습니다. 고친 글은 클립보드에 있습니다.")
        XCTAssertGreaterThan(long.height, working.height)
        XCTAssertLessThan(long.width, HUDView.maxTextWidth + 80)

        // The tail's edge doesn't change the size.
        XCTAssertEqual(hud.layout(.working, "고치는 중…", tail: HUDTail(edge: .bottom, x: 40)), working)
    }

    func testFlipsAccessibilityRectangles() {
        let screens = [NSRect(x: 0, y: 0, width: 1440, height: 900)]
        // 100 pt from the top of the screen, 20 pt tall.
        let rect = TextLocator.convert(CGRect(x: 50, y: 100, width: 80, height: 20), screens: screens)
        XCTAssertEqual(rect, NSRect(x: 50, y: 780, width: 80, height: 20))
    }

    func testDropsMadeUpRectangles() {
        let screens = [NSRect(x: 0, y: 0, width: 1440, height: 900)]
        XCTAssertNil(TextLocator.convert(.zero, screens: screens))
        XCTAssertNil(TextLocator.convert(CGRect(x: 0, y: 0, width: 0, height: 18), screens: screens))
        XCTAssertNil(TextLocator.convert(CGRect(x: 5000, y: 100, width: 80, height: 20), screens: screens))
        // A caret has no width, but it has a place.
        XCTAssertNotNil(TextLocator.convert(CGRect(x: 50, y: 100, width: 0, height: 18), screens: screens))
    }
}

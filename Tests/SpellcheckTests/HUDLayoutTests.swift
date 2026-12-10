import AppKit
import XCTest
@testable import Spellcheck

final class HUDLayoutTests: XCTestCase {
    // A 1440×900 screen with a 25 pt menu bar.
    let visible = NSRect(x: 0, y: 0, width: 1440, height: 875)
    let size = NSSize(width: 160, height: 50)

    func testSitsUnderTheSelection() {
        let text = NSRect(x: 300, y: 500, width: 120, height: 18)
        let origin = HUDLayout.origin(for: .text(text), size: size, visible: visible)
        XCTAssertEqual(origin.x, 300 - HUDLayout.leadingInset)
        XCTAssertEqual(origin.y, 500 - HUDLayout.gap - 50)
    }

    func testGoesAboveWhenThereIsNoRoomBelow() {
        let text = NSRect(x: 300, y: 30, width: 120, height: 18)  // a chat box at the bottom
        let origin = HUDLayout.origin(for: .text(text), size: size, visible: visible)
        XCTAssertEqual(origin.y, 48 + HUDLayout.gap)
    }

    func testStaysOnScreenAtTheRightEdge() {
        let text = NSRect(x: 1400, y: 500, width: 30, height: 18)
        let origin = HUDLayout.origin(for: .text(text), size: size, visible: visible)
        XCTAssertEqual(origin.x, 1440 - 160 - HUDLayout.margin)
    }

    func testCenteredUnderTheMenuBarIcon() {
        let icon = NSRect(x: 1200, y: 875, width: 32, height: 25)
        let origin = HUDLayout.origin(for: .menuBar(icon), size: size, visible: visible)
        XCTAssertEqual(origin.x, 1216 - 80)
        XCTAssertEqual(origin.y, 875 - 50 - HUDLayout.margin)
    }

    func testBelowAndRightOfThePointer() {
        let origin = HUDLayout.origin(for: .pointer(NSPoint(x: 600, y: 400)), size: size, visible: visible)
        XCTAssertEqual(origin, NSPoint(x: 614, y: 400 - 50 - 14))
    }

    /// The panel is sized to the card; a zero size would show nothing at all.
    @MainActor
    func testCardHasASizeForEveryMood() {
        let hud = HUD()
        let working = hud.layout(.working, "고치는 중…")
        XCTAssertGreaterThan(working.width, 80)
        XCTAssertGreaterThan(working.height, 40)

        let done = hud.layout(.happy, "3곳 고쳤습니다")
        XCTAssertGreaterThan(done.width, working.width)

        // Two lines still fit next to the dog; the width stops at the wrapping limit.
        let long = hud.layout(.worried, "다른 앱으로 옮겨서 붙여넣지 않았습니다. 고친 글은 클립보드에 있습니다.")
        XCTAssertGreaterThanOrEqual(long.height, working.height)
        XCTAssertLessThan(long.width, HUDView.maxTextWidth + 80)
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

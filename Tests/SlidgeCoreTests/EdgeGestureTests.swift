import XCTest
@testable import SlidgeCore

final class EdgeGestureTests: XCTestCase {
    private let config = GestureConfig()
    private func c(_ x: Double, _ y: Double, id: Int32 = 1) -> Contact { Contact(id: id, x: x, y: y) }

    func testSlideUpOnLeftEdge() {
        var g = EdgeGesture()
        XCTAssertEqual(g.update([c(0.03, 0.2)], config: config), .armed(.left))
        XCTAssertNil(g.update([c(0.03, 0.21)], config: config))
        XCTAssertEqual(g.update([c(0.03, 0.23)], config: config), .began(.left))
        guard case let .changed(.left, delta)? = g.update([c(0.03, 0.31)], config: config) else { return XCTFail() }
        XCTAssertEqual(delta, 0.1, accuracy: 1e-9)
        XCTAssertEqual(g.update([], config: config), .ended(.left))
    }

    func testSlideDownOnRightEdgeIsNegative() {
        var g = EdgeGesture()
        XCTAssertEqual(g.update([c(0.97, 0.8)], config: config), .armed(.right))
        XCTAssertEqual(g.update([c(0.97, 0.7)], config: config), .began(.right))
        guard case let .changed(.right, delta)? = g.update([c(0.97, 0.6)], config: config) else { return XCTFail() }
        XCTAssertLessThan(delta, 0)
    }

    func testFingerComingFromTheMiddleIsIgnored() {
        var g = EdgeGesture()
        XCTAssertNil(g.update([c(0.5, 0.5)], config: config))
        XCTAssertNil(g.update([c(0.02, 0.5)], config: config))
        XCTAssertNil(g.update([c(0.02, 0.9)], config: config))
        XCTAssertNil(g.update([], config: config))
        XCTAssertEqual(g.update([c(0.02, 0.5)], config: config), .armed(.left))
    }

    func testTwoFingerScrollIsIgnored() {
        var g = EdgeGesture()
        _ = g.update([c(0.97, 0.5)], config: config)
        XCTAssertEqual(g.update([c(0.97, 0.5), c(0.8, 0.5, id: 2)], config: config), .cancelled)
        XCTAssertNil(g.update([c(0.97, 0.9)], config: config))
    }

    func testSecondFingerEndsTheSlide() {
        var g = EdgeGesture()
        _ = g.update([c(0.03, 0.2)], config: config)
        _ = g.update([c(0.03, 0.3)], config: config)
        XCTAssertTrue(g.isActive)
        XCTAssertEqual(g.update([c(0.03, 0.3), c(0.5, 0.5, id: 2)], config: config), .ended(.left))
        XCTAssertFalse(g.isActive)
    }

    func testSidewaysMoveIsIgnored() {
        var g = EdgeGesture()
        _ = g.update([c(0.03, 0.2)], config: config)
        XCTAssertEqual(g.update([c(0.12, 0.21)], config: config), .cancelled)
        XCTAssertNil(g.update([c(0.12, 0.9)], config: config))
    }

    func testBlockedAndDisabledEdges() {
        var g = EdgeGesture()
        XCTAssertNil(g.update([c(0.03, 0.2)], config: config, blocked: { true }))
        var off = config
        off.leftEnabled = false
        var h = EdgeGesture()
        XCTAssertNil(h.update([c(0.03, 0.2)], config: off))
    }

    // MARK: Buttons

    /// Four buttons between the edges: they start at 0.09, 0.295, 0.5 and 0.705.
    private var withButtons: GestureConfig {
        var c = config
        c.buttonCount = 4
        return c
    }

    func testRestSlideAndLiftChoosesAButton() {
        var g = EdgeGesture()
        XCTAssertEqual(g.update([c(0.2, 0.95)], config: withButtons), .pressed)
        XCTAssertNil(g.update([c(0.21, 0.95)], config: withButtons))
        XCTAssertEqual(g.hold(config: withButtons), .choosing(0))
        XCTAssertEqual(g.update([c(0.4, 0.95)], config: withButtons), .choosing(1))
        XCTAssertNil(g.update([c(0.42, 0.95)], config: withButtons))
        XCTAssertEqual(g.update([], config: withButtons), .chose(1))
        XCTAssertNil(g.update([], config: withButtons))
    }

    func testTapAndPointingOnTheButtonsAreIgnored() {
        var tap = EdgeGesture()
        XCTAssertEqual(tap.update([c(0.5, 0.95)], config: withButtons), .pressed)
        XCTAssertEqual(tap.update([], config: withButtons), .cancelled)
        XCTAssertNil(tap.hold(config: withButtons))

        var pointing = EdgeGesture()
        _ = pointing.update([c(0.5, 0.95)], config: withButtons)
        XCTAssertEqual(pointing.update([c(0.5, 0.9)], config: withButtons), .cancelled)
        XCTAssertNil(pointing.hold(config: withButtons))
        XCTAssertNil(pointing.update([], config: withButtons))
    }

    func testMovingDownOrASecondFingerLeavesTheButtons() {
        var down = EdgeGesture()
        _ = down.update([c(0.5, 0.95)], config: withButtons)
        _ = down.hold(config: withButtons)
        XCTAssertNil(down.update([c(0.5, 0.75)], config: withButtons))
        XCTAssertEqual(down.update([c(0.5, 0.6)], config: withButtons), .dismissed)
        XCTAssertNil(down.update([], config: withButtons))

        var second = EdgeGesture()
        _ = second.update([c(0.5, 0.95)], config: withButtons)
        _ = second.hold(config: withButtons)
        XCTAssertEqual(second.update([c(0.5, 0.95), c(0.6, 0.5, id: 2)], config: withButtons), .dismissed)
        XCTAssertNil(second.update([], config: withButtons))
    }

    func testClickingLeavesTheButtons() {
        var before = EdgeGesture()
        _ = before.update([c(0.5, 0.95)], config: withButtons)
        XCTAssertEqual(before.hold(config: withButtons, blocked: { true }), .cancelled)

        var during = EdgeGesture()
        _ = during.update([c(0.5, 0.95)], config: withButtons)
        _ = during.hold(config: withButtons)
        XCTAssertEqual(during.update([c(0.5, 0.95)], config: withButtons, blocked: { true }), .dismissed)
        XCTAssertNil(during.update([], config: withButtons))
    }

    func testChoiceDoesNotFlickerAtABoundary() {
        var g = EdgeGesture()
        _ = g.update([c(0.28, 0.95)], config: withButtons)
        XCTAssertEqual(g.hold(config: withButtons), .choosing(0))
        XCTAssertNil(g.update([c(0.3, 0.95)], config: withButtons))
        XCTAssertEqual(g.update([c(0.33, 0.95)], config: withButtons), .choosing(1))
        XCTAssertNil(g.update([c(0.29, 0.95)], config: withButtons))
        XCTAssertEqual(g.update([c(1, 0.95)], config: withButtons), .choosing(3))
        XCTAssertEqual(g.update([c(0, 0.95)], config: withButtons), .choosing(0))
    }

    func testCornersStillSlideAndNoButtonsMeansNoStrip() {
        var corner = EdgeGesture()
        XCTAssertEqual(corner.update([c(0.03, 0.95)], config: withButtons), .armed(.left))
        var off = EdgeGesture()
        XCTAssertNil(off.update([c(0.5, 0.95)], config: config))
        XCTAssertNil(off.hold(config: config))
    }

    func testLevelClampsStretchesAndTicks() {
        var level = Level(0.95)
        XCTAssertFalse(level.move(by: 0.02))
        XCTAssertTrue(level.move(by: 0.1))
        XCTAssertEqual(level.value, 1)
        XCTAssertGreaterThan(level.overshoot, 0)
        XCTAssertFalse(level.move(by: 0.1))
        XCTAssertTrue(level.move(by: -0.15))
        XCTAssertEqual(level.overshoot, 0)
    }
}

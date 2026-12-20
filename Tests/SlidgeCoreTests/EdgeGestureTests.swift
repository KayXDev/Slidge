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

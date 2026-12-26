import Foundation

public enum PadEdge: String, Sendable { case left, right }

public struct Contact: Equatable, Sendable {
    public var id: Int32
    /// 0 is the left side, 1 the right side.
    public var x: Double
    /// 0 is the side closest to you, 1 the side closest to the keyboard.
    public var y: Double
    public init(id: Int32, x: Double, y: Double) { self.id = id; self.x = x; self.y = y }
}

public struct GestureConfig: Equatable, Sendable {
    /// Width of each edge strip, as a fraction of the trackpad.
    public var edgeWidth = 0.09
    /// 1 means a slide over 80 % of the trackpad covers the full range.
    public var sensitivity = 1.0
    public var leftEnabled = true
    public var rightEnabled = true
    /// How many buttons share the strip along the top. 0 turns the strip off.
    public var buttonCount = 0
    /// Depth of that strip, as a fraction of the trackpad.
    public var buttonDepth = 0.18
    public init() {}

    /// The button under a finger, or nil outside the strip. The buttons sit
    /// between the two edges, so the corners still belong to the slides.
    public func button(atX x: Double, y: Double) -> Int? {
        guard buttonCount > 0, y >= 1 - buttonDepth, x > edgeWidth, x < 1 - edgeWidth else { return nil }
        return min(buttonCount - 1, max(0, Int(buttonPosition(x))))
    }

    /// Where x falls along the strip, measured in buttons: 1.5 is the middle of the second one.
    func buttonPosition(_ x: Double) -> Double {
        (x - edgeWidth) / (1 - 2 * edgeWidth) * Double(buttonCount)
    }
}

public enum GestureEvent: Equatable, Sendable {
    /// One finger landed on an edge. Nothing is adjusted yet.
    case armed(PadEdge)
    case began(PadEdge)
    case changed(PadEdge, delta: Double)
    case ended(PadEdge)
    case cancelled
    /// One finger landed on the buttons. Call `hold` if it is still there a moment later.
    case pressed
    /// The buttons are showing and this one is under the finger.
    case choosing(Int)
    /// The finger lifted on this button.
    case chose(Int)
    /// The buttons were showing and the finger left without choosing.
    case dismissed
}

/// Turns raw contacts into edge slides. Pure logic: no system calls, no clock.
///
/// A slide only starts when a single finger lands inside an edge strip and
/// moves mostly vertically. Anything else (a second finger, a sideways move, a
/// finger that drifts in from the middle) is ignored until every finger lifts,
/// so pointing, clicking and scrolling keep working as usual.
///
/// The buttons along the top work differently: the finger has to rest there
/// without moving before they show, then moves sideways to choose and lifts to
/// confirm. A quick tap would be simpler, but with "Tap to click" on it also
/// clicks, which would drop the selection that is about to be copied.
public struct EdgeGesture: Sendable {
    private enum Phase {
        case idle
        case candidate(Int32, PadEdge, x: Double, y: Double)
        case active(Int32, PadEdge, lastY: Double)
        case pressing(Int32, x: Double, y: Double)
        case choosing(Int32, Int)
        case ignored
    }

    static let startDistance = 0.022
    static let sidewaysLimit = 0.05
    static let aspect = 1.6
    /// How far a resting finger may drift before it counts as pointing.
    static let restLimit = 0.025
    /// How far past a boundary, in buttons, the finger goes before the choice changes.
    static let buttonOverlap = 0.12
    /// How far below the strip the finger goes to leave without choosing.
    static let leaveDistance = 0.12

    private var phase = Phase.idle
    public init() {}

    public var isActive: Bool { if case .active = phase { return true }; return false }

    public mutating func update(_ contacts: [Contact], config: GestureConfig, blocked: () -> Bool = { false }) -> GestureEvent? {
        switch phase {
        case .idle:
            guard let c = contacts.first else { return nil }
            if contacts.count == 1, config.button(atX: c.x, y: c.y) != nil, !blocked() {
                phase = .pressing(c.id, x: c.x, y: c.y)
                return .pressed
            }
            guard contacts.count == 1, let edge = Self.edge(at: c.x, config), !blocked() else {
                phase = .ignored
                return nil
            }
            phase = .candidate(c.id, edge, x: c.x, y: c.y)
            return .armed(edge)

        case let .candidate(id, edge, x, y):
            guard let c = contacts.first(where: { $0.id == id }), contacts.count == 1 else {
                phase = contacts.isEmpty ? .idle : .ignored
                return .cancelled
            }
            let dx = abs(c.x - x), dy = abs(c.y - y)
            if dy >= Self.startDistance, dy > dx * Self.aspect {
                // Clicking and dragging from the edge must not become a slide.
                if blocked() { phase = .ignored; return .cancelled }
                phase = .active(id, edge, lastY: c.y)
                return .began(edge)
            }
            if dx > Self.sidewaysLimit { phase = .ignored; return .cancelled }
            return nil

        case let .active(id, edge, lastY):
            guard let c = contacts.first(where: { $0.id == id }), contacts.count == 1 else {
                phase = contacts.isEmpty ? .idle : .ignored
                return .ended(edge)
            }
            guard c.y != lastY else { return nil }
            phase = .active(id, edge, lastY: c.y)
            return .changed(edge, delta: (c.y - lastY) * 1.25 * config.sensitivity)

        case let .pressing(id, x, y):
            guard let c = contacts.first(where: { $0.id == id }), contacts.count == 1 else {
                phase = contacts.isEmpty ? .idle : .ignored
                return .cancelled
            }
            if max(abs(c.x - x), abs(c.y - y)) > Self.restLimit { phase = .ignored; return .cancelled }
            return nil

        case let .choosing(id, button):
            if contacts.isEmpty { phase = .idle; return .chose(button) }
            guard let c = contacts.first(where: { $0.id == id }), contacts.count == 1, !blocked(),
                  c.y >= 1 - config.buttonDepth - Self.leaveDistance else {
                phase = .ignored
                return .dismissed
            }
            let position = config.buttonPosition(c.x)
            guard position < Double(button) - Self.buttonOverlap || position > Double(button + 1) + Self.buttonOverlap else { return nil }
            let next = min(config.buttonCount - 1, max(0, Int(position)))
            guard next != button else { return nil }
            phase = .choosing(id, next)
            return .choosing(next)

        case .ignored:
            if contacts.isEmpty { phase = .idle }
            return nil
        }
    }

    /// Call a moment after `.pressed`. Shows the buttons if the finger is still resting there.
    public mutating func hold(config: GestureConfig, blocked: () -> Bool = { false }) -> GestureEvent? {
        guard case let .pressing(id, x, y) = phase else { return nil }
        guard let button = config.button(atX: x, y: y), !blocked() else { phase = .ignored; return .cancelled }
        phase = .choosing(id, button)
        return .choosing(button)
    }

    public mutating func reset() { phase = .idle }

    static func edge(at x: Double, _ config: GestureConfig) -> PadEdge? {
        if x <= config.edgeWidth { return config.leftEnabled ? .left : nil }
        if x >= 1 - config.edgeWidth { return config.rightEnabled ? .right : nil }
        return nil
    }
}

/// A 0...1 value that remembers how far it is being pushed past its ends, so
/// the HUD can stretch, and that reports when it crosses a 10 % step.
public struct Level: Equatable, Sendable {
    public private(set) var value: Double
    /// Negative below 0, positive above 1.
    public private(set) var overshoot = 0.0

    public init(_ value: Double) { self.value = min(1, max(0, value)) }

    /// Returns true when a haptic tick is due.
    public mutating func move(by delta: Double) -> Bool {
        let old = value
        let raw = value + delta
        value = min(1, max(0, raw))
        if raw != value {
            overshoot = min(0.6, max(-0.6, overshoot + raw - value))
        } else {
            overshoot = 0
        }
        guard old != value else { return false }
        if value == 0 || value == 1 { return true }
        return Int((old * 10).rounded(.down)) != Int((value * 10).rounded(.down))
    }
}

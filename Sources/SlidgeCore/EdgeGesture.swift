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
    public init() {}
}

public enum GestureEvent: Equatable, Sendable {
    /// One finger landed on an edge. Nothing is adjusted yet.
    case armed(PadEdge)
    case began(PadEdge)
    case changed(PadEdge, delta: Double)
    case ended(PadEdge)
    case cancelled
}

/// Turns raw contacts into edge slides. Pure logic: no system calls, no clock.
///
/// A slide only starts when a single finger lands inside an edge strip and
/// moves mostly vertically. Anything else (a second finger, a sideways move, a
/// finger that drifts in from the middle) is ignored until every finger lifts,
/// so pointing, clicking and scrolling keep working as usual.
public struct EdgeGesture: Sendable {
    private enum Phase {
        case idle
        case candidate(Int32, PadEdge, x: Double, y: Double)
        case active(Int32, PadEdge, lastY: Double)
        case ignored
    }

    static let startDistance = 0.022
    static let sidewaysLimit = 0.05
    static let aspect = 1.6

    private var phase = Phase.idle
    public init() {}

    public var isActive: Bool { if case .active = phase { return true }; return false }

    public mutating func update(_ contacts: [Contact], config: GestureConfig, blocked: () -> Bool = { false }) -> GestureEvent? {
        switch phase {
        case .idle:
            guard let c = contacts.first else { return nil }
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

        case .ignored:
            if contacts.isEmpty { phase = .idle }
            return nil
        }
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

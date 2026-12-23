import AppKit
import CPrivate
import IOKit
import SlidgeCore

/// What the gesture thread tells the interface. Delivered on the main queue.
enum SlideUpdate {
    case level(Control, Level)
    case unavailable(Control)
    case ended
}

/// Receives raw contacts on the framework's own thread, runs the gesture
/// logic there and only hops to the main queue to draw.
final class TrackpadMonitor: @unchecked Sendable {
    static let shared = TrackpadMonitor()

    var onUpdate: ((SlideUpdate) -> Void)?
    var onContacts: (([Contact]) -> Void)?
    /// Called on the main queue with the number of trackpads, whenever they are looked for again.
    var onDevices: ((Int) -> Void)?
    private(set) var deviceCount = 0

    private let lock = NSLock()
    private var gestures: [UnsafeMutableRawPointer: EdgeGesture] = [:]
    private var config = GestureConfig()
    private var controls: [PadEdge: Control] = [:]
    private var enabled = true
    private var freezeCursor = true
    private var haptics = true
    private let hapticQueue = DispatchQueue(label: "slidge.haptics", qos: .userInteractive)
    private var streamsContacts = false

    private var level: Level?
    private var sliding = false
    private var cursorAnchor: CGPoint?
    private var cursorFrozen = false
    private let writer = CoalescingWriter()

    private var notifyPort: IONotificationPortRef?
    private var restartWork: DispatchWorkItem?

    func apply(_ s: Settings) {
        lock.lock()
        config = s.gestureConfig
        controls = [.left: s.left, .right: s.right]
        enabled = s.enabled
        freezeCursor = s.freezeCursor
        haptics = s.haptics
        if !enabled { interrupt() }
        lock.unlock()
    }

    /// Live finger positions are only needed while the settings are open.
    func setStreaming(_ on: Bool) {
        lock.lock(); streamsContacts = on; lock.unlock()
    }

    // MARK: Devices

    func start() {
        restart()
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.scheduleRestart()
        }
        watchTrackpads()
    }

    func stop() {
        SLMultitouchStop()
        lock.lock(); interrupt(); lock.unlock()
    }

    /// Ends whatever is in progress when Slidge is paused or a trackpad goes
    /// away. The finger will never be reported as lifted, so nothing else would
    /// give the cursor back or close the HUD. Call with the lock held.
    private func interrupt() {
        let wasSliding = sliding
        gestures.removeAll()
        release()
        if wasSliding { send(.ended) }
    }

    private func restart() {
        stop()
        deviceCount = Int(SLMultitouchStart { device, touches, count, _, _ in
            guard let device else { return 0 }
            let buffer = UnsafeBufferPointer(start: touches, count: touches == nil ? 0 : Int(count))
            TrackpadMonitor.shared.handle(device, buffer)
            return 0
        })
        onDevices?(deviceCount)
    }

    /// A trackpad was connected or disconnected.
    private func devicesChanged() {
        lock.lock(); interrupt(); lock.unlock()
        scheduleRestart()
    }

    private func scheduleRestart() {
        restartWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.restart() }
        restartWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5, execute: work)
    }

    /// Watches trackpads arriving and leaving. Leaving matters as much: a
    /// Bluetooth trackpad that disconnects in the middle of a slide never
    /// reports the finger lifting.
    private func watchTrackpads() {
        guard let port = IONotificationPortCreate(kIOMainPortDefault) else { return }
        notifyPort = port
        IONotificationPortSetDispatchQueue(port, .main)
        let callback: IOServiceMatchingCallback = { _, iterator in
            while case let service = IOIteratorNext(iterator), service != 0 { IOObjectRelease(service) }
            TrackpadMonitor.shared.devicesChanged()
        }
        for kind in [kIOFirstMatchNotification, kIOTerminatedNotification] {
            var iterator: io_iterator_t = 0
            let result = IOServiceAddMatchingNotification(port, kind, IOServiceMatching("AppleMultitouchDevice"),
                                                          callback, nil, &iterator)
            guard result == KERN_SUCCESS else { continue }
            // Draining the iterator arms the notification for later changes.
            while case let service = IOIteratorNext(iterator), service != 0 { IOObjectRelease(service) }
        }
    }

    // MARK: Contacts

    private func handle(_ device: UnsafeMutableRawPointer, _ touches: UnsafeBufferPointer<SLTouch>) {
        let contacts = touches.compactMap { t -> Contact? in
            guard t.state == 4 || t.state == 5 else { return nil }
            return Contact(id: t.identifier, x: Double(t.normalized.position.x), y: Double(t.normalized.position.y))
        }

        lock.lock()
        defer { lock.unlock() }

        if streamsContacts {
            DispatchQueue.main.async { self.onContacts?(contacts) }
        }
        guard enabled else { return }

        var gesture = gestures[device] ?? EdgeGesture()
        let event = gesture.update(contacts, config: config, blocked: Self.isBusy)
        gestures[device] = gesture
        if let event { process(event, on: device) }
    }

    /// True while the button is down or just after a key press, when a touch on
    /// the edge is a drag or a resting palm.
    private static func isBusy() -> Bool {
        CGEventSource.buttonState(.combinedSessionState, button: .left)
            || CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .keyDown) < 0.35
    }

    private func process(_ event: GestureEvent, on device: UnsafeMutableRawPointer) {
        switch event {
        case .armed:
            cursorAnchor = CGEvent(source: nil)?.location

        case let .began(edge):
            guard let control = controls[edge], let target = Self.target(control) else { return }
            sliding = true
            freeze()
            guard let current = target.read() else {
                level = nil
                send(.unavailable(control))
                return
            }
            level = Level(current)
            send(.level(control, Level(current)))

        case let .changed(edge, delta):
            holdCursor()
            guard var current = level, let control = controls[edge], let target = Self.target(control) else { return }
            let old = current.value
            let tick = current.move(by: delta)
            level = current
            if current.value != old { writer.write(current.value, to: target) }
            if tick, haptics { click(device, strong: current.value == 0 || current.value == 1) }
            send(.level(control, current))

        case .ended:
            release()
            send(.ended)

        case .cancelled:
            cursorAnchor = nil
        }
    }

    /// The public haptics API only plays for the frontmost app, and Slidge is
    /// nearly always in the background, so the motor is driven directly.
    func click(_ device: UnsafeMutableRawPointer? = nil, strong: Bool) {
        hapticQueue.async {
            guard !SLHapticTick(device, strong) else { return }
            DispatchQueue.main.async {
                NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
            }
        }
    }

    private static func target(_ control: Control) -> LevelControl? {
        switch control {
        case .brightness: return BrightnessControl()
        case .volume: return VolumeControl()
        case .none: return nil
        }
    }

    private func send(_ update: SlideUpdate) {
        DispatchQueue.main.async { self.onUpdate?(update) }
    }

    // MARK: Cursor

    private func freeze() {
        guard freezeCursor else { return }
        cursorFrozen = true
        CGAssociateMouseAndMouseCursorPosition(0)
        if let cursorAnchor { CGWarpMouseCursorPosition(cursorAnchor) }
    }

    private func holdCursor() {
        guard cursorFrozen, let anchor = cursorAnchor, let now = CGEvent(source: nil)?.location else { return }
        if abs(now.x - anchor.x) > 0.5 || abs(now.y - anchor.y) > 0.5 { CGWarpMouseCursorPosition(anchor) }
    }

    /// Always gives the cursor back, whatever ended the slide.
    private func release() {
        sliding = false
        level = nil
        cursorAnchor = nil
        guard cursorFrozen else { return }
        cursorFrozen = false
        CGAssociateMouseAndMouseCursorPosition(1)
    }
}

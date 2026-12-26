import AppKit
import Carbon.HIToolbox

/// What a button along the top of the trackpad does.
enum PadAction: String, CaseIterable, Identifiable {
    case copy, paste, cut, selectAll
    case undo, redo, newTab, closeTab
    case screenshot, missionControl, lockScreen, mute
    case previousTrack, playPause, nextTrack, none

    enum Outcome { case done, needsPermission, failed }

    var id: String { rawValue }

    var title: String {
        switch self {
        case .copy: return L("Copy", "Copiar")
        case .paste: return L("Paste", "Pegar")
        case .cut: return L("Cut", "Cortar")
        case .selectAll: return L("Select all", "Seleccionar todo")
        case .undo: return L("Undo", "Deshacer")
        case .redo: return L("Redo", "Rehacer")
        case .newTab: return L("New tab", "Pestaña nueva")
        case .closeTab: return L("Close tab", "Cerrar pestaña")
        case .screenshot: return L("Screenshot", "Captura")
        case .missionControl: return "Mission Control"
        case .lockScreen: return L("Lock screen", "Bloquear pantalla")
        case .mute: return L("Mute", "Silenciar")
        case .previousTrack: return L("Previous", "Anterior")
        case .playPause: return L("Play or pause", "Reproducir o pausar")
        case .nextTrack: return L("Next", "Siguiente")
        case .none: return L("Empty", "Vacío")
        }
    }

    var symbol: String {
        switch self {
        case .copy: return "doc.on.doc.fill"
        case .paste: return "doc.on.clipboard.fill"
        case .cut: return "scissors"
        case .selectAll: return "selection.pin.in.out"
        case .undo: return "arrow.uturn.backward"
        case .redo: return "arrow.uturn.forward"
        case .newTab: return "plus.square.fill.on.square.fill"
        case .closeTab: return "xmark.square.fill"
        case .screenshot: return "camera.viewfinder"
        case .missionControl: return "rectangle.3.group.fill"
        case .lockScreen: return "lock.fill"
        case .mute: return "speaker.slash.fill"
        case .previousTrack: return "backward.fill"
        case .playPause: return "playpause.fill"
        case .nextTrack: return "forward.fill"
        case .none: return "circle.slash"
        }
    }

    /// Each family of actions has its own colour, so the button is recognised before it is read.
    var tint: Tint {
        switch self {
        case .copy, .paste, .selectAll: return .blue
        case .undo, .redo: return .orange
        case .cut, .closeTab, .lockScreen: return .red
        case .newTab, .screenshot, .missionControl: return .purple
        case .previousTrack, .playPause, .nextTrack, .mute: return .green
        case .none: return .white
        }
    }

    /// Pressing keys for you needs the Accessibility permission. The rest works without it.
    var needsPermission: Bool {
        switch self {
        case .screenshot, .missionControl, .mute, .none: return false
        default: return true
        }
    }

    /// Runs the action in whichever app is in front.
    @MainActor
    func run() -> Outcome {
        if needsPermission, !AXIsProcessTrusted() { return .needsPermission }
        let ok: Bool
        switch self {
        case .copy: ok = Keyboard.press("c")
        case .paste: ok = Keyboard.press("v")
        case .cut: ok = Keyboard.press("x")
        case .selectAll: ok = Keyboard.press("a")
        case .undo: ok = Keyboard.press("z")
        case .redo: ok = Keyboard.press("z", [.maskCommand, .maskShift])
        case .newTab: ok = Keyboard.press("t")
        case .closeTab: ok = Keyboard.press("w")
        case .lockScreen: ok = Keyboard.press("q", [.maskCommand, .maskControl])
        case .screenshot: ok = Self.open("/System/Applications/Utilities/Screenshot.app")
        case .missionControl: ok = Self.open("/System/Applications/Mission Control.app")
        case .previousTrack: ok = Keyboard.pressMedia(18)  // NX_KEYTYPE_PREVIOUS
        case .playPause: ok = Keyboard.pressMedia(16)      // NX_KEYTYPE_PLAY
        case .nextTrack: ok = Keyboard.pressMedia(17)      // NX_KEYTYPE_NEXT
        case .mute: VolumeControl().toggleMute(); ok = true
        case .none: ok = true
        }
        return ok ? .done : .failed
    }

    private static func open(_ path: String) -> Bool {
        NSWorkspace.shared.open(URL(fileURLWithPath: path))
    }
}

/// Presses keys on behalf of the user.
@MainActor
private enum Keyboard {
    static func press(_ character: String, _ flags: CGEventFlags = .maskCommand) -> Bool {
        guard let code = keyCode(for: character),
              let down = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: true),
              let up = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: false) else { return false }
        // Set exactly, so a key held down at that moment does not change the shortcut.
        down.flags = flags
        up.flags = flags
        TrackpadMonitor.shared.willPressKeys()
        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
        return true
    }

    /// The media keys are not ordinary keys: they travel as system events.
    static func pressMedia(_ key: Int) -> Bool {
        for (state, flags) in [(0xA, UInt(0xA00)), (0xB, UInt(0xB00))] {  // down, up
            let event = NSEvent.otherEvent(with: .systemDefined, location: .zero,
                                           modifierFlags: NSEvent.ModifierFlags(rawValue: flags),
                                           timestamp: 0, windowNumber: 0, context: nil,
                                           subtype: 8, data1: key << 16 | state << 8, data2: -1)
            guard let event = event?.cgEvent else { return false }
            event.post(tap: .cghidEventTap)
        }
        return true
    }

    /// The key that types this letter together with Command. It depends on the
    /// layout: the key that is Z on one keyboard is W on another, and Undo must
    /// never become Close Window. nil, rather than a guess, when it is not found.
    private static func keyCode(for character: String) -> CGKeyCode? {
        guard let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
              let property = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return nil }
        let data = Unmanaged<CFData>.fromOpaque(property).takeUnretainedValue() as Data
        return data.withUnsafeBytes { buffer -> CGKeyCode? in
            guard let layout = buffer.bindMemory(to: UCKeyboardLayout.self).baseAddress else { return nil }
            for code in UInt16(0)..<128 {
                var deadKeys: UInt32 = 0
                var length = 0
                var typed = [UniChar](repeating: 0, count: 4)
                let status = UCKeyTranslate(layout, code, UInt16(kUCKeyActionDown), UInt32(cmdKey >> 8),
                                            UInt32(LMGetKbdType()), OptionBits(1 << kUCKeyTranslateNoDeadKeysBit),
                                            &deadKeys, 4, &length, &typed)
                if status == noErr, length > 0,
                   String(utf16CodeUnits: typed, count: length).lowercased() == character { return code }
            }
            return nil
        }
    }
}

/// The Accessibility permission, which macOS asks for before an app may press keys.
@MainActor
final class KeyPermission: ObservableObject {
    static let shared = KeyPermission()
    @Published private(set) var granted = AXIsProcessTrusted()
    private var timer: Timer?

    /// macOS does not say when the permission changes, so it is checked while the settings are open.
    func watch(_ on: Bool) {
        timer?.invalidate()
        timer = nil
        guard on else { return }
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in
            MainActor.assumeIsolated { KeyPermission.shared.refresh() }
        }
    }

    private func refresh() {
        let now = AXIsProcessTrusted()
        if now { UserDefaults.standard.set(true, forKey: "accessibilityGranted") }
        if now != granted { granted = now }
    }

    func request() {
        // Slidge is not signed with a developer certificate, so after an update
        // macOS keeps showing the old permission as on but no longer honours
        // it. Removing Slidge's own entry lets it be granted again.
        if UserDefaults.standard.bool(forKey: "accessibilityGranted"), !AXIsProcessTrusted(),
           let bundle = Bundle.main.bundleIdentifier {
            let reset = Process()
            reset.executableURL = URL(fileURLWithPath: "/usr/bin/tccutil")
            reset.arguments = ["reset", "Accessibility", bundle]
            do { try reset.run(); reset.waitUntilExit() } catch {
                NSLog("Slidge: could not reset the permission: \(error.localizedDescription)")
            }
            UserDefaults.standard.removeObject(forKey: "accessibilityGranted")
        }
        let prompt = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([prompt: true] as CFDictionary)
        refresh()
    }
}

import Carbon.HIToolbox

/// Global keyboard shortcuts. They work while another app is in front, and the
/// Carbon hotkey API needs no extra permission.
@MainActor
final class HotKeys {
    enum Shortcut: UInt32 {
        /// Control + Option + S: pause or resume Slidge.
        case pause = 1
        /// Control + Option + M: mute or unmute the volume.
        case mute = 2

        var key: UInt32 {
            switch self {
            case .pause: UInt32(kVK_ANSI_S)
            case .mute: UInt32(kVK_ANSI_M)
            }
        }
    }

    private var actions: [UInt32: () -> Void] = [:]
    private var refs: [EventHotKeyRef] = []
    private var installed = false

    func register(_ shortcut: Shortcut, action: @escaping () -> Void) {
        install()
        actions[shortcut.rawValue] = action
        var ref: EventHotKeyRef?
        let id = EventHotKeyID(signature: OSType(0x534C_4447), id: shortcut.rawValue)  // "SLDG"
        let modifiers = UInt32(controlKey | optionKey)
        if RegisterEventHotKey(shortcut.key, modifiers, id, GetApplicationEventTarget(), 0, &ref) == noErr, let ref {
            refs.append(ref)
        }
    }

    private func install() {
        guard !installed else { return }
        installed = true
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let userData = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(GetApplicationEventTarget(), { _, event, userData -> OSStatus in
            guard let event, let userData else { return OSStatus(eventNotHandledErr) }
            var id = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
            let keys = Unmanaged<HotKeys>.fromOpaque(userData).takeUnretainedValue()
            DispatchQueue.main.async { MainActor.assumeIsolated { keys.fire(id.id) } }
            return noErr
        }, 1, &spec, userData, nil)
    }

    private func fire(_ id: UInt32) { actions[id]?() }
}

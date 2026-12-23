import AppKit
import AudioToolbox
import CPrivate

/// Reads and writes one system level. Safe to call from any thread.
protocol LevelControl: Sendable {
    /// nil when the current output or display cannot be adjusted.
    func read() -> Double?
    func write(_ value: Double)
}

struct BrightnessControl: LevelControl {
    /// The built-in display, when this Mac has one.
    private var builtIn: CGDirectDisplayID? {
        var ids = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(16, &ids, &count) == .success else { return nil }
        return ids.prefix(Int(count)).first { CGDisplayIsBuiltin($0) != 0 }
    }

    /// The built-in display when there is one, otherwise the main display.
    private var display: CGDirectDisplayID { builtIn ?? CGMainDisplayID() }

    /// Reads the built-in display (or an Apple display on a Mac without one),
    /// and refreshes the external monitors' values so that the changes that
    /// follow start from where they really are.
    func read() -> Double? {
        var external: Float = 0
        let externalOK = SLExternalBrightnessRefresh(&external)
        var value: Float = 0
        if SLBrightnessAvailable(display), SLBrightnessGet(display, &value) { return Double(value) }
        return externalOK ? Double(external) : nil
    }

    /// The display macOS can dim itself moves to the new value. External
    /// monitors move by the same amount, so each one keeps its own relative
    /// brightness. Without such a display, the monitors take the value as it is.
    func write(_ value: Double) {
        var before: Float = 0
        if SLBrightnessAvailable(display), SLBrightnessGet(display, &before), SLBrightnessSet(display, Float(value)) {
            _ = SLExternalBrightnessShift(Float(value) - before)
        } else {
            _ = SLExternalBrightnessSet(Float(value))
        }
    }

    /// Monitors were plugged in or out, or the Mac woke up: the DDC channels
    /// that were open may be gone, so they are looked for again.
    static func displaysChanged() { SLExternalBrightnessInvalidate() }
}

struct VolumeControl: LevelControl {
    private static func address(_ selector: AudioObjectPropertySelector,
                                _ scope: AudioObjectPropertyScope = kAudioDevicePropertyScopeOutput) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    private var device: AudioDeviceID? {
        var a = Self.address(kAudioHardwarePropertyDefaultOutputDevice, kAudioObjectPropertyScopeGlobal)
        var id = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        let status = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &a, 0, nil, &size, &id)
        return status == noErr && id != 0 ? id : nil
    }

    private func settable(_ id: AudioDeviceID, _ a: inout AudioObjectPropertyAddress) -> Bool {
        var can = DarwinBoolean(false)
        return AudioObjectHasProperty(id, &a) && AudioObjectIsPropertySettable(id, &a, &can) == noErr && can.boolValue
    }

    func read() -> Double? {
        guard let id = device else { return nil }
        var a = Self.address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume)
        guard settable(id, &a) else { return nil }
        var volume: Float32 = 0
        var size = UInt32(MemoryLayout<Float32>.size)
        guard AudioObjectGetPropertyData(id, &a, 0, nil, &size, &volume) == noErr else { return nil }
        return isMuted(id) ? 0 : Double(volume)
    }

    func write(_ value: Double) {
        guard let id = device else { return }
        var a = Self.address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume)
        var volume = Float32(value)
        AudioObjectSetPropertyData(id, &a, 0, nil, UInt32(MemoryLayout<Float32>.size), &volume)
        if value > 0, isMuted(id) { setMuted(id, false) }
    }

    /// Mutes the output, or unmutes it. Does nothing on outputs without a mute switch.
    func toggleMute() {
        guard let id = device else { return }
        setMuted(id, !isMuted(id))
    }

    private func isMuted(_ id: AudioDeviceID) -> Bool {
        var a = Self.address(kAudioDevicePropertyMute)
        guard AudioObjectHasProperty(id, &a) else { return false }
        var muted: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectGetPropertyData(id, &a, 0, nil, &size, &muted) == noErr && muted != 0
    }

    private func setMuted(_ id: AudioDeviceID, _ muted: Bool) {
        var a = Self.address(kAudioDevicePropertyMute)
        guard settable(id, &a) else { return }
        var value: UInt32 = muted ? 1 : 0
        AudioObjectSetPropertyData(id, &a, 0, nil, UInt32(MemoryLayout<UInt32>.size), &value)
    }
}

/// Applies only the newest value. The trackpad reports over 100 frames a
/// second, faster than some audio devices and displays accept changes.
final class CoalescingWriter: @unchecked Sendable {
    private let queue = DispatchQueue(label: "slidge.writer", qos: .userInteractive)
    private let lock = NSLock()
    private var pending: (LevelControl, Double)?

    func write(_ value: Double, to control: LevelControl) {
        lock.lock()
        let idle = pending == nil
        pending = (control, value)
        lock.unlock()
        guard idle else { return }
        queue.async { [self] in
            lock.lock()
            let next = pending
            pending = nil
            lock.unlock()
            if let (control, value) = next { control.write(value) }
        }
    }
}

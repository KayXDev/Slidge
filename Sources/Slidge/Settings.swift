import ServiceManagement
import SlidgeCore
import SwiftUI

enum Control: String, CaseIterable, Identifiable {
    case brightness, volume, none
    var id: String { rawValue }

    var title: String {
        switch self {
        case .brightness: return L("Brightness", "Brillo")
        case .volume: return L("Volume", "Volumen")
        case .none: return L("Nothing", "Nada")
        }
    }

    var symbol: String {
        switch self {
        case .brightness: return "sun.max.fill"
        case .volume: return "speaker.wave.3.fill"
        case .none: return "circle.slash"
        }
    }
}

enum HUDStyle: String, CaseIterable, Identifiable {
    case flow, wings
    var id: String { rawValue }
    var title: String {
        switch self {
        case .flow: return L("Drop", "Gota")
        case .wings: return L("Wings", "Alas")
        }
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB, red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255)
    }
}

final class Settings: ObservableObject {
    static let shared = Settings()
    private let store = UserDefaults.standard

    @Published var enabled: Bool { didSet { save("enabled", enabled) } }
    @Published var left: Control { didSet { save("left", left.rawValue) } }
    @Published var right: Control { didSet { save("right", right.rawValue) } }
    @Published var edgeWidth: Double { didSet { save("edgeWidth", edgeWidth) } }
    @Published var sensitivity: Double { didSet { save("sensitivity", sensitivity) } }
    @Published var haptics: Bool { didSet { save("haptics", haptics) } }
    @Published var freezeCursor: Bool { didSet { save("freezeCursor", freezeCursor) } }
    @Published var style: HUDStyle { didSet { save("style", style.rawValue) } }
    @Published var showPercent: Bool { didSet { save("showPercent", showPercent) } }
    @Published var brightnessTint: Tint { didSet { save("brightnessTint", brightnessTint.id) } }
    @Published var volumeTint: Tint { didSet { save("volumeTint", volumeTint.id) } }
    @Published var glow: Bool { didSet { save("glow", glow) } }
    @Published var menuBarIcon: Bool { didSet { save("menuBarIcon", menuBarIcon) } }
    @Published var hideInFullScreen: Bool { didSet { save("hideInFullScreen", hideInFullScreen) } }
    @Published var showLevelInMenuBar: Bool { didSet { save("showLevelInMenuBar", showLevelInMenuBar) } }

    @Published var buttonsEnabled: Bool { didSet { save("buttonsEnabled", buttonsEnabled) } }
    /// What each button along the top does, from left to right. Always `buttonSlots` long.
    @Published private(set) var buttons: [PadAction] { didSet { save("buttons", buttons.map(\.rawValue)) } }

    static let buttonSlots = 5
    private static let defaultButtons: [PadAction] = [.copy, .paste, .undo, .screenshot, .playPause]

    /// Called after any change that the gesture thread needs to know about.
    var onChange: (() -> Void)?

    private init() {
        store.register(defaults: [
            "enabled": true, "left": "brightness", "right": "volume",
            "edgeWidth": 0.09, "sensitivity": 1.0, "haptics": true, "freezeCursor": true,
            "style": "flow", "showPercent": true, "glow": true, "menuBarIcon": true,
            "hideInFullScreen": true, "showLevelInMenuBar": false,
            // Off until asked for: pressing keys needs a permission, and the slides need none.
            "buttonsEnabled": false,
        ])
        enabled = store.bool(forKey: "enabled")
        left = Control(rawValue: store.string(forKey: "left") ?? "") ?? .brightness
        right = Control(rawValue: store.string(forKey: "right") ?? "") ?? .volume
        edgeWidth = min(0.2, max(0.04, store.double(forKey: "edgeWidth")))
        sensitivity = min(2, max(0.4, store.double(forKey: "sensitivity")))
        haptics = store.bool(forKey: "haptics")
        freezeCursor = store.bool(forKey: "freezeCursor")
        style = HUDStyle(rawValue: store.string(forKey: "style") ?? "") ?? .flow
        showPercent = store.bool(forKey: "showPercent")
        brightnessTint = Tint(id: store.string(forKey: "brightnessTint") ?? "") ?? .orange
        volumeTint = Tint(id: store.string(forKey: "volumeTint") ?? "") ?? .blue
        glow = store.bool(forKey: "glow")
        menuBarIcon = store.bool(forKey: "menuBarIcon")
        hideInFullScreen = store.bool(forKey: "hideInFullScreen")
        showLevelInMenuBar = store.bool(forKey: "showLevelInMenuBar")
        buttonsEnabled = store.bool(forKey: "buttonsEnabled")
        let saved = (store.stringArray(forKey: "buttons") ?? []).map { PadAction(rawValue: $0) ?? PadAction.none }
        buttons = saved.count == Self.buttonSlots ? saved : Self.defaultButtons
    }

    private func save(_ key: String, _ value: Any) {
        store.set(value, forKey: key)
        onChange?()
    }

    /// Whether any button needs the permission to press keys.
    var buttonsPressKeys: Bool { buttons.contains(where: \.needsPermission) }

    /// Choosing an action that another button already has swaps the two.
    func setButton(_ index: Int, to action: PadAction) {
        var next = buttons
        if action != .none, let other = next.firstIndex(of: action) { next[other] = next[index] }
        next[index] = action
        buttons = next
    }

    func colors(for control: Control) -> [Color] {
        switch control {
        case .brightness: return brightnessTint.colors
        case .volume: return volumeTint.colors
        case .none: return [.gray.opacity(0.5), .gray]
        }
    }

    var gestureConfig: GestureConfig {
        var c = GestureConfig()
        c.edgeWidth = edgeWidth
        c.sensitivity = sensitivity
        c.leftEnabled = left != .none
        c.rightEnabled = right != .none
        c.buttonCount = buttonsEnabled ? buttons.count : 0
        return c
    }

    var launchAtLogin: Bool {
        get { SMAppService.mainApp.status == .enabled }
        set {
            objectWillChange.send()
            do {
                if newValue { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            } catch {
                NSLog("Slidge: launch at login failed: \(error.localizedDescription)")
            }
        }
    }
}

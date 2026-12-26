import AppKit
import SwiftUI

/// The colour of one level: a ready-made gradient or any colour you pick.
struct Tint: Equatable, Identifiable {
    /// A preset name, or "#RRGGBB" for a custom colour. This is what is saved.
    let id: String
    /// From the low end of the bar to the high end.
    let colors: [Color]

    private init(_ id: String, _ low: UInt32, _ high: UInt32) {
        self.id = id
        colors = [Color(hex: low), Color(hex: high)]
    }

    static let orange = Tint("orange", 0xFF8A3D, 0xFFE27A)
    static let blue = Tint("blue", 0x5B6CFF, 0x7FE0FF)
    static let red = Tint("red", 0xFF3B4E, 0xFF9F8A)
    static let purple = Tint("purple", 0x8A4DFF, 0xD3A8FF)
    static let green = Tint("green", 0x1FBF75, 0xA4F5B4)
    static let white = Tint("white", 0xB9BECB, 0xFFFFFF)
    static let presets = [orange, red, Tint("pink", 0xFF4D9A, 0xFFB0D6), purple, blue, green, white]

    var isCustom: Bool { id.hasPrefix("#") }

    init?(id: String) {
        if let preset = Self.presets.first(where: { $0.id == id }) {
            self = preset
        } else if id.hasPrefix("#"), id.count == 7, let hex = UInt32(id.dropFirst(), radix: 16) {
            self.init(id, hex, Self.lighter(hex))
        } else {
            return nil
        }
    }

    init(custom color: Color) {
        let c = NSColor(color).usingColorSpace(.sRGB) ?? .white
        var rgb = [c.redComponent, c.greenComponent, c.blueComponent].map { Double(min(1, max(0, $0))) }
        // The bar sits on black, so very dark colours are lifted until they show.
        let peak = rgb.max() ?? 0
        let floor = 0.45
        if peak < floor { rgb = peak < 0.01 ? [floor, floor, floor] : rgb.map { $0 * floor / peak } }
        let hex = rgb.reduce(UInt32(0)) { $0 << 8 | UInt32(($1 * 255).rounded()) }
        self.init(String(format: "#%06X", hex), hex, Self.lighter(hex))
    }

    private static func lighter(_ hex: UInt32) -> UInt32 {
        [16, 8, 0].reduce(UInt32(0)) { result, shift in
            let channel = Double(hex >> UInt32(shift) & 255)
            return result << 8 | UInt32((channel + (255 - channel) * 0.5).rounded())
        }
    }
}

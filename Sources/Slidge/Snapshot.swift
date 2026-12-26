import AppKit
import SlidgeCore
import SwiftUI

/// `Slidge --snapshot <folder>` draws the interface to PNG files and quits.
/// The build uses it to check that everything still renders.
@MainActor
enum Snapshot {
    static func run(into folder: String) {
        let dir = URL(fileURLWithPath: folder, isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let settings = Settings.shared

        for (style, control, value) in [(HUDStyle.flow, Control.brightness, 0.7), (.flow, .volume, 0.45), (.wings, .volume, 0.8)] {
            settings.style = style
            let model = HUDModel()
            model.control = control
            model.value = value
            draw(model, dir.appendingPathComponent("hud-\(style.rawValue)-\(control.rawValue).png"))
        }
        settings.style = .flow

        let buttons = HUDModel()
        buttons.menu = ButtonMenu(actions: settings.buttons, selected: 1)
        draw(buttons, dir.appendingPathComponent("hud-buttons.png"))
        let hadButtons = settings.buttonsEnabled
        settings.buttonsEnabled = true

        let live = LiveContacts()
        live.contacts = [Contact(id: 1, x: 0.955, y: 0.62)]
        live.deviceCount = 1
        NSApp.setActivationPolicy(.regular)
        let window = AppDelegate.makeWindow(settings: settings, live: live)
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            if let view = window.contentView, let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
                view.cacheDisplay(in: view.bounds, to: rep)
                write(rep, dir.appendingPathComponent("settings.png"))
            }
            settings.buttonsEnabled = hadButtons
            exit(0)
        }
    }

    private static func draw(_ model: HUDModel, _ url: URL) {
        model.open = true
        let view = HUDView(model: model, settings: .shared)
            .frame(width: 560, height: 150)
            .background(LinearGradient(colors: [Color(hex: 0x39407A), Color(hex: 0xB26A8C)], startPoint: .topLeading, endPoint: .bottomTrailing))
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        if let image = renderer.cgImage { write(NSBitmapImageRep(cgImage: image), url) }
    }

    private static func write(_ rep: NSBitmapImageRep, _ url: URL) {
        try? rep.representation(using: .png, properties: [:])?.write(to: url)
    }
}

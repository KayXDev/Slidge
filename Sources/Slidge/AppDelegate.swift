import AppKit
import Combine
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuDelegate {
    private let settings = Settings.shared
    private let monitor = TrackpadMonitor.shared
    private let hud = HUDController()
    private let live = LiveContacts()
    private var window: NSWindow?
    private var statusItem: NSStatusItem?
    private var updateSink: AnyCancellable?
    private var levelClear: Task<Void, Never>?
    private let hotKeys = HotKeys()

    func applicationDidFinishLaunching(_ notification: Notification) {
        if let i = CommandLine.arguments.firstIndex(of: "--snapshot"), i + 1 < CommandLine.arguments.count {
            Snapshot.run(into: CommandLine.arguments[i + 1])
            return
        }
        NSApp.mainMenu = makeMainMenu()

        monitor.onUpdate = { [weak self] in self?.handle($0) }
        monitor.onContacts = { [weak self] in self?.live.contacts = $0 }
        monitor.onDevices = { [weak self] in self?.live.deviceCount = $0 }
        settings.onChange = { [weak self] in self?.settingsChanged() }
        settingsChanged()
        monitor.start()
        UpdateChecker.shared.checkIfDue()

        // External monitors are looked for again when they may have changed.
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
                                               object: nil, queue: .main) { _ in BrightnessControl.displaysChanged() }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification,
                                                          object: nil, queue: .main) { _ in BrightnessControl.displaysChanged() }

        hotKeys.register(.pause) { [weak self] in self?.settings.enabled.toggle() }
        hotKeys.register(.mute) { [weak self] in self?.toggleMute() }

        if UpdateChecker.fakeVersion != nil {
            openSettings()
        } else if !UserDefaults.standard.bool(forKey: "launchedBefore") {
            UserDefaults.standard.set(true, forKey: "launchedBefore")
            openSettings()
            Task {
                try? await Task.sleep(for: .milliseconds(800))
                hud.demo()
            }
        }
    }

    /// Opening the app again is how you reach the settings when the menu bar
    /// icon is hidden.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        openSettings()
        return false
    }

    func applicationWillTerminate(_ notification: Notification) { monitor.stop() }

    // MARK: Slides

    private func handle(_ update: SlideUpdate) {
        hud.stopDemo()
        switch update {
        case let .level(control, level):
            hud.show(control, value: level.value, overshoot: level.overshoot)
            showInMenuBar(control, value: level.value)
        case let .unavailable(control):
            hud.show(control, value: 0, overshoot: 0, available: false)
            showInMenuBar(control, value: nil)
        case .ended:
            hud.dismiss()
        case let .buttons(actions, selected):
            hud.showButtons(actions, selected: selected)
        case .run(.mute):
            toggleMute()
        case let .run(action):
            hud.finish(action.run())
        case .dismissed:
            hud.dismiss(after: 0)
        }
    }

    /// Mutes or unmutes, and shows the result in the notch so the shortcut is not silent.
    private func toggleMute() {
        let volume = VolumeControl()
        volume.toggleMute()
        let level = volume.read()
        hud.stopDemo()
        hud.show(.volume, value: level ?? 0, overshoot: 0, available: level != nil)
        hud.dismiss()
    }

    /// Shows the level next to the menu bar icon, and clears it a moment after the last change.
    private func showInMenuBar(_ control: Control, value: Double?) {
        guard settings.showLevelInMenuBar, let item = statusItem, let button = item.button else { return }
        // Without the icon there is no space to keep apart from it.
        let gap = settings.menuBarIcon ? " " : ""
        button.title = gap + (value.map { "\(Int(($0 * 100).rounded()))%" } ?? "—")
        item.isVisible = true
        levelClear?.cancel()
        levelClear = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled, let self else { return }
            self.statusItem?.button?.title = ""
            self.statusItem?.isVisible = self.settings.menuBarIcon
        }
    }

    private func settingsChanged() {
        monitor.apply(settings)
        let wanted = settings.menuBarIcon || settings.showLevelInMenuBar
        if wanted, statusItem == nil {
            // Variable length: a square item has no room for the level next to the icon.
            let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
            item.button?.toolTip = "Slidge"
            item.button?.imagePosition = .imageLeading
            item.button?.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
            let menu = NSMenu()
            menu.delegate = self
            item.menu = menu
            statusItem = item
        } else if !wanted, let item = statusItem {
            NSStatusBar.system.removeStatusItem(item)
            statusItem = nil
        }
        guard let item = statusItem else { return }
        // With only "Level in menu bar" on, the item appears while you slide and nothing is left behind.
        item.button?.image = settings.menuBarIcon ? Self.menuBarImage() : nil
        if !settings.showLevelInMenuBar { item.button?.title = "" }
        item.isVisible = settings.menuBarIcon || !(item.button?.title.isEmpty ?? true)
        item.button?.appearsDisabled = !settings.enabled
    }

    // MARK: Menus

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        if let version = UpdateChecker.currentVersion {
            // No action, so it is shown dimmed: it only says which version this is.
            menu.addItem(withTitle: "Slidge \(version)", action: nil, keyEquivalent: "")
        }
        if let title = UpdateChecker.shared.menuTitle {
            menu.addItem(withTitle: title, action: #selector(openUpdate), keyEquivalent: "").target = self
            menu.addItem(.separator())
        }
        let toggle = menu.addItem(withTitle: L("Enabled", "Activado"), action: #selector(toggleEnabled), keyEquivalent: "")
        toggle.target = self
        toggle.state = settings.enabled ? .on : .off
        menu.addItem(.separator())
        menu.addItem(withTitle: L("Settings…", "Ajustes…"), action: #selector(openSettings), keyEquivalent: ",").target = self
        menu.addItem(withTitle: L("Quit Slidge", "Salir de Slidge"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    }

    private func makeMainMenu() -> NSMenu {
        let main = NSMenu(), item = NSMenuItem(), menu = NSMenu()
        menu.addItem(withTitle: L("Close Window", "Cerrar ventana"), action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        menu.addItem(withTitle: L("Quit Slidge", "Salir de Slidge"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        item.submenu = menu
        main.addItem(item)
        return main
    }

    @objc private func toggleEnabled() { settings.enabled.toggle() }

    @objc private func openUpdate() {
        if let release = UpdateChecker.shared.available { NSWorkspace.shared.open(release.page) }
    }

    /// The logo reduced to one colour: a trackpad with two levels.
    static func menuBarImage() -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            NSColor.black.set()
            let pad = NSBezierPath(roundedRect: NSRect(x: 1.75, y: 2.75, width: 14.5, height: 12.5), xRadius: 3.5, yRadius: 3.5)
            pad.lineWidth = 1.5
            pad.stroke()
            NSBezierPath(roundedRect: NSRect(x: 4.75, y: 5.5, width: 2, height: 3.5), xRadius: 1, yRadius: 1).fill()
            NSBezierPath(roundedRect: NSRect(x: 11.25, y: 5.5, width: 2, height: 7), xRadius: 1, yRadius: 1).fill()
            return true
        }
        image.isTemplate = true
        return image
    }

    // MARK: Settings window

    @objc func openSettings() {
        if window == nil {
            window = Self.makeWindow(settings: settings, live: live,
                                     onColor: { [weak self] in self?.hud.preview($0) },
                                     onDemo: { [weak self] in self?.hud.demo() })
            window?.delegate = self
            window?.center()
            // The update banner appears after the window is up, so grow the window to fit it.
            updateSink = UpdateChecker.shared.objectWillChange
                .receive(on: RunLoop.main)
                .sink { [weak self] _ in self?.fitWindow() }
        }
        UpdateChecker.shared.checkIfDue()
        monitor.setStreaming(true)
        KeyPermission.shared.watch(true)
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    /// Resizes the settings window to its content, keeping its top edge in place.
    private func fitWindow() {
        guard let window, let content = window.contentView else { return }
        let height = content.fittingSize.height
        guard abs(content.frame.height - height) > 0.5 else { return }
        let top = window.frame.maxY
        window.setContentSize(NSSize(width: content.fittingSize.width, height: height))
        window.setFrameTopLeftPoint(NSPoint(x: window.frame.minX, y: top))
    }

    static func makeWindow(settings: Settings, live: LiveContacts,
                           onColor: @escaping (Control) -> Void = { _ in }, onDemo: @escaping () -> Void = {}) -> NSWindow {
        let host = NSHostingView(rootView: SettingsView(settings: settings, live: live,
                                                         onColor: onColor, onDemo: onDemo))
        host.safeAreaRegions = []
        let w = TopAnchoredWindow(contentRect: CGRect(origin: .zero, size: host.fittingSize),
                         styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView], backing: .buffered, defer: false)
        w.title = "Slidge"
        w.titleVisibility = .hidden
        w.titlebarAppearsTransparent = true
        w.isMovableByWindowBackground = true
        w.isReleasedWhenClosed = false
        w.appearance = NSAppearance(named: .darkAqua)
        w.backgroundColor = NSColor(red: 0.055, green: 0.059, blue: 0.075, alpha: 1)
        w.contentView = host
        return w
    }

    func windowWillClose(_ notification: Notification) {
        monitor.setStreaming(false)
        KeyPermission.shared.watch(false)
        live.contacts = []
        live.editingButton = nil
        NSApp.setActivationPolicy(.accessory)
    }
}

/// Grows and shrinks downwards. AppKit keeps the bottom edge in place when the
/// content changes size, so the update banner appearing or closing would move
/// the whole window up or down; this keeps the title bar where it is.
final class TopAnchoredWindow: NSWindow {
    override func setFrame(_ frameRect: NSRect, display flag: Bool) {
        var rect = frameRect
        if isVisible, rect.height != frame.height, rect.minY == frame.minY {
            rect.origin.y = frame.maxY - rect.height
        }
        super.setFrame(rect, display: flag)
    }
}

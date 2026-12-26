import AppKit
import SlidgeCore
import SwiftUI

struct NotchMetrics: Equatable {
    var width: CGFloat
    var height: CGFloat
    var hasNotch: Bool

    init(width: CGFloat, height: CGFloat, hasNotch: Bool) {
        self.width = width; self.height = height; self.hasNotch = hasNotch
    }

    init(screen: NSScreen) {
        if screen.safeAreaInsets.top > 0, let l = screen.auxiliaryTopLeftArea, let r = screen.auxiliaryTopRightArea {
            width = screen.frame.width - l.width - r.width
            height = screen.safeAreaInsets.top
            hasNotch = true
        } else {
            width = 180
            height = 0
            hasNotch = false
        }
    }
}

/// The row of buttons, and how the chosen one went once the finger lifted.
struct ButtonMenu: Equatable {
    var actions: [PadAction]
    var selected: Int
    var outcome: PadAction.Outcome?
    var current: PadAction { actions.indices.contains(selected) ? actions[selected] : PadAction.none }
}

final class HUDModel: ObservableObject {
    /// When set, the notch shows the buttons instead of a level.
    @Published var menu: ButtonMenu?
    @Published var control = Control.brightness
    @Published var value = 0.5
    @Published var stretch = 0.0
    @Published var available = true
    @Published var open = false
    @Published var notch = NotchMetrics(width: 190, height: 32, hasNotch: true)
}

/// The notch silhouette: small outward curves where it meets the top of the
/// screen, large rounded corners at the bottom.
struct NotchShape: Shape {
    var topRadius: CGFloat
    var bottomRadius: CGFloat

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { .init(topRadius, bottomRadius) }
        set { topRadius = newValue.first; bottomRadius = newValue.second }
    }

    func path(in r: CGRect) -> Path {
        let t = max(0, min(topRadius, r.height / 2, r.width / 4))
        let b = max(0, min(bottomRadius, r.height - t, (r.width - 2 * t) / 2))
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY))
        p.addQuadCurve(to: CGPoint(x: r.minX + t, y: r.minY + t), control: CGPoint(x: r.minX + t, y: r.minY))
        p.addLine(to: CGPoint(x: r.minX + t, y: r.maxY - b))
        p.addQuadCurve(to: CGPoint(x: r.minX + t + b, y: r.maxY), control: CGPoint(x: r.minX + t, y: r.maxY))
        p.addLine(to: CGPoint(x: r.maxX - t - b, y: r.maxY))
        p.addQuadCurve(to: CGPoint(x: r.maxX - t, y: r.maxY - b), control: CGPoint(x: r.maxX - t, y: r.maxY))
        p.addLine(to: CGPoint(x: r.maxX - t, y: r.minY + t))
        p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.minY), control: CGPoint(x: r.maxX - t, y: r.minY))
        p.closeSubpath()
        return p
    }
}

struct HUDView: View {
    @ObservedObject var model: HUDModel
    @ObservedObject var settings: Settings

    private static let spring = Animation.spring(response: 0.38, dampingFraction: 0.74)
    private static let follow = Animation.interactiveSpring(response: 0.16, dampingFraction: 0.86)

    private var size: CGSize {
        let n = model.notch
        guard model.open else { return CGSize(width: n.width, height: n.height) }
        if let menu = model.menu {
            return CGSize(width: max(n.width + 60, ButtonMenuView.width(menu.actions.count) + 64), height: n.height + 88)
        }
        let pull = CGFloat(model.stretch)
        switch settings.style {
        case .flow:
            return CGSize(width: max(n.width + 110, 300) - abs(pull) * 10, height: n.height + 54 + abs(pull) * 16)
        case .wings:
            return CGSize(width: n.width + 168 + abs(pull) * 22, height: max(n.height, 32) + 12)
        }
    }

    var body: some View {
        let shape = NotchShape(topRadius: model.open ? 10 : 5, bottomRadius: model.open ? 24 : 10)
        ZStack(alignment: .bottom) {
            shape.fill(.black)
            content
                .opacity(model.open ? 1 : 0)
                .scaleEffect(model.open ? 1 : 0.8, anchor: .top)
                .blur(radius: model.open ? 0 : 6)
        }
        .frame(width: size.width, height: size.height)
        .clipShape(shape)
        .background {
            if settings.glow {
                shape.fill(colors[0])
                    .blur(radius: 22)
                    .opacity(model.open ? (model.menu == nil ? 0.2 + 0.3 * model.value : 0.4) : 0)
            }
        }
        // Without a notch there is nothing to hide behind, so it fades as well.
        .opacity(model.open || model.notch.hasNotch ? 1 : 0)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .animation(Self.spring, value: model.open)
        .animation(Self.spring, value: model.control)
        .animation(Self.spring, value: model.menu)
        .animation(Self.follow, value: model.value)
        .animation(Self.spring, value: model.stretch)
        .accessibilityHidden(true)
    }

    @ViewBuilder private var content: some View {
        if let menu = model.menu {
            ButtonMenuView(menu: menu, glow: settings.glow).frame(height: 88)
        } else {
            levelContent
        }
    }

    @ViewBuilder private var levelContent: some View {
        switch settings.style {
        case .flow:
            HStack(spacing: 12) {
                icon.frame(width: 26)
                bar.frame(height: 10)
                if settings.showPercent { percent.frame(width: 44, alignment: .trailing) }
            }
            .padding(.horizontal, 28)
            .frame(height: 54)
        case .wings:
            VStack(spacing: 0) {
                HStack {
                    icon.frame(width: 60)
                    Spacer()
                    if settings.showPercent { percent.frame(width: 60) }
                }
                .padding(.horizontal, 12)
                .frame(height: max(model.notch.height, 32))
                bar.frame(height: 4).padding(.horizontal, 28).padding(.bottom, 8)
            }
        }
    }

    private var colors: [Color] { model.menu?.current.tint.colors ?? settings.colors(for: model.control) }

    private var icon: some View {
        Image(systemName: symbol, variableValue: model.control == .volume ? model.value : 1)
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(LinearGradient(colors: colors, startPoint: .bottom, endPoint: .top))
            .contentTransition(.symbolEffect(.replace))
            .rotationEffect(.degrees(model.control == .brightness ? model.value * 90 : 0))
            .scaleEffect(0.86 + 0.22 * model.value)
    }

    private var symbol: String {
        switch model.control {
        case .brightness: return model.value < 0.35 ? "sun.min.fill" : "sun.max.fill"
        case .volume: return !model.available || model.value == 0 ? "speaker.slash.fill" : "speaker.wave.3.fill"
        case .none: return "circle.slash"
        }
    }

    private var bar: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.14))
                Capsule()
                    .fill(LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing))
                    .frame(width: model.value <= 0 ? 0 : max(g.size.height, g.size.width * model.value))
                    .shadow(color: colors[1].opacity(settings.glow ? 0.6 : 0), radius: 5)
            }
        }
    }

    private var percent: some View {
        Text(model.available ? "\(Int((model.value * 100).rounded()))" : "—")
            .font(.system(size: 15, weight: .semibold, design: .rounded))
            .monospacedDigit()
            .foregroundStyle(.white)
            .contentTransition(.numericText(value: model.value))
    }
}

/// The buttons as a row of keys. A coloured key slides to the one under the finger.
struct ButtonMenuView: View {
    var menu: ButtonMenu
    var glow: Bool

    private static let key = CGSize(width: 52, height: 42)
    private static let gap: CGFloat = 8
    static func width(_ count: Int) -> CGFloat { CGFloat(count) * (key.width + gap) - gap }

    var body: some View {
        VStack(spacing: 8) {
            ZStack(alignment: .leading) {
                HStack(spacing: Self.gap) {
                    ForEach(menu.actions.indices, id: \.self) { _ in keyShape.fill(.white.opacity(0.09)).frame(width: Self.key.width) }
                }
                keyShape
                    .fill(LinearGradient(colors: colors, startPoint: .bottom, endPoint: .top))
                    .shadow(color: colors[0].opacity(glow ? 0.7 : 0), radius: 8)
                    .frame(width: Self.key.width)
                    .scaleEffect(menu.outcome == nil ? 1.06 : 1.14)
                    .offset(x: CGFloat(menu.selected) * (Self.key.width + Self.gap))
                HStack(spacing: Self.gap) {
                    ForEach(menu.actions.indices, id: \.self) { icon($0).frame(width: Self.key.width) }
                }
            }
            .frame(width: Self.width(menu.actions.count), height: Self.key.height)
            Text(label)
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(1)
                .contentTransition(.opacity)
        }
    }

    private var keyShape: RoundedRectangle { RoundedRectangle(cornerRadius: 13, style: .continuous) }
    private var colors: [Color] { menu.current.tint.colors }

    private func icon(_ index: Int) -> some View {
        let on = index == menu.selected
        return Image(systemName: on ? symbol : menu.actions[index].symbol)
            .font(.system(size: 18, weight: .semibold))
            .foregroundStyle(on ? Color.black.opacity(0.85) : Color.white.opacity(0.65))
            .contentTransition(.symbolEffect(.replace))
            .scaleEffect(on ? 1.1 : 1)
            // An empty slot stays blank until the finger is on it.
            .opacity(on || menu.actions[index] != .none ? 1 : 0)
    }

    private var symbol: String {
        switch menu.outcome {
        case nil: return menu.current.symbol
        case .done: return "checkmark"
        case .needsPermission: return "lock.fill"
        case .failed: return "exclamationmark"
        }
    }

    private var label: String {
        switch menu.outcome {
        case nil, .done: return menu.current.title
        case .needsPermission: return L("Allow it in Slidge's settings", "Falta el permiso: abre Slidge")
        case .failed: return L("Not available", "No disponible")
        }
    }
}

@MainActor
final class HUDController {
    static let canvas = CGSize(width: 560, height: 170)

    let model = HUDModel()
    private var panel: NSPanel?
    private var closeWork: DispatchWorkItem?
    private var hideWork: DispatchWorkItem?
    private var demoTask: Task<Void, Never>?
    /// Set when a full-screen app hid this slide, so the window list is not read
    /// again on every frame (over 100 a second) until the finger lifts.
    private var hiddenThisSlide = false

    private func makePanel() -> NSPanel {
        let p = NSPanel(contentRect: CGRect(origin: .zero, size: Self.canvas),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.ignoresMouseEvents = true
        p.hidesOnDeactivate = false
        p.isReleasedWhenClosed = false
        p.level = .screenSaver
        p.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        let host = NSHostingView(rootView: HUDView(model: model, settings: .shared))
        host.sizingOptions = []
        // The canvas touches the top of the screen: the notch is not a margin.
        host.safeAreaRegions = []
        p.contentView = host
        return p
    }

    private var screen: NSScreen? {
        NSScreen.screens.first { $0.safeAreaInsets.top > 0 } ?? NSScreen.main
    }

    /// True when a window on this display covers all of it, which is what a
    /// full-screen app or a full-screen video looks like.
    static func isCoveredByFullScreenWindow(_ screen: NSScreen) -> Bool {
        guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID else {
            return false
        }
        let display = CGDisplayBounds(number)
        let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
            as? [[String: Any]] ?? []
        return windows.contains { info in
            guard (info[kCGWindowLayer as String] as? Int) == 0,
                  (info[kCGWindowOwnerName as String] as? String) != "Window Server",
                  let boundsValue = info[kCGWindowBounds as String],
                  let bounds = CGRect(dictionaryRepresentation: boundsValue as! CFDictionary)
            else { return false }
            return bounds.width >= display.width - 1 && bounds.height >= display.height - 1
        }
    }

    func show(_ control: Control, value: Double, overshoot: Double, available: Bool = true) {
        if model.menu != nil { model.menu = nil }
        if model.control != control { model.control = control }
        if model.available != available { model.available = available }
        let stretch = tanh(overshoot * 4)
        if model.stretch != stretch { model.stretch = stretch }
        if model.value != value { model.value = value }
        present(hidesInFullScreen: Settings.shared.hideInFullScreen)
    }

    /// Shows the buttons. In full screen too: nobody can choose a button they do not see.
    func showButtons(_ actions: [PadAction], selected: Int) {
        let menu = ButtonMenu(actions: actions, selected: selected)
        if model.menu != menu { model.menu = menu }
        if model.stretch != 0 { model.stretch = 0 }
        present(hidesInFullScreen: false)
    }

    /// Shows how the chosen button went, and closes.
    func finish(_ outcome: PadAction.Outcome) {
        model.menu?.outcome = outcome
        dismiss(after: outcome == .done ? 0.6 : 2)
    }

    private func present(hidesInFullScreen: Bool) {
        closeWork?.cancel()
        hideWork?.cancel()
        hideWork = nil
        guard !model.open, !hiddenThisSlide else { return }

        guard let screen else { return }
        if hidesInFullScreen, Self.isCoveredByFullScreenWindow(screen) {
            hiddenThisSlide = true
            return
        }
        let p = panel ?? makePanel()
        panel = p
        model.notch = NotchMetrics(screen: screen)
        p.setFrame(CGRect(x: screen.frame.midX - Self.canvas.width / 2, y: screen.frame.maxY - Self.canvas.height,
                          width: Self.canvas.width, height: Self.canvas.height), display: true)
        p.orderFrontRegardless()
        // One turn later, so the closed state is drawn first and there is
        // something to animate from.
        DispatchQueue.main.async { self.model.open = true }
    }

    func dismiss(after delay: TimeInterval = 0.9) {
        hiddenThisSlide = false
        model.stretch = 0
        closeWork?.cancel()
        let close = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated { self?.close() }
        }
        closeWork = close
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: close)
    }

    private func close() {
        model.open = false
        let hide = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated { self?.panel?.orderOut(nil) }
        }
        hideWork = hide
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7, execute: hide)
    }

    /// Shows a colour that has just been chosen.
    func preview(_ control: Control) {
        stopDemo()
        show(control, value: 0.7, overshoot: 0)
        dismiss(after: 1.4)
    }

    /// Plays the animation without touching the real brightness or volume.
    func demo() {
        demoTask?.cancel()
        demoTask = Task { [weak self] in
            let start = Date()
            while !Task.isCancelled {
                let t = Date().timeIntervalSince(start)
                let actions = Settings.shared.buttonsEnabled ? Settings.shared.buttons : []
                guard let self, t < (actions.isEmpty ? 2.4 : 4.6) else { break }
                if t >= 2.4 {
                    self.showButtons(actions, selected: min(actions.count - 1, Int((t - 2.4) / 2.2 * Double(actions.count))))
                    try? await Task.sleep(for: .milliseconds(16))
                    continue
                }
                let control: Control = t < 1.2 ? .brightness : .volume
                let phase = (t < 1.2 ? t : t - 1.2) / 1.2
                self.show(control, value: 0.5 - 0.45 * cos(phase * .pi), overshoot: 0)
                try? await Task.sleep(for: .milliseconds(16))
            }
            if !Task.isCancelled { self?.dismiss() }
        }
    }

    /// A real slide takes over from the demo.
    func stopDemo() { demoTask?.cancel() }
}

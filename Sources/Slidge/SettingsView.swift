import SlidgeCore
import SwiftUI

final class LiveContacts: ObservableObject {
    @Published var contacts: [Contact] = []
    /// How many trackpads are connected right now.
    @Published var deviceCount = 0
    /// The button whose action is being chosen in the settings.
    @Published var editingButton: Int?
}

struct SettingsView: View {
    @ObservedObject var settings: Settings
    @ObservedObject var live: LiveContacts
    @ObservedObject private var updates = UpdateChecker.shared
    var onColor: (Control) -> Void
    var onDemo: () -> Void

    var body: some View {
        VStack(spacing: 18) {
            if let release = updates.banner {
                updateBanner(release)
            }
            header
            HStack(alignment: .center, spacing: 18) {
                EdgePicker(settings: settings, title: L("Left edge", "Lado izquierdo"), selection: $settings.left)
                TrackpadPreview(settings: settings, live: live)
                EdgePicker(settings: settings, title: L("Right edge", "Lado derecho"), selection: $settings.right)
            }
            // Both cards take the height of the taller one.
            HStack(alignment: .top, spacing: 14) {
                feelCard
                lookCard
            }
            .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 14) {
                TintCard(title: L("Brightness color", "Color del brillo"), tint: $settings.brightnessTint) { onColor(.brightness) }
                TintCard(title: L("Volume color", "Color del volumen"), tint: $settings.volumeTint) { onColor(.volume) }
            }
        }
        .padding(.horizontal, 26)
        .padding(.top, 40)
        .padding(.bottom, 24)
        .frame(width: 780)
        .background(LinearGradient(colors: [Color(hex: 0x1C1D24), Color(hex: 0x0E0F13)], startPoint: .top, endPoint: .bottom))
        .environment(\.colorScheme, .dark)
        .tint(Color(hex: 0x6C8CFF))
        .ignoresSafeArea()
    }

    private var header: some View {
        HStack(spacing: 14) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 54, height: 54)
            VStack(alignment: .leading, spacing: 2) {
                Text("Slidge").font(.system(size: 24, weight: .bold, design: .rounded))
                Text(status).font(.system(size: 12)).foregroundStyle(.secondary)
            }
            Spacer()
            Button(action: onDemo) { Label(L("Preview", "Ver animación"), systemImage: "play.fill") }
                .controlSize(.large)
            Toggle("", isOn: $settings.enabled).toggleStyle(.switch).labelsHidden()
                .accessibilityLabel(L("Enable Slidge", "Activar Slidge"))
        }
    }

    private func updateBanner(_ release: UpdateChecker.Release) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "arrow.down.circle.fill")
                .font(.system(size: 22))
                .foregroundStyle(Color(hex: 0x6C8CFF))
            VStack(alignment: .leading, spacing: 2) {
                Text(String(format: L("Slidge %@ is available", "Slidge %@ está disponible"), release.version))
                    .font(.system(size: 13, weight: .semibold))
                Text(L("Download it to get the latest changes.", "Descárgala para tener los últimos cambios."))
                    .font(.system(size: 12)).foregroundStyle(.secondary)
            }
            Spacer()
            Button(L("Download", "Descargar")) { NSWorkspace.shared.open(release.page) }
                .buttonStyle(.borderedProminent)
            Button { updates.dismiss() } label: { Image(systemName: "xmark") }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .accessibilityLabel(L("Dismiss", "Cerrar aviso"))
        }
        .padding(14)
        .background(Color(hex: 0x6C8CFF).opacity(0.16), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var status: String {
        if live.deviceCount == 0 { return L("No trackpad found", "No se encuentra ningún trackpad") }
        if !settings.enabled { return L("Paused", "En pausa") }
        return L("Slide one finger along an edge", "Desliza un dedo por un lateral")
    }

    private var feelCard: some View {
        Card(title: L("Behavior", "Comportamiento")) {
            SliderRow(title: L("Speed", "Velocidad"), value: $settings.sensitivity, range: 0.4...2,
                      label: String(format: "%.1f×", settings.sensitivity))
            SliderRow(title: L("Edge width", "Ancho del lateral"), value: $settings.edgeWidth, range: 0.04...0.2,
                      label: "\(Int((settings.edgeWidth * 100).rounded())) %")
            ToggleRow(title: L("Haptic ticks", "Vibración al deslizar"), isOn: $settings.haptics)
                .onChange(of: settings.haptics) { _, on in
                    if on { TrackpadMonitor.shared.click(strong: true) }
                }
            ToggleRow(title: L("Hold the cursor still", "Dejar quieto el cursor"), isOn: $settings.freezeCursor)
            ToggleRow(title: L("Buttons at the top", "Botones en la parte de arriba"), isOn: $settings.buttonsEnabled)
                .onChange(of: settings.buttonsEnabled) { _, on in
                    if on, settings.buttonsPressKeys, !KeyPermission.shared.granted { KeyPermission.shared.request() }
                }
            ToggleRow(title: L("Open at login", "Abrir al iniciar sesión"),
                      isOn: Binding(get: { settings.launchAtLogin }, set: { settings.launchAtLogin = $0 }))
        }
    }

    private var lookCard: some View {
        Card(title: L("Look", "Aspecto")) {
            HStack {
                Text(L("Animation", "Animación"))
                Spacer()
                Picker("", selection: $settings.style) {
                    ForEach(HUDStyle.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented).labelsHidden().frame(width: 150)
            }
            .frame(height: 24)
            ToggleRow(title: L("Show percentage", "Mostrar porcentaje"), isOn: $settings.showPercent)
            ToggleRow(title: L("Glow", "Resplandor"), isOn: $settings.glow)
            ToggleRow(title: L("Hide in full screen", "Ocultar en pantalla completa"), isOn: $settings.hideInFullScreen)
            ToggleRow(title: L("Menu bar icon", "Icono en la barra de menús"), isOn: $settings.menuBarIcon)
            ToggleRow(title: L("Level in menu bar", "Nivel en la barra de menús"), isOn: $settings.showLevelInMenuBar)
        }
    }
}

private struct Card<Content: View>: View {
    var title: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(.secondary)
            content
        }
        .font(.system(size: 13))
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

private struct TintCard: View {
    var title: String
    @Binding var tint: Tint
    var onChange: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(.secondary)
            swatches
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .animation(.snappy, value: tint)
        .onChange(of: tint) { onChange() }
    }

    private var swatches: some View {
        HStack(spacing: 8) {
            ForEach(Tint.presets) { preset in
                Button { tint = preset } label: {
                    Circle()
                        .fill(LinearGradient(colors: preset.colors, startPoint: .bottom, endPoint: .top))
                        .frame(width: 18, height: 18)
                        .padding(3)
                        .overlay(Circle().strokeBorder(.white, lineWidth: 1.5).opacity(tint == preset ? 1 : 0))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(preset.id)
                .accessibilityAddTraits(tint == preset ? .isSelected : [])
            }
            Spacer(minLength: 4)
            ColorPicker(L("Custom color", "Color a tu gusto"),
                        selection: Binding(get: { tint.colors[0] }, set: { tint = Tint(custom: $0) }),
                        supportsOpacity: false)
                .labelsHidden()
                .help(L("Custom color", "Color a tu gusto"))
        }
    }
}

private struct ToggleRow: View {
    var title: String
    @Binding var isOn: Bool

    var body: some View {
        HStack {
            Text(title)
            Spacer()
            Toggle(title, isOn: $isOn).toggleStyle(.switch).controlSize(.small).labelsHidden()
        }
        .frame(height: 22)
    }
}

private struct SliderRow: View {
    var title: String
    @Binding var value: Double
    var range: ClosedRange<Double>
    var label: String

    var body: some View {
        HStack(spacing: 10) {
            Text(title).frame(width: 112, alignment: .leading)
            Slider(value: $value, in: range).accessibilityLabel(title)
            Text(label).monospacedDigit().foregroundStyle(.secondary).frame(width: 40, alignment: .trailing)
        }
        .frame(height: 24)
    }
}

private struct EdgePicker: View {
    @ObservedObject var settings: Settings
    var title: String
    @Binding var selection: Control

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(.secondary)
            ForEach(Control.allCases) { control in
                let on = selection == control
                Button { withAnimation(.snappy) { selection = control } } label: {
                    HStack(spacing: 8) {
                        Image(systemName: control.symbol)
                            .foregroundStyle(on ? AnyShapeStyle(LinearGradient(colors: settings.colors(for: control), startPoint: .bottom, endPoint: .top))
                                                : AnyShapeStyle(.secondary))
                            .frame(width: 20)
                        Text(control.title).foregroundStyle(on ? .primary : .secondary)
                        Spacer(minLength: 0)
                    }
                    .font(.system(size: 13, weight: .medium))
                    .padding(.horizontal, 10)
                    .frame(height: 36)
                    .background(.white.opacity(on ? 0.12 : 0.04), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .frame(width: 138)
    }
}

/// A live picture of the trackpad: the strips, and your fingers on it.
private struct TrackpadPreview: View {
    @ObservedObject var settings: Settings
    @ObservedObject var live: LiveContacts
    @ObservedObject private var permission = KeyPermission.shared

    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 20, style: .continuous).fill(.white.opacity(0.06))
                strip(settings.left, g.size)
                strip(settings.right, g.size).offset(x: g.size.width * (1 - settings.edgeWidth))
                if settings.buttonsEnabled { buttonStrip(g.size) }
                ForEach(live.contacts, id: \.id) { c in
                    Circle().fill(.white.opacity(0.9))
                        .frame(width: 22, height: 22)
                        .shadow(color: .white.opacity(0.5), radius: 10)
                        .position(x: c.x * g.size.width, y: (1 - c.y) * g.size.height)
                        .transition(.opacity)
                        .allowsHitTesting(false)
                }
                if lacksPermission {
                    // Stays while you touch: clicking its button is a touch as well.
                    permissionNotice.frame(width: g.size.width, height: g.size.height)
                } else if live.contacts.isEmpty {
                    Text(hint)
                        .font(.system(size: 13)).foregroundStyle(.tertiary).multilineTextAlignment(.center)
                        .frame(width: g.size.width, height: g.size.height)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(.white.opacity(0.12)))
        }
        .aspectRatio(1.6, contentMode: .fit)
        .opacity(settings.enabled ? 1 : 0.45)
        .animation(.snappy, value: settings.edgeWidth)
        .animation(.easeOut(duration: 0.15), value: live.contacts.isEmpty)
    }

    /// The buttons do nothing useful until macOS lets Slidge press keys.
    private var lacksPermission: Bool {
        settings.buttonsEnabled && settings.buttonsPressKeys && !permission.granted
    }

    private var hint: String {
        guard settings.buttonsEnabled else { return L("Touch your trackpad", "Toca el trackpad") }
        return L("Rest a finger at the top, slide to choose and lift.\nClick a button to change it.",
                 "Deja un dedo quieto arriba, desliza para elegir y suelta.\nHaz clic en un botón para cambiarlo.")
    }

    private var permissionNotice: some View {
        VStack(spacing: 10) {
            Label(L("The buttons need the Accessibility permission\nto press keys for you.",
                    "Los botones necesitan el permiso de Accesibilidad\npara pulsar teclas por ti."), systemImage: "lock.fill")
                .font(.system(size: 12))
            Button(L("Allow…", "Permitir…")) { permission.request() }.buttonStyle(.borderedProminent)
        }
    }

    private func buttonStrip(_ size: CGSize) -> some View {
        let config = settings.gestureConfig
        let finger = live.contacts.count == 1 ? live.contacts.first : nil
        return ButtonStrip(settings: settings, live: live, touched: finger.flatMap { config.button(atX: $0.x, y: $0.y) })
            .frame(width: size.width * (1 - 2 * settings.edgeWidth), height: size.height * config.buttonDepth)
            .offset(x: size.width * settings.edgeWidth)
    }

    private func strip(_ control: Control, _ size: CGSize) -> some View {
        LinearGradient(colors: settings.colors(for: control), startPoint: .bottom, endPoint: .top)
            .opacity(control == .none ? 0.12 : 0.75)
            .frame(width: size.width * settings.edgeWidth, height: size.height)
    }
}

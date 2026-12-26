import SwiftUI

/// The buttons along the top of the pictured trackpad, where the real ones are.
/// The one under a finger lights up, and clicking one changes what it does.
struct ButtonStrip: View {
    @ObservedObject var settings: Settings
    // Not @State: since the macOS 27 SDK it is a macro that ships only with
    // Xcode, and Slidge also builds with just the command line tools.
    @ObservedObject var live: LiveContacts
    /// The button under the finger, if any.
    var touched: Int?

    var body: some View {
        HStack(spacing: 4) {
            ForEach(settings.buttons.indices, id: \.self) { key($0) }
        }
        .padding(5)
        .animation(.snappy(duration: 0.15), value: touched)
        .animation(.snappy, value: settings.buttons)
    }

    private func key(_ index: Int) -> some View {
        let action = settings.buttons[index]
        let on = touched == index || live.editingButton == index
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        let gradient = LinearGradient(colors: action.tint.colors, startPoint: .bottom, endPoint: .top)
        return Button { live.editingButton = index } label: {
            Image(systemName: action == .none ? "plus" : action.symbol)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(on ? AnyShapeStyle(Color.black.opacity(0.8)) : AnyShapeStyle(gradient))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background { shape.fill(gradient).opacity(on ? 1 : (action == .none ? 0.05 : 0.18)) }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(action.title)
        .accessibilityLabel(action.title)
        .popover(isPresented: Binding(get: { live.editingButton == index },
                                      set: { if !$0, live.editingButton == index { live.editingButton = nil } }),
                 arrowEdge: .bottom) {
            ActionPicker(selected: action) { chosen in
                settings.setButton(index, to: chosen)
                live.editingButton = nil
            }
        }
    }
}

private struct ActionPicker: View {
    var selected: PadAction
    var onPick: (PadAction) -> Void

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.fixed(92), spacing: 6), count: 4), spacing: 6) {
            ForEach(PadAction.allCases) { action in
                Button { onPick(action) } label: {
                    VStack(spacing: 6) {
                        ActionIcon(action: action)
                        Text(action.title).font(.system(size: 11)).multilineTextAlignment(.center).lineLimit(2)
                            .frame(height: 28, alignment: .top)
                    }
                    .padding(.top, 8)
                    .padding(.horizontal, 4)
                    .frame(maxWidth: .infinity)
                    .background(.white.opacity(action == selected ? 0.14 : 0), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(action == selected ? .isSelected : [])
            }
        }
        .padding(12)
        .environment(\.colorScheme, .dark)
    }
}

/// An action as a small coloured key.
private struct ActionIcon: View {
    var action: PadAction

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        Image(systemName: action.symbol)
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(action == .none ? Color.white.opacity(0.4) : Color.black.opacity(0.8))
            .frame(width: 34, height: 34)
            .background {
                if action == .none {
                    shape.strokeBorder(.white.opacity(0.2), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                } else {
                    shape.fill(LinearGradient(colors: action.tint.colors, startPoint: .bottom, endPoint: .top))
                }
            }
    }
}

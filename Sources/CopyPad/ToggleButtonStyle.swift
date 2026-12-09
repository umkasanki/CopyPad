import SwiftUI

/// The app's capsule button: outlined at rest, filled while the pointer is
/// over it or while it is on. The fill is the text colour, so it is white
/// with a dark label in dark mode (black with a white label in light mode).
struct ToggleButtonStyle: ButtonStyle {
    let isOn: Bool
    /// Narrower for icon-only buttons; 34 points high in any case.
    var minWidth: CGFloat = 88

    func makeBody(configuration: Configuration) -> some View {
        StyledLabel(configuration: configuration, isOn: isOn, minWidth: minWidth)
    }
}

/// The button's look; a view of its own so it can read whether the button
/// is enabled (a disabled button is dimmed, so it does not invite a click).
private struct StyledLabel: View {
    let configuration: ButtonStyleConfiguration
    let isOn: Bool
    let minWidth: CGFloat

    @Environment(\.isEnabled) private var isEnabled
    @State private var hovering = false

    var body: some View {
        let filled = isEnabled && (isOn || hovering)
        configuration.label
            .font(.body.weight(.medium))
            .foregroundStyle(filled ? Color(nsColor: .textBackgroundColor) : Color.primary)
            .padding(.horizontal, 16)
            .frame(minWidth: minWidth, minHeight: 34) // large dwell-click target
            .background(Capsule().fill(filled ? Color.primary : Color.clear))
            .overlay(Capsule().strokeBorder(filled ? Color.clear : Color.secondary.opacity(0.5)))
            .contentShape(Capsule())
            .opacity(isEnabled ? (configuration.isPressed ? 0.7 : 1) : 0.4)
            // A short fade, so the fill does not snap in and out.
            .animation(.easeOut(duration: 0.25), value: filled)
            .onHover { hovering = $0 }
    }
}


import SwiftUI

/// A capsule button that stays lit while it is on: filled with the accent
/// colour when on, an outlined capsule on the window background when off.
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

    var body: some View {
        configuration.label
            .font(.body.weight(.medium))
            .foregroundStyle(isOn ? Color.white : Color.primary)
            .padding(.horizontal, 16)
            .frame(minWidth: minWidth, minHeight: 34) // large dwell-click target
            .background(Capsule().fill(isOn ? Color.accentColor : Color.clear))
            .overlay(Capsule().strokeBorder(isOn ? Color.clear : Color.secondary.opacity(0.5)))
            .contentShape(Capsule())
            .opacity(isEnabled ? (configuration.isPressed ? 0.7 : 1) : 0.4)
    }
}

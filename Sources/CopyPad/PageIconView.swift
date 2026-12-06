import SwiftUI

/// A page icon. Until the Simple Icons set arrives (Milestone 4) it is
/// always the fallback: a coloured circle with the first letter of the title.
struct PageIconView: View {
    let title: String
    let icon: String?
    let size: CGFloat

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: size, height: size)
            .overlay {
                Text(letter)
                    .font(.system(size: size * 0.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
            }
            .accessibilityHidden(true)
    }

    private var letter: String {
        title.first.map { String($0).uppercased() } ?? "?"
    }

    /// The same title always gets the same colour. (Swift's own `hashValue`
    /// changes between launches, so a simple sum is used instead.)
    private var color: Color {
        let palette: [Color] = [.blue, .purple, .pink, .red, .orange, .green, .teal, .indigo]
        let sum = title.unicodeScalars.reduce(0) { $0 + Int($1.value) }
        return palette[sum % palette.count]
    }
}

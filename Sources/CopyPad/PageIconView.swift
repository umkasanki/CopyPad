import CopyPadCore
import SwiftUI

/// A page icon (SPEC 4.6): the brand logo on a circle of its brand colour,
/// or, without a logo, a coloured circle with the first letter of the title.
struct PageIconView: View {
    let title: String
    let icon: SimpleIcon?
    let size: CGFloat
    /// Just the logo in its brand colour, without the circle (the sidebar).
    var plain = false

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Group {
            if let icon, plain {
                IconGlyph(path: IconPaths.path(for: icon))
                    .fill(glyphColor(icon))
                    .frame(width: size * 0.8, height: size * 0.8)
            } else if let icon {
                Circle()
                    .fill(Color(red: icon.rgb.red, green: icon.rgb.green, blue: icon.rgb.blue))
                    .overlay {
                        IconGlyph(path: IconPaths.path(for: icon))
                            // Light brand colours get a dark logo.
                            .fill(icon.isLight ? Color.black.opacity(0.85) : .white)
                            .frame(width: size * 0.56, height: size * 0.56)
                    }
                    // A near-black circle would vanish on a dark window.
                    .overlay {
                        if icon.luminance < 0.03 {
                            Circle().strokeBorder(Color.primary.opacity(0.2), lineWidth: 1)
                        }
                    }
            } else {
                Circle()
                    .fill(color)
                    .overlay {
                        Text(letter)
                            .font(.system(size: size * 0.5, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white)
                    }
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    /// The brand colour, except where it would vanish into the window: a
    /// near-black logo on a dark window or a near-white one on a light
    /// window takes the text colour instead.
    private func glyphColor(_ icon: SimpleIcon) -> Color {
        if colorScheme == .dark ? icon.luminance < 0.03 : icon.luminance > 0.9 {
            return .primary
        }
        return Color(red: icon.rgb.red, green: icon.rgb.green, blue: icon.rgb.blue)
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

/// A Simple Icons logo, drawn from its 24×24 path and scaled to fit.
struct IconGlyph: Shape {
    let path: Path

    func path(in rect: CGRect) -> Path {
        let scale = min(rect.width, rect.height) / 24
        return path.applying(CGAffineTransform(scaleX: scale, y: scale)
            .concatenating(CGAffineTransform(translationX: rect.minX + (rect.width - 24 * scale) / 2,
                                             y: rect.minY + (rect.height - 24 * scale) / 2)))
    }
}

/// Logos turned into paths once and kept, so scrolling the picker does not
/// parse the same path data again and again.
@MainActor
enum IconPaths {
    private static var cache: [String: Path] = [:]

    static func path(for icon: SimpleIcon) -> Path {
        if let path = cache[icon.slug] { return path }
        var path = Path()
        for element in SVGPath.parse(icon.path) {
            switch element {
            case .move(let point): path.move(to: point)
            case .line(let point): path.addLine(to: point)
            case .quad(let to, let control): path.addQuadCurve(to: to, control: control)
            case .cubic(let to, let control1, let control2):
                path.addCurve(to: to, control1: control1, control2: control2)
            case .close: path.closeSubpath()
            }
        }
        cache[icon.slug] = path
        return path
    }
}

extension IconLibrary {
    /// The Simple Icons set bundled with the app; empty if the data file is
    /// missing or broken, so pages fall back to letter icons.
    static let bundled: IconLibrary = {
        guard let url = Bundle.main.url(forResource: "simple-icons", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let library = try? IconLibrary(data: data) else { return .empty }
        return library
    }()
}

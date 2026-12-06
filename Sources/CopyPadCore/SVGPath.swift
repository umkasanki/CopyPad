import CoreGraphics
import Foundation

/// One drawing step of a path, in absolute coordinates.
public enum PathElement: Equatable, Sendable {
    case move(CGPoint)
    case line(CGPoint)
    case quad(to: CGPoint, control: CGPoint)
    case cubic(to: CGPoint, control1: CGPoint, control2: CGPoint)
    case close
}

/// Reads the `d` attribute of an SVG path (all commands, relative and
/// absolute). Arcs are turned into cubic curves, so a renderer only needs
/// lines and curves. Pure functions, no UI.
public enum SVGPath {
    public static func parse(_ data: String) -> [PathElement] {
        read(data).elements
    }

    /// The elements, and whether the whole string was read (false when it
    /// stopped at something it does not understand).
    static func read(_ data: String) -> (elements: [PathElement], complete: Bool) {
        var scanner = Scanner(Array(data.utf8))
        var elements: [PathElement] = []
        var current = CGPoint.zero
        var subpathStart = CGPoint.zero
        /// Second control point of the last curve, for `S` and `T`.
        var lastCubicControl: CGPoint?
        var lastQuadControl: CGPoint?
        var command: UInt8 = 0

        while true {
            if let next = scanner.command() {
                command = next
            } else if scanner.atEnd {
                break
            } else if command == 0 {
                return (elements, false) // numbers before any command
            } else if command == UInt8(ascii: "M") || command == UInt8(ascii: "m") {
                // Pairs after a moveto are implicit linetos.
                command = command == UInt8(ascii: "M") ? UInt8(ascii: "L") : UInt8(ascii: "l")
            }
            let relative = command >= UInt8(ascii: "a")
            let base = relative ? current : .zero
            func point(_ x: Double, _ y: Double) -> CGPoint {
                CGPoint(x: base.x + x, y: base.y + y)
            }
            var cubicControl: CGPoint?
            var quadControl: CGPoint?

            switch command | 0x20 { // lower case
            case UInt8(ascii: "z"):
                elements.append(.close)
                current = subpathStart
                // `z` takes no numbers: any that follow are an error, not a
                // repeat (repeating it would read nothing and loop forever).
                command = 0
            case UInt8(ascii: "m"):
                guard let x = scanner.number(), let y = scanner.number() else { return (elements, false) }
                current = point(x, y)
                subpathStart = current
                elements.append(.move(current))
            case UInt8(ascii: "l"):
                guard let x = scanner.number(), let y = scanner.number() else { return (elements, false) }
                current = point(x, y)
                elements.append(.line(current))
            case UInt8(ascii: "h"):
                guard let x = scanner.number() else { return (elements, false) }
                current = CGPoint(x: relative ? current.x + x : x, y: current.y)
                elements.append(.line(current))
            case UInt8(ascii: "v"):
                guard let y = scanner.number() else { return (elements, false) }
                current = CGPoint(x: current.x, y: relative ? current.y + y : y)
                elements.append(.line(current))
            case UInt8(ascii: "c"):
                guard let x1 = scanner.number(), let y1 = scanner.number(),
                      let x2 = scanner.number(), let y2 = scanner.number(),
                      let x = scanner.number(), let y = scanner.number() else { return (elements, false) }
                let control2 = point(x2, y2)
                current = point(x, y)
                elements.append(.cubic(to: current, control1: point(x1, y1), control2: control2))
                cubicControl = control2
            case UInt8(ascii: "s"):
                guard let x2 = scanner.number(), let y2 = scanner.number(),
                      let x = scanner.number(), let y = scanner.number() else { return (elements, false) }
                let control1 = reflect(lastCubicControl, around: current)
                let control2 = point(x2, y2)
                current = point(x, y)
                elements.append(.cubic(to: current, control1: control1, control2: control2))
                cubicControl = control2
            case UInt8(ascii: "q"):
                guard let x1 = scanner.number(), let y1 = scanner.number(),
                      let x = scanner.number(), let y = scanner.number() else { return (elements, false) }
                let control = point(x1, y1)
                current = point(x, y)
                elements.append(.quad(to: current, control: control))
                quadControl = control
            case UInt8(ascii: "t"):
                guard let x = scanner.number(), let y = scanner.number() else { return (elements, false) }
                let control = reflect(lastQuadControl, around: current)
                current = point(x, y)
                elements.append(.quad(to: current, control: control))
                quadControl = control
            case UInt8(ascii: "a"):
                guard let rx = scanner.number(), let ry = scanner.number(),
                      let rotation = scanner.number(),
                      let largeArc = scanner.flag(), let sweep = scanner.flag(),
                      let x = scanner.number(), let y = scanner.number() else { return (elements, false) }
                let end = point(x, y)
                elements += arc(from: current, to: end, radii: CGSize(width: rx, height: ry),
                                rotation: rotation, largeArc: largeArc, sweep: sweep)
                current = end
            default:
                return (elements, false) // unknown command: stop rather than guess
            }
            lastCubicControl = cubicControl
            lastQuadControl = quadControl
        }
        return (elements, true)
    }

    /// The first control point of a smooth curve: the previous curve's last
    /// control point mirrored around the current point (or the point itself).
    private static func reflect(_ control: CGPoint?, around point: CGPoint) -> CGPoint {
        guard let control else { return point }
        return CGPoint(x: 2 * point.x - control.x, y: 2 * point.y - control.y)
    }

    /// An elliptical arc as cubic curves of at most 90° each
    /// (SVG 1.1, appendix F.6: endpoint to center parameterization).
    static func arc(from start: CGPoint, to end: CGPoint, radii: CGSize,
                    rotation degrees: Double, largeArc: Bool, sweep: Bool) -> [PathElement] {
        var rx = abs(radii.width), ry = abs(radii.height)
        if start == end { return [] }
        if rx == 0 || ry == 0 { return [.line(end)] }

        let phi = degrees * .pi / 180
        let cosPhi = cos(phi), sinPhi = sin(phi)
        let dx = (start.x - end.x) / 2, dy = (start.y - end.y) / 2
        let x1 = cosPhi * dx + sinPhi * dy
        let y1 = -sinPhi * dx + cosPhi * dy

        // Radii too small for the distance are scaled up.
        let lambda = (x1 * x1) / (rx * rx) + (y1 * y1) / (ry * ry)
        if lambda > 1 {
            rx *= lambda.squareRoot()
            ry *= lambda.squareRoot()
        }

        let numerator = rx * rx * ry * ry - rx * rx * y1 * y1 - ry * ry * x1 * x1
        let denominator = rx * rx * y1 * y1 + ry * ry * x1 * x1
        var factor = (max(0, numerator) / denominator).squareRoot()
        if largeArc == sweep { factor = -factor }
        let cx1 = factor * rx * y1 / ry
        let cy1 = -factor * ry * x1 / rx
        let center = CGPoint(x: cosPhi * cx1 - sinPhi * cy1 + (start.x + end.x) / 2,
                             y: sinPhi * cx1 + cosPhi * cy1 + (start.y + end.y) / 2)

        func angle(_ ux: Double, _ uy: Double, _ vx: Double, _ vy: Double) -> Double {
            let sign: Double = ux * vy - uy * vx < 0 ? -1 : 1
            let dot = (ux * vx + uy * vy) / ((ux * ux + uy * uy).squareRoot() * (vx * vx + vy * vy).squareRoot())
            return sign * acos(min(1, max(-1, dot)))
        }
        let startAngle = angle(1, 0, (x1 - cx1) / rx, (y1 - cy1) / ry)
        var delta = angle((x1 - cx1) / rx, (y1 - cy1) / ry, (-x1 - cx1) / rx, (-y1 - cy1) / ry)
        if !sweep, delta > 0 { delta -= 2 * .pi }
        if sweep, delta < 0 { delta += 2 * .pi }

        let segments = max(1, Int((abs(delta) / (.pi / 2)).rounded(.up)))
        let step = delta / Double(segments)
        let handle = 4.0 / 3.0 * tan(step / 4)

        func pointOnEllipse(_ theta: Double) -> CGPoint {
            let x = rx * cos(theta), y = ry * sin(theta)
            return CGPoint(x: center.x + cosPhi * x - sinPhi * y,
                           y: center.y + sinPhi * x + cosPhi * y)
        }
        func derivative(_ theta: Double) -> CGPoint {
            let x = -rx * sin(theta), y = ry * cos(theta)
            return CGPoint(x: cosPhi * x - sinPhi * y, y: sinPhi * x + cosPhi * y)
        }

        var result: [PathElement] = []
        var theta = startAngle
        for index in 0..<segments {
            let next = theta + step
            let from = pointOnEllipse(theta)
            let to = index == segments - 1 ? end : pointOnEllipse(next)
            let d1 = derivative(theta), d2 = derivative(next)
            result.append(.cubic(to: to,
                                 control1: CGPoint(x: from.x + handle * d1.x, y: from.y + handle * d1.y),
                                 control2: CGPoint(x: to.x - handle * d2.x, y: to.y - handle * d2.y)))
            theta = next
        }
        return result
    }

    /// Reads commands, numbers and arc flags from path data.
    private struct Scanner {
        let bytes: [UInt8]
        var index = 0

        init(_ bytes: [UInt8]) {
            self.bytes = bytes
        }

        var atEnd: Bool {
            mutating get {
                skipSeparators()
                return index >= bytes.count
            }
        }

        mutating func skipSeparators() {
            while index < bytes.count,
                  bytes[index] == UInt8(ascii: " ") || bytes[index] == UInt8(ascii: ",")
                    || bytes[index] == UInt8(ascii: "\n") || bytes[index] == UInt8(ascii: "\t")
                    || bytes[index] == UInt8(ascii: "\r") {
                index += 1
            }
        }

        /// A command letter, if one comes next (`e` belongs to numbers).
        mutating func command() -> UInt8? {
            skipSeparators()
            guard index < bytes.count else { return nil }
            let byte = bytes[index]
            let isLetter = (byte >= UInt8(ascii: "A") && byte <= UInt8(ascii: "Z"))
                || (byte >= UInt8(ascii: "a") && byte <= UInt8(ascii: "z"))
            guard isLetter, byte != UInt8(ascii: "e"), byte != UInt8(ascii: "E") else { return nil }
            index += 1
            return byte
        }

        /// A number such as `-1.5`, `.5`, `1e-3`. In `1.5.5` the second dot
        /// starts a new number, as SVG allows.
        mutating func number() -> Double? {
            skipSeparators()
            let start = index
            if index < bytes.count, bytes[index] == UInt8(ascii: "-") || bytes[index] == UInt8(ascii: "+") {
                index += 1
            }
            var digits = 0, seenDot = false
            while index < bytes.count {
                let byte = bytes[index]
                if byte >= UInt8(ascii: "0") && byte <= UInt8(ascii: "9") {
                    digits += 1
                } else if byte == UInt8(ascii: "."), !seenDot {
                    seenDot = true
                } else {
                    break
                }
                index += 1
            }
            guard digits > 0 else {
                index = start
                return nil
            }
            if index < bytes.count, bytes[index] == UInt8(ascii: "e") || bytes[index] == UInt8(ascii: "E") {
                var lookahead = index + 1
                if lookahead < bytes.count,
                   bytes[lookahead] == UInt8(ascii: "-") || bytes[lookahead] == UInt8(ascii: "+") {
                    lookahead += 1
                }
                if lookahead < bytes.count, bytes[lookahead] >= UInt8(ascii: "0"), bytes[lookahead] <= UInt8(ascii: "9") {
                    index = lookahead
                    while index < bytes.count, bytes[index] >= UInt8(ascii: "0"), bytes[index] <= UInt8(ascii: "9") {
                        index += 1
                    }
                }
            }
            return Double(String(decoding: bytes[start..<index], as: UTF8.self))
        }

        /// An arc flag: a single `0` or `1`, which may touch the next number
        /// (`a1 1 0 01.5.5`).
        mutating func flag() -> Bool? {
            skipSeparators()
            guard index < bytes.count,
                  bytes[index] == UInt8(ascii: "0") || bytes[index] == UInt8(ascii: "1") else { return nil }
            defer { index += 1 }
            return bytes[index] == UInt8(ascii: "1")
        }
    }
}

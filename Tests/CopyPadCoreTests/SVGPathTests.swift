import CoreGraphics
import Testing
@testable import CopyPadCore

struct SVGPathTests {
    private func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

    @Test func absoluteAndRelativeLines() {
        #expect(SVGPath.parse("M1 2L3 4l1 1H10v-2h-1V0z") == [
            .move(p(1, 2)), .line(p(3, 4)), .line(p(4, 5)), .line(p(10, 5)),
            .line(p(10, 3)), .line(p(9, 3)), .line(p(9, 0)), .close,
        ])
    }

    @Test func pairsAfterMoveAreLines() {
        #expect(SVGPath.parse("m1 1 2 0 0 2") == [.move(p(1, 1)), .line(p(3, 1)), .line(p(3, 3))])
        #expect(SVGPath.parse("M1 1 2 0") == [.move(p(1, 1)), .line(p(2, 0))])
    }

    @Test func compactNumbers() {
        // "1.5.5" is two numbers; "-1-2" too; exponents belong to numbers.
        #expect(SVGPath.parse("M1.5.5L-1-2l1e1,2E-1") == [
            .move(p(1.5, 0.5)), .line(p(-1, -2)), .line(p(9, -1.8)),
        ])
    }

    @Test func closeReturnsToSubpathStart() {
        #expect(SVGPath.parse("M2 2h2zl1 0") == [.move(p(2, 2)), .line(p(4, 2)), .close, .line(p(3, 2))])
    }

    @Test func smoothCurvesReflectControlPoints() {
        #expect(SVGPath.parse("M0 0C1 1 2 1 3 0S5 -1 6 0") == [
            .move(p(0, 0)),
            .cubic(to: p(3, 0), control1: p(1, 1), control2: p(2, 1)),
            .cubic(to: p(6, 0), control1: p(4, -1), control2: p(5, -1)),
        ])
        #expect(SVGPath.parse("M0 0Q1 1 2 0t2 0") == [
            .move(p(0, 0)),
            .quad(to: p(2, 0), control: p(1, 1)),
            .quad(to: p(4, 0), control: p(3, -1)),
        ])
    }

    @Test func smoothCurveWithoutPreviousCurveUsesCurrentPoint() {
        #expect(SVGPath.parse("M1 1s1 1 2 0") == [
            .move(p(1, 1)), .cubic(to: p(3, 1), control1: p(1, 1), control2: p(2, 2)),
        ])
    }

    @Test func arcBecomesCubicsEndingOnTheEndPoint() {
        // A half circle of radius 1 from (0,0) to (2,0): two 90° pieces.
        let elements = SVGPath.parse("M0 0A1 1 0 0 1 2 0")
        #expect(elements.count == 3)
        guard case .cubic(let middle, _, _) = elements[1],
              case .cubic(let end, _, _) = elements[2] else {
            Issue.record("expected cubics"); return
        }
        #expect(abs(middle.x - 1) < 1e-9 && abs(abs(middle.y) - 1) < 1e-9)
        #expect(end == p(2, 0))
    }

    @Test func compactArcFlags() {
        // Flags touch each other and the next number: "a1 1 0 012 0".
        let elements = SVGPath.parse("M0 0a1 1 0 012 0")
        guard case .cubic(let end, _, _) = elements.last else {
            Issue.record("expected a cubic"); return
        }
        #expect(end == p(2, 0))
    }

    @Test func zeroRadiusArcIsALine() {
        #expect(SVGPath.parse("M0 0A0 1 0 0 1 2 0") == [.move(p(0, 0)), .line(p(2, 0))])
    }

    @Test func stopsAtGarbage() {
        #expect(SVGPath.parse("M0 0L1 1X5 5") == [.move(p(0, 0)), .line(p(1, 1))])
        #expect(!SVGPath.read("M0 0L1 1X5 5").complete)
        #expect(SVGPath.read("M0 0L1 1").complete)
        #expect(SVGPath.parse("") == [])
        // Numbers after `z` stop the parser instead of looping forever.
        let afterClose = SVGPath.read("M0 0z1 1")
        #expect(afterClose.elements == [.move(p(0, 0)), .close])
        #expect(!afterClose.complete)
    }
}

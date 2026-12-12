import CoreGraphics
import XCTest
@testable import Miaou

/// The canvas the season art is drawn on: where the units of a picture land
/// on the view, and the shapes it builds.
final class SketchTests: XCTestCase {
    /// A fill, and a line with an outline under it.
    private enum Ink: Int, SketchInk {
        case outline, line, fill

        var outline: Ink? { self == .line ? .outline : nil }
    }

    private func sketch(origin: CGPoint = CGPoint(x: 100, y: 200), scale: CGFloat = 10,
                        mirror: CGFloat = 1, turn: CGFloat = 0) -> Sketch<Ink> {
        Sketch<Ink>(frame: .init(origin: origin, scale: scale, mirror: mirror, turn: turn))
    }

    /// The origin lands on the view, a unit is worth `scale` points, and `y`
    /// grows up in the picture where it grows down on the screen.
    func testAFrameSetsTheUnitsDownOnTheView() {
        let k = sketch()
        XCTAssertEqual(k.at((1, 2)), CGPoint(x: 110, y: 180))
        XCTAssertEqual(sketch(mirror: -1).at((1, 2)), CGPoint(x: 90, y: 180), "a mirror turns it round")
        let turned = sketch(turn: .pi / 2).at((1, 0))
        XCTAssertEqual(turned.x, 100, accuracy: 0.0001)
        XCTAssertEqual(turned.y, 190, accuracy: 0.0001, "a quarter turn puts the right above the origin")
        // The pivot is the spot of the picture that sits on the origin.
        let k2 = sketch()
        k2.frame.pan = (3, 4)
        XCTAssertEqual(k2.at((3, 4)), CGPoint(x: 100, y: 200))
        k2.frame.turn = .pi
        let across = k2.at((4, 4))
        XCTAssertEqual(across.x, 90, accuracy: 0.0001, "a part turns about its pivot")
        XCTAssertEqual(across.y, 200, accuracy: 0.0001)
    }

    /// Pieces of one ink that overlap merge into one shape, whichever way
    /// each was wound, instead of cancelling out where they cross.
    func testOverlappingPiecesMerge() {
        let k = sketch()
        k.polygon(.fill, [(0, 0), (2, 0), (2, 2), (0, 2)])
        k.polygon(.fill, [(1, 1), (1, 3), (3, 3), (3, 1)])
        let path = k.paths[Ink.fill.rawValue]
        for spot in [(0.5, 0.5), (1.5, 1.5), (2.5, 2.5)] as [(CGFloat, CGFloat)] {
            XCTAssertTrue(path.contains(k.at(spot), using: .winding), "a hole at \(spot)")
        }
        XCTAssertFalse(path.contains(k.at((2.5, 0.5)), using: .winding))
        XCTAssertEqual(path.boundingBox.width, 30, accuracy: 0.001)
    }

    /// A line and its outline are given the same shapes, and nothing else is.
    func testAnOutlineGetsTheShapesOfItsInk() {
        let k = sketch()
        k.stroke(.line, [(0, 0), (1, 0), (1, 1)])
        k.polygon(.line, [(0, 0), (1, 0), (0, 1)])
        k.polygon(.fill, [(0, 0), (1, 0), (0, 1)])
        XCTAssertEqual(k.paths[Ink.outline.rawValue].boundingBox, k.paths[Ink.line.rawValue].boundingBox)
        XCTAssertFalse(k.paths[Ink.outline.rawValue].isEmpty)
        XCTAssertTrue(k.paths.count == Ink.allCases.count)
        let alone = sketch()
        alone.polygon(.fill, [(0, 0), (1, 0), (0, 1)])
        XCTAssertTrue(alone.paths[Ink.outline.rawValue].isEmpty, "a fill has no outline")
        // A line needs two spots, and a shape three.
        alone.stroke(.line, [(0, 0)])
        alone.polygon(.fill, [(0, 0), (1, 1)])
        XCTAssertTrue(alone.paths[Ink.line.rawValue].isEmpty)
    }

    /// A ribbon is one piece, round at both ends, as wide at each spot as it
    /// is told.
    func testARibbonIsOneRoundedPieceAsWideAsItIsTold() {
        let k = sketch(origin: .zero, scale: 1)
        k.ribbon(.fill, [(0, 0), (10, 0)], [4])
        var box = k.paths[Ink.fill.rawValue].boundingBox
        XCTAssertEqual(box.minX, -2, accuracy: 0.01, "no round cap at the start")
        XCTAssertEqual(box.maxX, 12, accuracy: 0.01, "no round cap at the end")
        XCTAssertEqual(box.height, 4, accuracy: 0.01)
        let tapered = sketch(origin: .zero, scale: 1)
        tapered.ribbon(.fill, [(0, 0), (5, 0), (10, 0)], [6, 4, 2])
        box = tapered.paths[Ink.fill.rawValue].boundingBox
        XCTAssertEqual(box.height, 6, accuracy: 0.01)
        let path = tapered.paths[Ink.fill.rawValue]
        XCTAssertTrue(path.contains(CGPoint(x: 1, y: 2.5), using: .winding), "wide at the start")
        XCTAssertFalse(path.contains(CGPoint(x: 9, y: -2.5), using: .winding), "thin at the end")
        let bent = sketch(origin: .zero, scale: 1)
        bent.ribbon(.fill, [(0, 0), (5, 0), (5, 5)], [2])
        XCTAssertTrue(bent.paths[Ink.fill.rawValue].contains(CGPoint(x: 5, y: -2.5), using: .winding))
    }

    /// The arc of an ellipse runs from one angle to the other.
    func testAnArcRunsFromOneAngleToTheOther() {
        let arc = Sketch<Ink>.arc((1, 2), rx: 3, ry: 1, from: .pi, to: 0, steps: 4)
        XCTAssertEqual(arc.count, 5)
        XCTAssertEqual(arc.first!.x, -2, accuracy: 0.0001)
        XCTAssertEqual(arc.last!.x, 4, accuracy: 0.0001)
        XCTAssertEqual(arc[2].y, 3, accuracy: 0.0001, "the top of the ellipse is in the middle")
    }
}

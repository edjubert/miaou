import AppKit
import XCTest
@testable import Miaou

/// The look of the wave that washes the beach: how it is drawn from the bare
/// state of a `Beach.Wave`, and how its drawing changes across the screen.
/// What it sweeps, and when, is the beach's own business and is tested there.
final class BeachWaveTests: XCTestCase {
    private let size = CGSize(width: 900, height: 170)
    private let ground: CGFloat = 164
    /// A wave a cat high, on a cat of 60.
    private let height: CGFloat = 54

    /// Where the front is once the wave has crossed `progress` of its way.
    private func front(_ progress: CGFloat, heading: CGFloat) -> CGFloat {
        let margin = Beach.waveStart
        let run = progress * (size.width + 2 * margin)
        return heading > 0 ? run - margin : size.width + margin - run
    }

    private func wave(_ progress: CGFloat, heading: CGFloat = 1) -> Beach.Wave {
        Beach.Wave(front: front(progress, heading: heading), heading: heading,
                   pace: size.width / Beach.waveTime)
    }

    private func paths(_ progress: CGFloat, heading: CGFloat = 1) -> BeachWave.Paths {
        BeachWave.paths(for: wave(progress, heading: heading), in: size, ground: ground, height: height)
    }

    /// The front is the foot of the wave and its most advanced point, whichever
    /// way it goes: nothing of the water is ahead of it, and the water runs
    /// down to the bottom edge and trails far behind.
    func testTheFootOfTheWaveLeadsAndTheBodyTrailsBehind() {
        for heading in [CGFloat(1), -1] {
            for progress in [CGFloat(0.3), 0.5, 0.7] {
                let at = front(progress, heading: heading)
                let drawn = paths(progress, heading: heading)
                let water = drawn.water.boundingBox
                XCTAssertEqual(heading > 0 ? water.maxX : water.minX, at, accuracy: 0.01,
                               "heading \(heading) at \(progress): the water is not led by its foot")
                XCTAssertEqual(water.maxY, size.height, accuracy: 0.01, "the water stops short of the bottom")
                XCTAssertGreaterThan(water.width, height * 2, "a wave with no body")
                XCTAssertLessThan(water.minY, ground - height * 0.8, "the wave does not stand over the sand")
                // The body is behind the foot, never ahead of it.
                let ahead = heading > 0 ? water.maxX - at : at - water.minX
                XCTAssertLessThanOrEqual(ahead, 0.01)
            }
        }
    }

    /// The lip curls over a hollow: the crest is well behind the foot, and the
    /// place under the lip is empty while the body behind it is water.
    func testTheLipCurlsOverAHollow() {
        let progress: CGFloat = 0.5
        let at = front(progress, heading: 1)
        let water = paths(progress).water
        func point(_ d: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: at - d * height, y: ground - y * height) }
        XCTAssertFalse(water.contains(point(0.15, 0.45)), "no hollow under the lip")
        XCTAssertTrue(water.contains(point(1.0, 0.2)), "no water behind the face")
        XCTAssertTrue(water.contains(point(0.55, 0.9)), "no crest")
        XCTAssertTrue(water.contains(point(0.1, 0.72)), "the lip does not reach out over the hollow")
        // The highest point of the water is the crest, behind the foot.
        let top = points(of: water).min { $0.y < $1.y }!
        XCTAssertGreaterThan(at - top.x, height * 0.2, "the crest is over the foot")
        XCTAssertLessThan(at - top.x, height * 0.7)
    }

    /// The wave comes in small and barely curled, stands tallest across the
    /// middle of the screen, and falls away towards the far edge.
    func testTheWaveGrowsThenSettlesAcrossTheScreen() {
        let heights = [0.05, 0.15, 0.3, 0.5, 0.7, 0.85, 0.95].map { paths(CGFloat($0)).water.boundingBox.height }
        XCTAssertLessThan(heights[0], heights[1], "the wave does not grow")
        XCTAssertLessThan(heights[1], heights[2])
        XCTAssertGreaterThan(heights[3], height * 0.9, "the wave never stands")
        XCTAssertGreaterThanOrEqual(heights[3], heights[4] - 0.01)
        XCTAssertGreaterThan(heights[4], heights[5], "the wave does not fall")
        XCTAssertGreaterThan(heights[5], heights[6])
        XCTAssertLessThan(heights[0], heights[3] * 0.75, "the wave comes in full grown")
    }

    /// It is never seen to appear or vanish: it fades in as it comes onto the
    /// screen and out as it leaves, and stands full in between.
    func testTheWaveFadesInAndOutRatherThanPopping() {
        let opacities = [0.0, 0.02, 0.05, 0.1, 0.5, 0.9, 0.95, 0.98, 1.0].map { paths(CGFloat($0)).opacity }
        XCTAssertLessThan(opacities[0], 0.05, "the wave pops in")
        XCTAssertLessThan(opacities[1], opacities[2])
        XCTAssertLessThan(opacities[2], opacities[3] + 0.001)
        XCTAssertEqual(opacities[4], 1, accuracy: 0.001)
        XCTAssertGreaterThan(opacities[5], opacities[6], "the wave pops out")
        XCTAssertGreaterThan(opacities[6], opacities[7])
        XCTAssertLessThan(opacities[8], 0.05)
        for opacity in opacities {
            XCTAssertGreaterThanOrEqual(opacity, 0)
            XCTAssertLessThanOrEqual(opacity, 1)
        }
    }

    /// A wave going left is the wave going right in a mirror: the screen is
    /// the mirror, and the drawing too.
    func testTheWaveGoesBothWaysAlike() {
        for progress in [CGFloat(0.2), 0.5, 0.8] {
            let right = paths(progress, heading: 1), left = paths(progress, heading: -1)
            for (a, b) in [(right.water, left.water), (right.foam, left.foam), (right.crest, left.crest),
                           (right.spray, left.spray), (right.deep, left.deep)] {
                let (p, q) = (a.boundingBox, b.boundingBox)
                XCTAssertEqual(p.minX, size.width - q.maxX, accuracy: 0.01, "at \(progress)")
                XCTAssertEqual(p.maxX, size.width - q.minX, accuracy: 0.01, "at \(progress)")
                XCTAssertEqual(p.minY, q.minY, accuracy: 0.01)
                XCTAssertEqual(p.maxY, q.maxY, accuracy: 0.01)
            }
            XCTAssertEqual(right.opacity, left.opacity, accuracy: 0.0001)
        }
    }

    /// Foam rides the lip and the crest and lies at the foot, a lace of it a
    /// hair ahead on the sand; the spray flies ahead and above, and falls.
    func testTheFoamRidesTheCrestAndTheSprayFliesAhead() {
        let progress: CGFloat = 0.5
        let at = front(progress, heading: 1)
        let drawn = paths(progress)
        let water = drawn.water.boundingBox, foam = drawn.foam.boundingBox, crest = drawn.crest.boundingBox
        let spray = drawn.spray.boundingBox
        XCTAssertLessThan(foam.minY, water.minY + height * 0.12, "the foam does not ride the crest")
        XCTAssertGreaterThan(foam.minX, water.minX, "foam behind the tail of the wave")
        XCTAssertLessThanOrEqual(foam.maxX, at + height * 0.13, "the lace spills far ahead of the foot")
        XCTAssertGreaterThan(foam.maxY, ground - height * 0.1, "no froth at the foot")
        XCTAssertFalse(crest.isNull, "no pale crest")
        XCTAssertLessThan(crest.minY, water.minY + height * 0.05)
        XCTAssertGreaterThan(crest.height, height * 0.2, "the crest is a line")
        XCTAssertFalse(spray.isNull, "no spray")
        XCTAssertGreaterThan(spray.maxX, at - height * 0.1, "the spray stays behind the foot")
        XCTAssertLessThan(spray.minY, ground - height * 0.9, "the spray does not rise over the crest")
        XCTAssertLessThanOrEqual(spray.maxY, ground, "spray in the sand")
    }

    /// The foam churns with the run, a few times a second, never with every
    /// frame: however fast the wave goes, one frame turns it a fraction of a
    /// cycle, so it shimmers instead of strobing.
    func testTheFoamChurnsInsteadOfStrobing() {
        let pace = size.width / Beach.waveTime
        let frame = pace / 60
        for progress in [CGFloat(0.2), 0.5, 0.8] {
            let now = BeachWave.Pose(wave(progress), width: size.width, height: height)
            var later = wave(progress)
            later.front += frame
            let next = BeachWave.Pose(later, width: size.width, height: height)
            XCTAssertGreaterThan(next.phase, now.phase)
            XCTAssertLessThan(next.phase - now.phase, 0.6, "a frame turns the foam by a whole bubble")
        }
        // And what is drawn moves with it: the foam of two frames is not the same.
        let a = paths(0.5).foam, b = paths(0.5 + 1.0 / 60 * 0.4).foam
        XCTAssertNotEqual(points(of: a).map(\.y), points(of: b).map(\.y), "the foam is frozen")
    }

    /// A screen with nothing to cross, or a wave of no height, draws nothing.
    func testNothingIsDrawnWhereThereIsNothingToCross() {
        let flat = BeachWave.paths(for: wave(0.5), in: size, ground: ground, height: 0)
        let narrow = BeachWave.paths(for: wave(0.5), in: CGSize(width: 0, height: 170), ground: ground, height: height)
        for drawn in [flat, narrow] {
            XCTAssertTrue(drawn.water.isEmpty)
            XCTAssertTrue(drawn.foam.isEmpty)
            XCTAssertTrue(drawn.spray.isEmpty)
            XCTAssertEqual(drawn.opacity, 0)
        }
    }

    // MARK: Through the view

    /// A desktop switch sends the wave over the view, on five layers, which
    /// fade with it: faint where it comes in, full across the middle, and gone
    /// with the wave.
    func testTheViewFadesTheWaveWithItsCrossing() throws {
        let view = WeatherView(frame: CGRect(origin: .zero, size: CGSize(width: 900, height: 120)),
                               intensity: .snow, weather: .beach, bedHeight: 20)
        func layer(_ colour: CGColor) throws -> CAShapeLayer {
            try XCTUnwrap(view.layer?.sublayers?.compactMap { $0 as? CAShapeLayer }
                .first { $0.fillColor.map { CFEqual($0, colour) } ?? false })
        }
        let layers = [try layer(BeachArt.seaDeep), try layer(BeachArt.seaWater), try layer(BeachArt.seaCrest),
                      try layer(BeachArt.foam), try layer(BeachArt.spray)]
        for _ in 0..<(30 * 60) { view.advance(by: 1 / 30) }
        XCTAssertTrue(layers.allSatisfy { $0.path == nil }, "a wave with no desktop change")

        view.spaceChanged()
        var opacities: [Float] = []
        var drawn = 0
        for _ in 0..<(30 * 3) {
            view.advance(by: 1 / 30)
            if let path = layers[1].path, !path.boundingBox.isNull {
                opacities.append(layers[1].opacity)
                drawn += 1
                XCTAssertTrue(layers.allSatisfy { $0.path != nil }, "a layer of the wave is missing")
                XCTAssertTrue(layers.allSatisfy { $0.opacity == layers[1].opacity }, "the layers fade apart")
            }
        }
        XCTAssertGreaterThan(drawn, 20, "the wave was hardly there")
        XCTAssertLessThan(opacities.first ?? 1, 0.5, "the wave pops in")
        XCTAssertEqual(opacities.max() ?? 0, 1, accuracy: 0.001, "the wave is never full")
        XCTAssertLessThan(opacities.last ?? 1, 0.5, "the wave pops out")
        XCTAssertTrue(layers.allSatisfy { $0.path?.boundingBox.isNull ?? true }, "the wave stayed on the sand")
    }

    /// Every point a path goes through, in order.
    private func points(of path: CGPath) -> [CGPoint] {
        var points: [CGPoint] = []
        path.applyWithBlock { element in
            switch element.pointee.type {
            case .moveToPoint, .addLineToPoint: points.append(element.pointee.points[0])
            case .addQuadCurveToPoint: points.append(element.pointee.points[1])
            case .addCurveToPoint: points.append(element.pointee.points[2])
            default: break
            }
        }
        return points
    }
}

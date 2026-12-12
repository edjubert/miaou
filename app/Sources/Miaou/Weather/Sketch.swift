import CoreGraphics
import Foundation

/// An ink of a sketched picture. The order of the cases is the order the inks
/// are painted in, back to front.
protocol SketchInk: CaseIterable, RawRepresentable where RawValue == Int {
    /// The ink painted right under this one, given the very same shapes: a
    /// wider stroke under a fill or a line is its outline, drawn round the
    /// whole of a shape and never across the joins inside it.
    var outline: Self? { get }
}

extension SketchInk {
    var outline: Self? { nil }
}

/// A picture drawn as one path per ink, in units of its own. A frame sets
/// those units down on the view: where the origin lands, what a unit is worth
/// in points, whether the picture is mirrored and how far it is turned. The
/// art of a season is built with it, so that a sleigh and a spider are made of
/// the same strokes and either can face both ways.
///
/// In the picture `y` grows up, as it does in a drawing; on the view it
/// grows down, as it does on the screen.
final class Sketch<Ink: SketchInk> {
    typealias Spot = (x: CGFloat, y: CGFloat)

    struct Frame {
        /// The point of the view the origin of the picture lands on.
        var origin: CGPoint
        /// Points per unit of the picture.
        var scale: CGFloat
        /// -1 turns the picture round, so that it faces the other way.
        var mirror: CGFloat = 1
        /// Radians, counter-clockwise in the picture, about its origin.
        var turn: CGFloat = 0
    }

    /// The paths drawn so far, one per ink, in the order of `Ink.allCases`.
    let paths: [CGMutablePath] = Ink.allCases.map { _ in CGMutablePath() }

    /// Where the next shapes land. Moving it between two shapes draws a second
    /// picture on the same paths.
    var frame: Frame {
        didSet { (sine, cosine) = (sin(frame.turn), cos(frame.turn)) }
    }
    private var sine: CGFloat = 0
    private var cosine: CGFloat = 1

    init(frame: Frame) {
        self.frame = frame
        (sine, cosine) = (sin(frame.turn), cos(frame.turn))
    }

    /// Where a spot of the picture lands on the view.
    func at(_ spot: Spot) -> CGPoint {
        let x = spot.x * cosine - spot.y * sine
        let y = spot.x * sine + spot.y * cosine
        return CGPoint(x: frame.origin.x + frame.mirror * x * frame.scale,
                       y: frame.origin.y - y * frame.scale)
    }

    // MARK: Filled shapes

    /// A polygon, its corners rounded `smoothing` times.
    func polygon(_ ink: Ink, _ spots: [Spot], smoothing: Int = 0) {
        var spots = spots
        for _ in 0..<smoothing { spots = Self.rounded(spots) }
        let points = spots.map(at)
        guard points.count > 2 else { return }
        // Every piece of a path winds the same way, so pieces that overlap
        // merge instead of cancelling out.
        var area: CGFloat = 0
        for index in points.indices {
            let a = points[index], b = points[(index + 1) % points.count]
            area += a.x * b.y - b.x * a.y
        }
        let wound = area < 0 ? Array(points.reversed()) : points
        for target in [ink, ink.outline].compactMap({ $0 }) {
            paths[target.rawValue].addLines(between: wound)
            paths[target.rawValue].closeSubpath()
        }
    }

    func ellipse(_ ink: Ink, _ centre: Spot, rx: CGFloat, ry: CGFloat, turn: CGFloat = 0,
                 sides: Int = 20) {
        let (sine, cosine) = (sin(turn), cos(turn))
        polygon(ink, (0..<sides).map { step in
            let angle = CGFloat(step) / CGFloat(sides) * 2 * .pi
            let (x, y) = (cos(angle) * rx, sin(angle) * ry)
            return (centre.x + x * cosine - y * sine, centre.y + x * sine + y * cosine)
        })
    }

    func circle(_ ink: Ink, _ centre: Spot, _ radius: CGFloat) {
        ellipse(ink, centre, rx: radius, ry: radius)
    }

    /// A four-pointed glint.
    func star(_ ink: Ink, _ centre: Spot, _ radius: CGFloat) {
        polygon(ink, (0..<8).map { step in
            let angle = CGFloat(step) / 8 * 2 * .pi
            let reach = step.isMultiple(of: 2) ? radius : radius * 0.26
            return (centre.x + cos(angle) * reach, centre.y + sin(angle) * reach)
        })
    }

    /// A straight bar `width` thick.
    func bar(_ ink: Ink, _ a: Spot, _ b: Spot, _ width: CGFloat) {
        let (nx, ny) = Self.normal(a, b, width / 2)
        polygon(ink, [(a.x + nx, a.y + ny), (b.x + nx, b.y + ny),
                      (b.x - nx, b.y - ny), (a.x - nx, a.y - ny)])
    }

    /// A rounded bar, in one piece: wider at `a` than at `b` when the radii
    /// say so. The one shape for a limb, which has no joint to outline.
    func capsule(_ ink: Ink, _ a: Spot, _ b: Spot, _ ra: CGFloat, _ rb: CGFloat) {
        let (nx, ny) = Self.normal(a, b, 1)
        let (dx, dy) = (ny, -nx)
        var spots: [Spot] = []
        for step in 0...8 {
            let angle = CGFloat(step) / 8 * .pi
            let (c, s) = (cos(angle), sin(angle))
            spots.append((b.x + rb * (nx * c + dx * s), b.y + rb * (ny * c + dy * s)))
        }
        for step in 0...8 {
            let angle = CGFloat(step) / 8 * .pi
            let (c, s) = (cos(angle), sin(angle))
            spots.append((a.x - ra * (nx * c + dx * s), a.y - ra * (ny * c + dy * s)))
        }
        polygon(ink, spots)
    }

    /// A bar through several spots, a round joint at each.
    func line(_ ink: Ink, _ spots: [Spot], _ width: CGFloat) {
        for (a, b) in zip(spots, spots.dropFirst()) { bar(ink, a, b, width) }
        for spot in spots { circle(ink, spot, width / 2) }
    }

    // MARK: Stroked lines

    /// An open line through the spots, for an ink whose layer strokes it: the
    /// width is the layer's, so the line is as thick everywhere.
    func stroke(_ ink: Ink, _ spots: [Spot]) {
        let points = spots.map(at)
        guard let first = points.first, points.count > 1 else { return }
        for target in [ink, ink.outline].compactMap({ $0 }) {
            paths[target.rawValue].move(to: first)
            paths[target.rawValue].addLines(between: points)
        }
    }

    // MARK: Curves

    /// A cubic curve through four spots, sampled.
    static func bezier(_ a: Spot, _ b: Spot, _ c: Spot, _ d: Spot, steps: Int = 8) -> [Spot] {
        (0...steps).map { step in
            let t = CGFloat(step) / CGFloat(steps), s = 1 - t
            let (f0, f1, f2, f3) = (s * s * s, 3 * s * s * t, 3 * s * t * t, t * t * t)
            return (f0 * a.x + f1 * b.x + f2 * c.x + f3 * d.x,
                    f0 * a.y + f1 * b.y + f2 * c.y + f3 * d.y)
        }
    }

    /// An arc of an ellipse, from one angle to another (radians, 0 to the
    /// right and counter-clockwise), sampled.
    static func arc(_ centre: Spot, rx: CGFloat, ry: CGFloat, from start: CGFloat, to end: CGFloat,
                    steps: Int = 10) -> [Spot] {
        (0...steps).map { step in
            let angle = start + (end - start) * CGFloat(step) / CGFloat(steps)
            return (centre.x + cos(angle) * rx, centre.y + sin(angle) * ry)
        }
    }

    /// Chaikin's corner cutting: each corner is replaced by two points a
    /// quarter of the way along its edges.
    static func rounded(_ spots: [Spot]) -> [Spot] {
        var result: [Spot] = []
        for index in spots.indices {
            let a = spots[index], b = spots[(index + 1) % spots.count]
            result.append((0.75 * a.x + 0.25 * b.x, 0.75 * a.y + 0.25 * b.y))
            result.append((0.25 * a.x + 0.75 * b.x, 0.25 * a.y + 0.75 * b.y))
        }
        return result
    }

    /// The vector of length `length` at right angles to the way from `a` to `b`.
    private static func normal(_ a: Spot, _ b: Spot, _ length: CGFloat) -> (CGFloat, CGFloat) {
        let (dx, dy) = (b.x - a.x, b.y - a.y)
        let reach = max(0.0001, (dx * dx + dy * dy).squareRoot())
        return (-dy / reach * length, dx / reach * length)
    }
}

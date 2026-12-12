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
        /// The spot of the picture that sits on the origin: a part drawn where
        /// it stands in a whole turns about its own pivot, not about the feet.
        var pan: Spot = (0, 0)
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
        let (px, py) = (spot.x - frame.pan.x, spot.y - frame.pan.y)
        let x = px * cosine - py * sine
        let y = px * sine + py * cosine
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

    /// A thick line through the spots, in one piece: as wide at each spot as
    /// `widths` says (a single width serves them all), round at both ends.
    /// The shape for an arm, a leg or a tail that bends, which has no joint
    /// to outline.
    func ribbon(_ ink: Ink, _ spots: [Spot], _ widths: [CGFloat]) {
        guard spots.count > 1, !widths.isEmpty else { return }
        func radius(_ index: Int) -> CGFloat { widths[min(index, widths.count - 1)] / 2 }
        // The way each spot faces: across the two segments that meet there.
        let normals = spots.indices.map { index in
            Self.normal(spots[max(0, index - 1)], spots[min(spots.count - 1, index + 1)], 1)
        }
        var left: [Spot] = [], right: [Spot] = []
        for (index, spot) in spots.enumerated() {
            let (nx, ny) = normals[index], r = radius(index)
            left.append((spot.x + nx * r, spot.y + ny * r))
            right.append((spot.x - nx * r, spot.y - ny * r))
        }
        func cap(at index: Int, forward: CGFloat) -> [Spot] {
            let (nx, ny) = normals[index], r = radius(index)
            let (dx, dy) = (ny * forward, -nx * forward)
            return (1..<6).map { step in
                let angle = CGFloat(step) / 6 * .pi
                let (c, s) = (cos(angle) * forward, sin(angle))
                return (spots[index].x + r * (nx * c + dx * s), spots[index].y + r * (ny * c + dy * s))
            }
        }
        polygon(ink, left + cap(at: spots.count - 1, forward: 1)
                + right.reversed() + cap(at: 0, forward: -1))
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

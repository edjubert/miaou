import CoreGraphics
import Foundation

/// How Santa's sleigh is drawn: vector paths, one per colour, from its bare
/// state: where its runner is and which way it goes. Two reindeer fly ahead
/// of it, the sleigh rides the snow with Santa in it, a sack and a gift or
/// two, and sparks of gold dust hang in its wake.
///
/// Everything is drawn in cat heights, facing the way it goes: `s` runs
/// *behind* the tip of the leading runner (the reindeer are at negative `s`)
/// and `y` up from the floor of the view. The legs of the reindeer gallop
/// with the ground covered, a stride every seven cat heights, so that a team
/// crossing the screen in a few seconds shows a gait and not a flicker.
enum SleighArt {
    /// One colour of the picture, in the order it is painted, back to front.
    /// The outlines of the pale colours are drawn as inks of their own,
    /// stroked under the fill: a line round the whole of a shape, never
    /// across the joins inside it.
    enum Ink: Int, CaseIterable {
        case sack, green, blue, limb, deer, fawn, coat, skin
        case whiteOutline, white, sleigh, goldOutline, gold, ink, shade, glow, nose, spark

        var colour: CGColor {
            switch self {
            case .sack: return CGColor(red: 0.62, green: 0.43, blue: 0.25, alpha: 1)
            case .green: return CGColor(red: 0.16, green: 0.62, blue: 0.36, alpha: 1)
            case .blue: return CGColor(red: 0.22, green: 0.48, blue: 0.86, alpha: 1)
            case .limb: return CGColor(red: 0.36, green: 0.23, blue: 0.14, alpha: 1)
            case .deer: return CGColor(red: 0.69, green: 0.47, blue: 0.27, alpha: 1)
            case .fawn: return CGColor(red: 0.91, green: 0.78, blue: 0.60, alpha: 1)
            case .coat: return CGColor(red: 0.89, green: 0.15, blue: 0.17, alpha: 1)
            case .skin: return CGColor(red: 0.98, green: 0.80, blue: 0.70, alpha: 1)
            case .whiteOutline: return CGColor(red: 0.50, green: 0.58, blue: 0.72, alpha: 0.9)
            case .white: return CGColor(red: 0.99, green: 0.99, blue: 0.99, alpha: 1)
            case .sleigh: return CGColor(red: 0.62, green: 0.07, blue: 0.12, alpha: 1)
            case .goldOutline: return CGColor(red: 0.64, green: 0.45, blue: 0.08, alpha: 0.85)
            case .gold: return CGColor(red: 0.98, green: 0.79, blue: 0.20, alpha: 1)
            case .ink: return CGColor(red: 0.14, green: 0.10, blue: 0.10, alpha: 1)
            case .shade: return CGColor(red: 0, green: 0, blue: 0, alpha: 0.2)
            case .glow: return CGColor(red: 1, green: 0.2, blue: 0.2, alpha: 0.3)
            case .nose: return CGColor(red: 1, green: 0.15, blue: 0.15, alpha: 1)
            case .spark: return CGColor(red: 1, green: 0.84, blue: 0.32, alpha: 0.95)
            }
        }

        /// The ink drawn under this one as its outline, for the colours that
        /// would be lost over a white window.
        var outline: Ink? {
            switch self {
            case .white: return .whiteOutline
            case .gold: return .goldOutline
            default: return nil
            }
        }

        /// True for the inks that are a line round a shape rather than a fill.
        var isOutline: Bool { self == .whiteOutline || self == .goldOutline }
    }

    /// A spot of the picture: how far behind the runner's tip, and how high
    /// above the floor, in cat heights.
    typealias Spot = (s: CGFloat, y: CGFloat)

    /// One frame: a path per ink, in the order of `Ink.allCases`.
    static func paths(for sleigh: Sleigh, in size: CGSize) -> [CGPath] {
        let unit = sleigh.petHeight
        guard size.width > 0, unit > 0 else { return Ink.allCases.map { _ in CGMutablePath() } }
        let canvas = Canvas(front: sleigh.front, sign: sleigh.heading, unit: unit,
                            floor: size.height - 1)
        // The ground it has covered turns the legs and drifts the sparks, a
        // stride every seven cat heights: however fast it crosses, a frame
        // moves them a fraction of a cycle and they do not strobe.
        let phase = sleigh.run(in: size) / (7 * unit) * 2 * .pi
        drawSleigh(canvas)
        drawSanta(canvas)
        drawTeam(canvas, phase: phase)
        drawSparks(canvas, phase: phase)
        return Ink.allCases.map { canvas.paths[$0.rawValue] }
    }

    // MARK: Canvas

    /// The paths being drawn, and how a spot of the picture becomes a point of
    /// the view, whichever way the sleigh goes.
    private final class Canvas {
        let paths = Ink.allCases.map { _ in CGMutablePath() }
        let front: CGFloat, sign: CGFloat, unit: CGFloat, floor: CGFloat

        init(front: CGFloat, sign: CGFloat, unit: CGFloat, floor: CGFloat) {
            self.front = front
            self.sign = sign
            self.unit = unit
            self.floor = floor
        }

        func at(_ spot: Spot) -> CGPoint {
            CGPoint(x: front - sign * spot.s * unit, y: floor - spot.y * unit)
        }

        /// A polygon, its corners rounded `smoothing` times.
        func polygon(_ ink: Ink, _ spots: [Spot], smoothing: Int = 0) {
            var spots = spots
            for _ in 0..<smoothing { spots = Self.rounded(spots) }
            let points = spots.map(at)
            guard points.count > 2 else { return }
            // Every piece of a path winds the same way, so pieces that
            // overlap merge instead of cancelling out.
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

        func ellipse(_ ink: Ink, _ centre: Spot, rx: CGFloat, ry: CGFloat) {
            polygon(ink, (0..<20).map { step in
                let angle = CGFloat(step) / 20 * 2 * .pi
                return (centre.s + cos(angle) * rx, centre.y + sin(angle) * ry)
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
                return (centre.s + cos(angle) * reach, centre.y + sin(angle) * reach)
            })
        }

        /// A straight bar `width` thick.
        func bar(_ ink: Ink, _ a: Spot, _ b: Spot, _ width: CGFloat) {
            let ds = b.s - a.s, dy = b.y - a.y
            let length = max(0.0001, (ds * ds + dy * dy).squareRoot())
            let (ns, ny) = (-dy / length * width / 2, ds / length * width / 2)
            polygon(ink, [(a.s + ns, a.y + ny), (b.s + ns, b.y + ny),
                          (b.s - ns, b.y - ny), (a.s - ns, a.y - ny)])
        }

        /// A bar through several spots, a round joint at each.
        func line(_ ink: Ink, _ spots: [Spot], _ width: CGFloat) {
            for (a, b) in zip(spots, spots.dropFirst()) { bar(ink, a, b, width) }
            for spot in spots { circle(ink, spot, width / 2) }
        }

        /// Chaikin's corner cutting: each corner is replaced by two points a
        /// quarter of the way along its edges.
        static func rounded(_ spots: [Spot]) -> [Spot] {
            var result: [Spot] = []
            for index in spots.indices {
                let a = spots[index], b = spots[(index + 1) % spots.count]
                result.append((0.75 * a.s + 0.25 * b.s, 0.75 * a.y + 0.25 * b.y))
                result.append((0.25 * a.s + 0.75 * b.s, 0.25 * a.y + 0.75 * b.y))
            }
            return result
        }
    }

    // MARK: The sleigh

    /// The sleigh itself: a golden runner curled at the front, a red body
    /// with a scrolled dashboard and a stripe, a sack and two gifts.
    private static func drawSleigh(_ canvas: Canvas) {
        // The runner, which clears the snow: its tip is the front of it all.
        canvas.line(.gold, [(1.68, 0.05), (1.16, 0.045), (0.56, 0.045), (0.2, 0.05), (0.06, 0.09),
                            (0.01, 0.17), (0.04, 0.25), (0.13, 0.29)], 0.05)
        canvas.bar(.gold, (0.58, 0.05), (0.62, 0.2), 0.034)
        canvas.bar(.gold, (1.36, 0.05), (1.36, 0.2), 0.034)

        // The sack and the gifts, behind the rim.
        canvas.polygon(.sack, [(1.28, 0.38), (1.7, 0.38), (1.8, 0.6), (1.72, 0.86), (1.56, 0.98),
                               (1.44, 0.88), (1.3, 0.66)], smoothing: 2)
        canvas.circle(.gold, (1.56, 0.94), 0.034)
        canvas.polygon(.green, [(0.4, 0.4), (0.7, 0.4), (0.7, 0.6), (0.4, 0.6)])
        canvas.polygon(.blue, [(0.47, 0.6), (0.64, 0.6), (0.64, 0.72), (0.47, 0.72)])
        canvas.bar(.gold, (0.55, 0.4), (0.55, 0.6), 0.034)
        canvas.bar(.gold, (0.4, 0.5), (0.7, 0.5), 0.034)
        canvas.bar(.gold, (0.47, 0.66), (0.64, 0.66), 0.026)
        canvas.circle(.gold, (0.555, 0.74), 0.03)

        // The body: a basket with a rim that sags in the middle, a flared
        // back, and a dashboard that rises and curls over at the front.
        let body: [Spot] = [(0.3, 0.17), (1.56, 0.17), (1.74, 0.32), (1.82, 0.52), (1.7, 0.5),
                            (1.56, 0.44), (1.0, 0.4), (0.58, 0.42), (0.4, 0.48), (0.32, 0.6),
                            (0.24, 0.7), (0.12, 0.7), (0.06, 0.6), (0.1, 0.42), (0.18, 0.27)]
        canvas.polygon(.sleigh, body, smoothing: 2)
        // A shade on the lower back of it, to round it.
        canvas.polygon(.shade, [(1.0, 0.21), (1.5, 0.21), (1.68, 0.34), (1.72, 0.4), (1.26, 0.4)],
                       smoothing: 1)
        // The gold: a stripe under the rim, a scroll at each end.
        canvas.bar(.gold, (0.5, 0.33), (1.62, 0.33), 0.03)
        canvas.circle(.gold, (0.19, 0.6), 0.045)
        canvas.circle(.gold, (1.76, 0.5), 0.034)
    }

    // MARK: Santa

    /// Santa sitting in the sleigh, facing the way it goes: a red coat, a white
    /// beard, a hat that falls over behind him, an arm out to the reins.
    private static func drawSanta(_ canvas: Canvas) {
        canvas.polygon(.coat, [(0.72, 0.36), (1.3, 0.36), (1.32, 0.6), (1.22, 0.78), (0.96, 0.84),
                               (0.78, 0.74), (0.72, 0.56)], smoothing: 2)
        // An arm to the reins, a mitten at the end of it.
        canvas.line(.coat, [(1.02, 0.68), (0.86, 0.62), (0.68, 0.76)], 0.11)
        canvas.circle(.white, (0.64, 0.8), 0.058)
        // The head, with its nose out in front.
        canvas.ellipse(.skin, (0.9, 0.95), rx: 0.115, ry: 0.12)
        canvas.circle(.skin, (0.785, 0.935), 0.036)
        // The beard hangs on his chest, the moustache stands out in front.
        canvas.polygon(.white, [(0.8, 0.91), (1.02, 0.93), (1.07, 0.8), (0.99, 0.64), (0.88, 0.58),
                                (0.77, 0.7)], smoothing: 2)
        canvas.ellipse(.white, (0.775, 0.895), rx: 0.065, ry: 0.03)
        canvas.circle(.ink, (0.845, 0.975), 0.014)
        // The hat: a red cone that flops behind, its band and pompom white.
        canvas.polygon(.coat, [(0.78, 1.04), (0.8, 1.13), (1.06, 1.24), (1.3, 1.2), (1.5, 1.09),
                               (1.37, 1.1), (1.2, 1.06), (1.04, 1.06)], smoothing: 2)
        canvas.polygon(.white, [(0.77, 1.0), (1.05, 1.02), (1.06, 1.1), (0.78, 1.08)], smoothing: 2)
        canvas.circle(.white, (1.52, 1.08), 0.055)
    }

    // MARK: The team

    /// Two reindeer in a harness, the lead one with a red nose, pulling the
    /// sleigh by a line from collar to collar to the scroll of its dashboard.
    private static func drawTeam(_ canvas: Canvas, phase: CGFloat) {
        let lead: CGFloat = -2.42, second: CGFloat = -1.12
        reindeer(canvas, at: lead, phase: phase, leads: true)
        reindeer(canvas, at: second, phase: phase + 1.1, leads: false)
        // The traces: collar to collar, then down to the sleigh, and the reins
        // from Santa's mitten up to the second reindeer.
        canvas.line(.gold, [(lead - 0.2, 0.98), (second - 0.2, 0.98), (second + 0.22, 0.9),
                            (0.19, 0.62)], 0.014)
        canvas.line(.gold, [(0.64, 0.8), (second - 0.2, 1.0)], 0.01)
    }

    /// One reindeer flying, facing the way it goes: its legs first, so that its
    /// body covers their tops, then the body, the neck, the head, the antlers.
    private static func reindeer(_ canvas: Canvas, at c: CGFloat, phase: CGFloat, leads: Bool) {
        // Everything is drawn about the middle of the body, in cat heights
        // scaled by `k`: `at` says where, `big` how big.
        let k: CGFloat = 1.1
        let y0 = 1.0 + 0.03 * sin(phase * 2 + c * 3)
        func at(_ s: CGFloat, _ y: CGFloat) -> Spot { (c + s * k, y0 + y * k) }
        func big(_ size: CGFloat) -> CGFloat { size * k }

        // Legs: the front pair reaches forward as the hind pair pushes back.
        for (hip, offset) in [(-0.2, CGFloat(0)), (-0.1, 0.5), (0.2, .pi), (0.3, .pi + 0.5)] {
            let swing = sin(phase + offset)
            let top = at(hip, -0.08)
            let foot: Spot = (top.s - big(0.26) * swing, top.y - big(0.36) + big(0.1) * max(0, swing))
            let knee: Spot = ((top.s + foot.s) / 2 + big(0.05), (top.y + foot.y) / 2 + big(0.04))
            canvas.bar(.limb, top, knee, big(0.07))
            canvas.bar(.limb, knee, foot, big(0.05))
            canvas.circle(.ink, foot, big(0.033))
        }
        // Antlers, behind the head: a beam that sweeps back, with its tines.
        canvas.line(.limb, [at(-0.5, 0.28), at(-0.4, 0.46), at(-0.26, 0.55)], big(0.024))
        canvas.line(.limb, [at(-0.44, 0.38), at(-0.53, 0.5)], big(0.02))
        canvas.line(.limb, [at(-0.36, 0.5), at(-0.37, 0.64)], big(0.02))
        canvas.line(.limb, [at(-0.3, 0.54), at(-0.2, 0.65)], big(0.02))
        // The body, the chest, the neck, the head and the muzzle.
        canvas.ellipse(.deer, at(0, 0), rx: big(0.3), ry: big(0.15))
        canvas.ellipse(.deer, at(-0.14, 0.03), rx: big(0.17), ry: big(0.16))
        canvas.bar(.deer, at(-0.22, 0.06), at(-0.46, 0.22), big(0.14))
        canvas.ellipse(.deer, at(-0.52, 0.22), rx: big(0.105), ry: big(0.075))
        canvas.ellipse(.fawn, at(-0.63, 0.17), rx: big(0.055), ry: big(0.045))
        canvas.ellipse(.deer, at(-0.45, 0.32), rx: big(0.03), ry: big(0.055))
        // A pale belly and a white tail.
        canvas.ellipse(.fawn, at(0.02, -0.1), rx: big(0.22), ry: big(0.04))
        canvas.circle(.white, at(0.31, 0.08), big(0.055))
        // The harness: a collar, a strap and a few bells.
        canvas.bar(.gold, at(-0.2, 0.15), at(-0.15, -0.11), big(0.034))
        canvas.bar(.gold, at(-0.18, 0.15), at(0.18, 0.15), big(0.024))
        for bell in 0..<3 {
            canvas.circle(.gold, at(-0.19 + 0.045 * CGFloat(bell), -0.02 - 0.025 * CGFloat(bell)), big(0.026))
        }
        // The eye, the nostril, and the nose that lights the way.
        canvas.circle(.ink, at(-0.54, 0.24), big(0.016))
        if leads {
            canvas.circle(.glow, at(-0.69, 0.17), big(0.1))
            canvas.circle(.nose, at(-0.69, 0.17), big(0.042))
        } else {
            canvas.circle(.ink, at(-0.69, 0.17), big(0.03))
        }
    }

    // MARK: Sparks

    /// Gold dust hung in the wake of the sleigh: each lives one cycle of the
    /// phase, drifting back and growing, then fading, to nothing. The larger
    /// ones are glints.
    private static func drawSparks(_ canvas: Canvas, phase: CGFloat) {
        let count = 14
        for index in 0..<count {
            let cycle = phase / (2 * .pi) * 0.55 + CGFloat(index) / CGFloat(count)
            let t = cycle - cycle.rounded(.down)
            let s = 1.7 + 0.9 * t
            let y = 0.28 + 0.85 * hash(index, 1) + 0.08 * sin(phase * 1.5 + CGFloat(index))
            let radius = (0.016 + 0.02 * hash(index, 2)) * sin(t * .pi)
            guard radius > 0.002 else { continue }
            if hash(index, 3) > 0.5 {
                canvas.star(.spark, (s, y), radius * 2.2)
            } else {
                canvas.circle(.spark, (s, y), radius)
            }
        }
    }

    /// A stable pseudo-random number in 0..<1 for a spark.
    private static func hash(_ index: Int, _ salt: Int) -> CGFloat {
        let value = sin(Double(index * 127 + salt * 311) * 12.9898) * 43758.5453
        return CGFloat(value - value.rounded(.down))
    }
}

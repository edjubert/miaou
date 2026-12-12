import CoreGraphics
import Foundation

/// How the wave that washes the summer beach is drawn: a breaking wave seen
/// from the side, its lip curling over a hollow, foam on the lip and the
/// crest and at the foot, spray flung ahead of it.
///
/// It is drawn from the bare state of a `Beach.Wave`, the position of its
/// front and the way it goes, and the width of the screen it crosses. How tall
/// it stands, how far its lip has curled and how much foam it carries all
/// follow from how far across it has got, so the model has nothing to carry
/// for the picture and the behaviour can change without touching it.
///
/// The front is the most advanced point of the drawing, the foot of the wave:
/// what the model sweeps at the front is what the picture is about to cover.
enum BeachWave {
    /// One frame of the wave, a path per layer from the back to the front,
    /// and how opaque it all is: it fades in as it comes onto the screen and
    /// out as it leaves, so it never appears or vanishes on a pixel.
    struct Paths {
        let deep: CGPath
        let water: CGPath
        let crest: CGPath
        let foam: CGPath
        let spray: CGPath
        let opacity: CGFloat

        static let none = Paths(deep: CGMutablePath(), water: CGMutablePath(),
                                crest: CGMutablePath(), foam: CGMutablePath(),
                                spray: CGMutablePath(), opacity: 0)
    }

    /// How long the body of the wave trails behind its foot, in wave heights.
    static let length: CGFloat = 2.8

    /// The wave as it stands this frame. `height` is how high it stands at its
    /// fullest, `ground` the line it washes over, and the bottom edge of
    /// `size` where the water ends.
    static func paths(for wave: Beach.Wave, in size: CGSize, ground: CGFloat,
                      height: CGFloat) -> Paths {
        guard size.width > 0, height > 0, wave.heading != 0 else { return .none }
        let pose = Pose(wave, width: size.width, height: height)
        let plane = Plane(front: wave.front, sign: wave.heading > 0 ? 1 : -1,
                          unit: pose.unit, ground: ground, bottom: size.height)

        // The long back of the wave, the crest, the lip hanging over a hollow,
        // and the face that goes down to the foot.
        let peak: Spot = (0.5, back(0.5, pose))
        let tip: Spot = (0.04 + 0.34 * (1 - pose.curl), 0.66 + 0.18 * (1 - pose.curl))
        let hollow: Spot = (0.3 + 0.16 * pose.curl, 0.40 + 0.06 * pose.curl)
        let slope: [Spot] = (0...20).map { step in
            let d = length - (length - peak.d) * CGFloat(step) / 20
            return (d, back(d, pose))
        }
        let lip = curve(peak, (0.4, 1.08), (tip.d + 0.12, 1.0), tip, steps: 8)
        let under = curve(tip, (tip.d + 0.1, tip.y + 0.08), (hollow.d - 0.06, hollow.y + 0.3),
                          hollow, steps: 6)
        let face = curve(hollow, (hollow.d - 0.01, hollow.y - 0.16), (0.2, 0.09), (0, 0), steps: 8)

        let water = CGMutablePath()
        let outline = slope + lip.dropFirst() + under.dropFirst() + face.dropFirst()
        water.move(to: plane.low(length))
        outline.forEach { water.addLine(to: plane.at($0)) }
        water.addLine(to: plane.low(0))
        water.closeSubpath()

        return Paths(deep: deep(pose, plane: plane, face: face),
                     water: water,
                     crest: crest(plane: plane, slope: slope, lip: lip),
                     foam: foam(pose, plane: plane, lip: lip, face: face),
                     spray: spray(pose, plane: plane),
                     opacity: pose.opacity)
    }

    // MARK: Where the wave is in its crossing

    /// What the wave is made of at this point of its crossing: it comes in
    /// small and barely curled, rises and curls over, and falls apart into
    /// foam towards the far edge.
    struct Pose {
        /// 0 where it comes in, 1 where it leaves.
        let progress: CGFloat
        /// How high it stands now, in points.
        let unit: CGFloat
        /// How far its lip has curled, from a ramp (0) to a barrel (1).
        let curl: CGFloat
        /// Turns with the distance it has run, for the foam to churn.
        let phase: CGFloat
        let opacity: CGFloat

        init(_ wave: Beach.Wave, width: CGFloat, height: CGFloat) {
            let margin = Beach.waveStart
            let run = wave.heading > 0 ? wave.front + margin : width + margin - wave.front
            progress = min(1, max(0, run / (width + 2 * margin)))
            let grow = BeachWave.smooth(0, 0.18, progress)
            let settle = BeachWave.smooth(0.8, 1, progress)
            unit = height * (0.55 + 0.45 * grow) * (1 - 0.4 * settle)
            curl = (0.3 + 0.7 * BeachWave.smooth(0, 0.3, progress)) * (1 - 0.75 * settle)
            // Fast as it goes, the foam must not strobe: it turns at a few
            // cycles a second, not with every frame's travel.
            phase = run / (7 * height) * 2 * .pi
            opacity = BeachWave.smooth(0, 0.06, progress) * (1 - BeachWave.smooth(0.9, 1, progress))
        }
    }

    /// A spot of the wave: how far behind its foot, and how high above the
    /// sand, in wave heights.
    typealias Spot = (d: CGFloat, y: CGFloat)

    /// Turns spots into points of the view, whichever way the wave goes.
    private struct Plane {
        let front: CGFloat
        let sign: CGFloat
        let unit: CGFloat
        let ground: CGFloat
        let bottom: CGFloat

        func at(_ spot: Spot) -> CGPoint { at(spot.d, spot.y) }
        func at(_ d: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: front - sign * d * unit, y: ground - y * unit)
        }
        /// The same place, on the bottom edge of the view.
        func low(_ d: CGFloat) -> CGPoint { CGPoint(x: front - sign * d * unit, y: bottom) }
    }

    // MARK: Shapes

    /// 0 below `from`, 1 above `to`, an S in between.
    static func smooth(_ from: CGFloat, _ to: CGFloat, _ value: CGFloat) -> CGFloat {
        let t = min(1, max(0, (value - from) / (to - from)))
        return t * t * (3 - 2 * t)
    }

    /// A cubic curve through four spots, sampled.
    private static func curve(_ a: Spot, _ b: Spot, _ c: Spot, _ e: Spot, steps: Int) -> [Spot] {
        (0...steps).map { step in
            let t = CGFloat(step) / CGFloat(steps), s = 1 - t
            let (f0, f1, f2, f3) = (s * s * s, 3 * s * s * t, 3 * s * t * t, t * t * t)
            return (f0 * a.d + f1 * b.d + f2 * c.d + f3 * e.d,
                    f0 * a.y + f1 * b.y + f2 * c.y + f3 * e.y)
        }
    }

    /// The surface behind the crest: a long slope down to the sand, with a
    /// swell running through it, tapering to nothing at the tail.
    private static func back(_ d: CGFloat, _ pose: Pose) -> CGFloat {
        let t = min(1, max(0, (d - 0.5) / (length - 0.5)))
        let slope = pow(1 - smooth(0, 1, t), 1.5)
        let swell = 0.05 * sin(t * 2.4 * .pi + pose.phase * 0.5) * (0.4 + 0.6 * t)
        return (0.1 + 0.9 * slope + swell) * (1 - smooth(0.9, 1, t))
    }

    /// The darker water low in the body, behind the face.
    private static func deep(_ pose: Pose, plane: Plane, face: [Spot]) -> CGPath {
        let path = CGMutablePath()
        let foot = face.filter { $0.y <= 0.34 }
        guard let first = foot.first else { return path }
        func top(_ d: CGFloat) -> CGFloat {
            let t = min(1, max(0, (d - 0.5) / (length - 0.5)))
            let swell = 0.3 + 0.03 * sin(d * 3.1 + pose.phase * 0.6)
            return min(0.5 * back(d, pose), swell) * (1 - smooth(0.85, 1, t))
        }
        path.move(to: plane.low(length))
        let reach = first.d + 0.03
        for step in 0...16 {
            let d = length - (length - reach) * CGFloat(step) / 16
            path.addLine(to: plane.at(d, top(d)))
        }
        foot.forEach { path.addLine(to: plane.at($0.d + 0.03, $0.y)) }
        path.addLine(to: plane.low(0.03))
        path.closeSubpath()
        return path
    }

    /// The pale band under the surface, thickest at the crest, thinning along
    /// the lip and down the back.
    private static func crest(plane: Plane, slope: [Spot], lip: [Spot]) -> CGPath {
        let path = CGMutablePath()
        let along = slope.filter { $0.d <= 1.9 } + lip.dropFirst()
        guard along.count > 2 else { return path }
        func thickness(_ index: Int) -> CGFloat {
            let behind = along.filter { $0.d <= 1.9 && $0.d >= 0.5 }.count
            if index < behind - 1 {
                return 0.14 * smooth(0, 1, CGFloat(index) / CGFloat(max(1, behind - 1)))
            }
            let f = CGFloat(index - behind + 1) / CGFloat(max(1, along.count - behind))
            return 0.14 * (1 - f) + 0.01
        }
        let upper = along.map(plane.at)
        let lower = along.enumerated().map { plane.at($0.element.d, $0.element.y - thickness($0.offset)) }
        path.addLines(between: upper + lower.reversed())
        path.closeSubpath()
        return path
    }

    /// Foam on the lip, flecks on the back of the crest, froth at the foot and
    /// a lace of it ahead on the sand. Its bubbles churn with the phase.
    private static func foam(_ pose: Pose, plane: Plane, lip: [Spot], face: [Spot]) -> CGPath {
        let path = CGMutablePath()
        func blob(_ d: CGFloat, _ y: CGFloat, _ radius: CGFloat, flat: CGFloat = 1) {
            let r = radius * plane.unit
            path.addEllipse(in: CGRect(x: plane.at(d, y).x - r, y: plane.at(d, y).y - r * flat,
                                       width: 2 * r, height: 2 * r * flat))
        }
        // A white band along the lip, thicker towards the tip, bubbly below.
        var upper: [CGPoint] = [], lower: [CGPoint] = []
        for (index, spot) in lip.enumerated() {
            let f = CGFloat(index) / CGFloat(max(1, lip.count - 1))
            let bubbles = 0.025 * sin(pose.phase * 1.3 + CGFloat(index) * 2.2)
            upper.append(plane.at(spot.d, spot.y + 0.03))
            lower.append(plane.at(spot.d, spot.y - (0.05 + 0.05 * f + bubbles)))
        }
        path.addLines(between: upper + lower.reversed())
        path.closeSubpath()
        // A white cap along the back of the crest, ragged underneath and
        // thinning to nothing.
        var cap: [CGPoint] = [], ragged: [CGPoint] = []
        for step in 0...14 {
            let d = 0.5 + 0.07 * CGFloat(step)
            let fade = 1 - CGFloat(step) / 14
            let wobble = 0.5 + 0.5 * sin(pose.phase * 1.1 + d * 11)
            cap.append(plane.at(d, back(d, pose) + 0.006))
            ragged.append(plane.at(d, back(d, pose) - fade * (0.02 + 0.022 * wobble)))
        }
        path.addLines(between: cap + ragged.reversed())
        path.closeSubpath()
        // Bubbles under it, no two alike.
        for index in 0..<6 {
            let d = 0.72 + 0.19 * CGFloat(index) + 0.06 * hash(index, 7)
            let radius = (0.014 + 0.017 * hash(index, 6)) * (0.7 + 0.3 * sin(pose.phase + CGFloat(index) * 1.9))
            blob(d, back(d, pose) - 0.06 - 0.05 * hash(index, 3), radius)
        }
        // Froth up the face from the foot.
        for (index, spot) in face.reversed().filter({ $0.y < 0.26 }).enumerated() {
            blob(spot.d + 0.02, spot.y, 0.035 + 0.012 * sin(pose.phase * 0.8 + CGFloat(index)))
        }
        // Lace on the sand at the foot, a hair ahead of it.
        for index in 0..<4 {
            blob(-0.06 + 0.06 * CGFloat(index), 0.02, 0.05 + 0.015 * hash(index, 5), flat: 0.35)
        }
        return path
    }

    /// Drops flung off the lip, ahead and up, which fall again: each lives a
    /// short cycle of the phase and shrinks as it goes.
    private static func spray(_ pose: Pose, plane: Plane) -> CGPath {
        let path = CGMutablePath()
        let count = 10
        for index in 0..<count {
            let cycle = pose.phase / (2 * .pi) * 0.75 + CGFloat(index) / CGFloat(count)
            let t = cycle - cycle.rounded(.down)
            let forward = 0.5 + 0.7 * hash(index, 1), lift = 0.55 + 0.55 * hash(index, 2)
            let d = 0.22 - forward * t * (0.3 + 0.7 * pose.curl)
            let y = 0.98 + lift * t - 1.9 * t * t
            guard y > 0.1 else { continue }
            let radius = (0.014 + 0.018 * hash(index, 4)) * (1 - 0.6 * t) * plane.unit
            let at = plane.at(d, y)
            path.addEllipse(in: CGRect(x: at.x - radius, y: at.y - radius,
                                       width: 2 * radius, height: 2 * radius))
        }
        return path
    }

    /// A stable pseudo-random number in 0..<1 for a drop or a bubble.
    private static func hash(_ index: Int, _ salt: Int) -> CGFloat {
        let value = sin(Double(index * 127 + salt * 311) * 12.9898) * 43758.5453
        return CGFloat(value - value.rounded(.down))
    }
}

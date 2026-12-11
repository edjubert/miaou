import CoreGraphics
import Foundation

/// How the summer beach is drawn: vector paths, one per layer, in the view's
/// y-down space. An item is sketched in its own unit square and stretched
/// onto its box, so every size shares the same silhouettes. The crabs, which
/// move, are drawn apart, a frame at a time.
enum BeachArt {
    // MARK: Colours

    /// The side of a castle the light reaches, and the side it misses.
    static let lightSand = CGColor(red: 0.96, green: 0.86, blue: 0.62, alpha: 0.98)
    static let shadeSand = CGColor(red: 0.82, green: 0.67, blue: 0.43, alpha: 0.98)
    /// Doors, windows, poles and frames: damp sand and old wood.
    static let dampSand = CGColor(red: 0.50, green: 0.37, blue: 0.21, alpha: 0.85)
    /// A thin edge, so pale sand and white canvas still read over a white window.
    static let outline = CGColor(red: 0.58, green: 0.44, blue: 0.25, alpha: 0.6)
    /// The strip of beach everything is planted in.
    static let floorSand = CGColor(red: 0.89, green: 0.76, blue: 0.51, alpha: 0.97)
    /// White canvas: the stripes that go with the vivid ones, a beard, a shell.
    static let canvas = CGColor(red: 0.98, green: 0.97, blue: 0.92, alpha: 1)
    /// Pale pink: the inside of a shell, a face.
    static let peach = CGColor(red: 0.97, green: 0.80, blue: 0.72, alpha: 1)
    /// Tyres, frames, posts and hair: nearly black.
    static let ink = CGColor(red: 0.16, green: 0.14, blue: 0.14, alpha: 0.95)
    /// A pale halo under the ink: nothing on a white window, an edge on a dark
    /// wallpaper, where black wheels would vanish.
    static let halo = CGColor(red: 1, green: 1, blue: 1, alpha: 0.3)
    /// Plastic and dyed canvas: vivid on purpose, nothing else on the beach is.
    static let toyColours: [CGColor] = [
        CGColor(red: 0.92, green: 0.17, blue: 0.20, alpha: 1),   // red
        CGColor(red: 0.12, green: 0.47, blue: 0.95, alpha: 1),   // blue
        CGColor(red: 1.00, green: 0.80, blue: 0.08, alpha: 1),   // yellow
        CGColor(red: 0.13, green: 0.72, blue: 0.36, alpha: 1),   // green
        CGColor(red: 1.00, green: 0.50, blue: 0.08, alpha: 1),   // orange
        CGColor(red: 0.98, green: 0.32, blue: 0.62, alpha: 1),   // pink
    ]
    /// Laid over a vivid thing to darken its far side, whatever its colour.
    static let shadow = CGColor(red: 0, green: 0, blue: 0, alpha: 0.2)
    /// The wave that washes the beach when the desktop changes, and its foam.
    static let seaWater = CGColor(red: 0.42, green: 0.76, blue: 0.90, alpha: 0.55)
    static let foam = CGColor(red: 1, green: 1, blue: 1, alpha: 0.85)
    /// The grains a fallen item throws up: three tones of sand.
    static let grainColours: [(CGFloat, CGFloat, CGFloat)] = [
        (0.96, 0.86, 0.62), (0.88, 0.74, 0.50), (0.76, 0.62, 0.40),
    ]
    static var grainVariants: Int { grainColours.count }
    /// A crab: shell, limbs a shade darker, and black eyes.
    static let crabShell = CGColor(red: 0.90, green: 0.30, blue: 0.20, alpha: 1)
    static let crabLimb = CGColor(red: 0.74, green: 0.20, blue: 0.14, alpha: 1)
    static let crabEye = CGColor(red: 0.10, green: 0.08, blue: 0.08, alpha: 1)

    // MARK: Paths

    /// One frame of the still things on the beach: a path per layer.
    struct Paths {
        let light: CGPath
        let shade: CGPath
        let marks: CGPath
        let canvas: CGPath
        let peach: CGPath
        let ink: CGPath
        /// Vivid things, one path per colour of `toyColours`.
        let plastic: [CGPath]
        let tint: CGPath
    }

    /// One frame of the crabs.
    struct CrabPaths {
        let shell: CGPath
        let limbs: CGPath
        let eyes: CGPath
    }

    /// The items and their toys standing on the line `ground`, where their
    /// motions have taken them.
    static func paths(for items: [BeachItem], ground: CGFloat) -> Paths {
        let layers = Layers()
        for item in items {
            if item.progress > 0.01, item.drawnScale > 0.01 {
                layers.paint(sketch(of: item),
                             in: Frame(centre: item.drawnX, width: item.drawnWidth,
                                       ground: ground, height: item.drawnHeight,
                                       lift: item.drawnLift, spin: item.drawnSpin))
            }
            if let toy = item.toy, let toyX = item.toyX, item.toyProgress > 0.01 {
                layers.paint(sketch(of: toy),
                             in: Frame(centre: toyX, width: toy.width, ground: ground,
                                       height: toy.height * item.toyProgress))
            }
        }
        return Paths(light: layers.light, shade: layers.shade, marks: layers.marks,
                     canvas: layers.canvas, peach: layers.peach, ink: layers.ink,
                     plastic: layers.plastic, tint: layers.tint)
    }

    /// The wave as it stands this frame: a long sheet of water with its crest
    /// at the front, and the foam that rides the crest and runs ahead of it.
    static func wave(_ wave: Beach.Wave, ground: CGFloat, bottom: CGFloat,
                     height: CGFloat) -> (water: CGPath, foam: CGPath) {
        let water = CGMutablePath(), foam = CGMutablePath()
        let back = wave.front - wave.heading * height * 2.6
        let span = wave.front - back
        guard span != 0 else { return (water, foam) }
        // A hand's depth of water behind, the crest at the foam, and a swell
        // running through the whole of it.
        func top(_ x: CGFloat) -> CGFloat {
            let t = max(0, min(1, (x - back) / span))
            return ground + 1 - height * (0.3 + 0.7 * pow(t, 1.8))
                - height * 0.08 * sin(t * 3.2 * .pi)
        }
        var crest: [CGPoint] = []
        for step in 0...24 {
            let x = back + span * CGFloat(step) / 24
            crest.append(CGPoint(x: x, y: top(x)))
        }
        water.move(to: CGPoint(x: back, y: bottom))
        crest.forEach { water.addLine(to: $0) }
        water.addLine(to: CGPoint(x: wave.front, y: bottom))
        water.closeSubpath()
        // The foam rides the crest from the middle of the swell, and a few
        // drops of it run on ahead over the sand.
        let lip = crest.map { CGPoint(x: $0.x, y: $0.y + height * 0.14) }
        let half = crest.count / 2
        foam.move(to: crest[half])
        crest[(half + 1)...].forEach { foam.addLine(to: $0) }
        lip[half...].reversed().forEach { foam.addLine(to: $0) }
        foam.closeSubpath()
        for step in 0..<3 {
            let radius = height * 0.055
            let x = wave.front + wave.heading * height * (0.1 + 0.15 * CGFloat(step))
            foam.addEllipse(in: CGRect(x: x - radius, y: ground - radius * 1.2,
                                       width: 2 * radius, height: radius * 1.4))
        }
        return (water, foam)
    }

    /// The strip of sand along the bottom edge: just deep enough to plant the
    /// items, its top edge rolling a little so it never reads as a ruler.
    static func floor(width: CGFloat, bottom: CGFloat, depth: CGFloat) -> CGPath {
        let path = CGMutablePath()
        guard width > 0, depth > 0 else { return path }
        let pitch: CGFloat = 8
        path.move(to: CGPoint(x: 0, y: bottom))
        var x: CGFloat = 0
        while x <= width + pitch {
            let roll = sin(x * 0.031) * 0.6 + sin(x * 0.0087 + 1.9) * 0.4
            path.addLine(to: CGPoint(x: x, y: bottom - depth * (0.82 + 0.18 * roll)))
            x += pitch
        }
        path.addLine(to: CGPoint(x: x - pitch, y: bottom))
        path.closeSubpath()
        return path
    }

    /// The crabs as they stand this frame: a shell with two raised claws and
    /// eyes on stalks, and three legs on each side that swing with the
    /// distance walked.
    static func crabPaths(for crabs: [Crab], ground: CGFloat) -> CrabPaths {
        let shell = CGMutablePath(), limbs = CGMutablePath(), eyes = CGMutablePath()
        for crab in crabs where crab.visibility > 0.02 {
            let frame = Frame(centre: crab.x, width: crab.width, ground: ground,
                              height: crab.height * crab.visibility)
            // One cycle of the legs for every half body width walked, and
            // none while it stands still.
            let cycle = crab.gait / (crab.width * 0.5) * 2 * .pi
            // The body rises a little on each stride.
            let bob: CGFloat = crab.isWalking ? 0.04 * abs(sin(cycle)) : 0
            add(ellipse(at: (0, 0.38 + bob), rx: 0.3, ry: 0.34), in: frame, to: shell)
            for side: CGFloat in [-1, 1] {
                for leg in 0..<3 {
                    let step = cycle + CGFloat(leg) * 2 * .pi / 3 + (side > 0 ? .pi : 0)
                    let hip: Unit = (side * (0.2 + 0.045 * CGFloat(leg)), 0.14 + 0.095 * CGFloat(leg) + bob)
                    let knee: Unit = (hip.u + side * 0.12, hip.v + 0.1)
                    let sway = crab.isWalking ? 0.07 * sin(step) : 0
                    let lift = crab.isWalking ? 0.16 * max(0, cos(step)) : 0
                    let foot: Unit = (side * (0.34 + 0.045 * CGFloat(leg)) + sway, lift)
                    stroke([hip, knee, foot], in: frame, to: limbs)
                }
                // The arm rises to a claw that snaps while the crab walks.
                let snap = crab.isWalking ? 0.04 * sin(cycle * 0.5) : 0
                stroke([(side * 0.24, 0.56 + bob), (side * 0.4, 0.7 + bob), (side * 0.42, 0.84 + bob)],
                       in: frame, to: limbs)
                add(ellipse(at: (side * 0.42, 0.88 + bob), rx: 0.075, ry: 0.12 + snap),
                    in: frame, to: shell)
                stroke([(side * 0.1, 0.7 + bob), (side * 0.1, 0.84 + bob)], in: frame, to: limbs)
                add(ellipse(at: (side * 0.1, 0.89 + bob), rx: 0.04, ry: 0.06), in: frame, to: eyes)
            }
        }
        return CrabPaths(shell: shell, limbs: limbs, eyes: eyes)
    }

    // MARK: Sketching

    /// A point in an item's own unit square: `u` runs across the base from
    /// -0.5 to 0.5, `v` up from the ground to the top.
    private typealias Unit = (u: CGFloat, v: CGFloat)

    /// What a sketch holds, layer by layer.
    private struct Sketch {
        /// Sand in the light: the body of a castle, edged.
        var body: [[Unit]] = []
        /// Sand in the shade.
        var shade: [[Unit]] = []
        /// Doors, windows, poles, frames: the dark details.
        var marks: [[Unit]] = []
        /// White canvas.
        var canvas: [[Unit]] = []
        /// Pale pink.
        var peach: [[Unit]] = []
        /// Nearly black.
        var ink: [[Unit]] = []
        /// Vivid plastic or dyed canvas, in the colour `colour` picks.
        var plastic: [[Unit]] = []
        /// Vivid pieces of another colour than the main one: a second wedge of
        /// a ball, a pom-pom.
        var extras: [(colour: Int, polygon: [Unit])] = []
        /// Darkens whatever it covers.
        var tint: [[Unit]] = []
        var colour = 0
    }

    /// The box a sketch is stretched onto, in the layer's y-down space.
    private struct Frame {
        let centre: CGFloat
        let width: CGFloat
        let ground: CGFloat
        let height: CGFloat
        /// How far the box hangs above the ground, and how far it is turned
        /// round its own middle: a parasol in the air.
        var lift: CGFloat = 0
        var spin: CGFloat = 0

        func point(_ unit: Unit) -> CGPoint {
            let across = unit.u * width
            let up = -unit.v * height
            guard spin != 0 else {
                return CGPoint(x: centre + across, y: ground - lift + up)
            }
            // Turned round the middle of the box, so a ball rolls on the spot
            // instead of swinging from its foot.
            let pivot = -height / 2
            let x = across * cos(spin) - (up - pivot) * sin(spin)
            let y = across * sin(spin) + (up - pivot) * cos(spin) + pivot
            return CGPoint(x: centre + x, y: ground - lift + y)
        }
    }

    /// The paths being drawn, one per layer.
    private struct Layers {
        let light = CGMutablePath(), shade = CGMutablePath(), marks = CGMutablePath()
        let canvas = CGMutablePath(), peach = CGMutablePath(), ink = CGMutablePath()
        let tint = CGMutablePath()
        let plastic = BeachArt.toyColours.map { _ in CGMutablePath() }

        func paint(_ drawing: Sketch, in frame: Frame) {
            drawing.body.forEach { BeachArt.add($0, in: frame, to: light) }
            drawing.shade.forEach { BeachArt.add($0, in: frame, to: shade) }
            drawing.marks.forEach { BeachArt.add($0, in: frame, to: marks) }
            drawing.canvas.forEach { BeachArt.add($0, in: frame, to: canvas) }
            drawing.peach.forEach { BeachArt.add($0, in: frame, to: peach) }
            drawing.ink.forEach { BeachArt.add($0, in: frame, to: ink) }
            drawing.plastic.forEach {
                BeachArt.add($0, in: frame, to: plastic[drawing.colour % plastic.count])
            }
            drawing.extras.forEach {
                BeachArt.add($0.polygon, in: frame, to: plastic[$0.colour % plastic.count])
            }
            drawing.tint.forEach { BeachArt.add($0, in: frame, to: tint) }
        }
    }

    private static func add(_ polygon: [Unit], in frame: Frame, to path: CGMutablePath) {
        // Nothing goes under the ground: a bar that ends on it ends flat.
        let points = polygon.map { frame.point(($0.u, max(0, $0.v))) }
        guard points.count > 2 else { return }
        // Every piece of a path winds the same way, so pieces that overlap
        // merge into one shape instead of cancelling out.
        var area: CGFloat = 0
        for index in points.indices {
            let a = points[index], b = points[(index + 1) % points.count]
            area += a.x * b.y - b.x * a.y
        }
        path.addLines(between: area < 0 ? Array(points.reversed()) : points)
        path.closeSubpath()
    }

    /// A line through `points`, for the layers that are stroked.
    private static func stroke(_ points: [Unit], in frame: Frame, to path: CGMutablePath) {
        guard let first = points.first else { return }
        path.move(to: frame.point(first))
        points.dropFirst().forEach { path.addLine(to: frame.point($0)) }
    }

    /// An ellipse as a polygon, round enough at the size of a crab.
    private static func ellipse(at centre: Unit, rx: CGFloat, ry: CGFloat) -> [Unit] {
        (0..<20).map { step in
            let angle = CGFloat(step) / 20 * 2 * .pi
            return (centre.u + cos(angle) * rx, centre.v + sin(angle) * ry)
        }
    }

    /// A stable pick in `0..<count` from an item's seed: the same item keeps
    /// its windows and its stripes from one frame to the next.
    private static func pick(_ seed: Int, _ salt: Int, _ count: Int) -> Int {
        Int(UInt(bitPattern: WeatherView.mix(seed &+ salt &* 7919)) % UInt(count))
    }

    private static func sketch(of item: BeachItem) -> Sketch {
        switch item.kind {
        case .hill: return hill(seed: item.seed, width: item.width)
        case .tower: return tower(seed: item.seed, width: item.width)
        case .keep: return keep(width: item.width)
        case .terraces: return terraces(width: item.width)
        case .spires: return spires(seed: item.seed)
        case .parasol: return parasol(seed: item.seed)
        case .deckchair: return deckchair(seed: item.seed)
        case .surfboard: return surfboard(seed: item.seed)
        case .ball: return ball(seed: item.seed)
        case .shells: return shells(seed: item.seed)
        case .hut: return hut(seed: item.seed)
        case .iceCream:
            // The picture is drawn facing left: it is turned round, shade
            // included, when the tricycle faces right.
            let turned = item.facing > 0
            let drawing = iceCream(seed: item.seed, aspect: item.width / item.height, turned: turned)
            return turned ? mirrored(drawing) : drawing
        }
    }

    /// The vivid colour an item takes, from its seed.
    private static func colour(of seed: Int) -> Int {
        pick(seed, 4, toyColours.count)
    }

    /// A straight bar of the given width from `a` to `b`, a touch longer at
    /// both ends when asked, so bars end to end leave no gap. Given the
    /// item's width over its height, the bar is as thick whichever way it
    /// runs; without it the unit square is taken for a square.
    private static func bar(_ a: Unit, _ b: Unit, width: CGFloat, extend: CGFloat = 0,
                            aspect: CGFloat = 1) -> [Unit] {
        let du = (b.u - a.u) * aspect, dv = b.v - a.v
        let length = max(0.0001, (du * du + dv * dv).squareRoot())
        let (tu, tv) = (du / length * extend / aspect, dv / length * extend)
        let (nu, nv) = (-dv / length * width / 2 / aspect, du / length * width / 2)
        let from = (u: a.u - tu, v: a.v - tv), to = (u: b.u + tu, v: b.v + tv)
        return [(from.u + nu, from.v + nv), (to.u + nu, to.v + nv),
                (to.u - nu, to.v - nv), (from.u - nu, from.v - nv)]
    }

    /// A thin arch over `centre`: the outer and the inner half ellipse, the
    /// way a bucket carries its handle.
    private static func ring(over centre: Unit, outer: (rx: CGFloat, ry: CGFloat),
                             inner: (rx: CGFloat, ry: CGFloat)) -> [Unit] {
        var points: [Unit] = []
        for step in 0...10 {   // the outer arc, left to right
            let angle = CGFloat.pi * (1 - CGFloat(step) / 10)
            points.append((centre.u + cos(angle) * outer.rx, centre.v + sin(angle) * outer.ry))
        }
        for step in stride(from: 10, through: 0, by: -1) {   // the inner arc, back
            let angle = CGFloat.pi * (1 - CGFloat(step) / 10)
            points.append((centre.u + cos(angle) * inner.rx, centre.v + sin(angle) * inner.ry))
        }
        return points
    }

    // MARK: Castles

    /// A flat top at `top` from `left` to `right`, with `merlons` teeth on it.
    private struct Piece {
        let left: CGFloat
        let right: CGFloat
        let top: CGFloat
        var merlons = 0
    }

    /// Height of a merlon above the top it stands on.
    private static let merlonRise: CGFloat = 0.12
    /// How far the outer sides lean in from the base to the top.
    private static let lean: CGFloat = 0.04

    /// Teeth along a top that is `width` points wide: one per seven points, at
    /// least two, at most six. A top too narrow for them stays flat.
    private static func merlonCount(width: CGFloat) -> Int {
        guard width >= 9 else { return 0 }
        return min(6, max(2, Int(width / 7)))
    }

    /// A top at `top` from `left` to `right` with `count` teeth on it, as
    /// outline points from left to right.
    private static func crown(left: CGFloat, right: CGFloat, top: CGFloat, merlons count: Int) -> [Unit] {
        guard count > 0 else { return [(left, top), (right, top)] }
        // Merlons and gaps of one width, a merlon at each end.
        let tooth = (right - left) / CGFloat(2 * count - 1)
        var points: [Unit] = []
        for index in 0..<count {
            let start = left + tooth * CGFloat(2 * index)
            points += [(start, top), (start, top + merlonRise),
                       (start + tooth, top + merlonRise), (start + tooth, top)]
        }
        return points
    }

    /// The outline of a row of pieces side by side: up from the base on the
    /// left, along every top with its teeth, down to the base on the right.
    private static func skyline(_ pieces: [Piece]) -> [Unit] {
        guard let first = pieces.first, let last = pieces.last else { return [] }
        var outline: [Unit] = [(first.left, 0)]
        for piece in pieces {
            let left = piece.left + (piece.left == first.left ? lean : 0)
            let right = piece.right - (piece.right == last.right ? lean : 0)
            outline += crown(left: left, right: right, top: piece.top, merlons: piece.merlons)
        }
        outline.append((last.right, 0))
        return outline
    }

    /// The right-hand strip of a piece, the side the light misses.
    private static func strip(of piece: Piece, in pieces: [Piece]) -> [Unit] {
        let outer = piece.right == pieces.last?.right ? lean : 0
        let from = piece.right - (piece.right - piece.left) * 0.3
        return [(from, 0), (piece.right, 0), (piece.right - outer, piece.top), (from, piece.top)]
    }

    /// A door: straight sides under a round top.
    private static func arch(_ centre: CGFloat, width: CGFloat, height: CGFloat) -> [Unit] {
        let spring = height * 0.6
        var points: [Unit] = [(centre - width / 2, 0), (centre - width / 2, spring)]
        for step in 1..<6 {
            let angle = CGFloat.pi * CGFloat(step) / 6
            points.append((centre - cos(angle) * width / 2, spring + sin(angle) * (height - spring)))
        }
        points += [(centre + width / 2, spring), (centre + width / 2, 0)]
        return points
    }

    /// A narrow window.
    private static func slit(_ centre: CGFloat, at v: CGFloat, width: CGFloat = 0.06,
                             height: CGFloat = 0.14) -> [Unit] {
        [(centre - width / 2, v), (centre + width / 2, v),
         (centre + width / 2, v + height), (centre - width / 2, v + height)]
    }

    /// The part of a polygon at or right of `minU`.
    private static func clip(_ polygon: [Unit], from minU: CGFloat) -> [Unit] {
        var result: [Unit] = []
        for index in polygon.indices {
            let a = polygon[index], b = polygon[(index + 1) % polygon.count]
            let aInside = a.u >= minU, bInside = b.u >= minU
            if aInside { result.append(a) }
            if aInside != bInside {
                let t = (minU - a.u) / (b.u - a.u)
                result.append((minU, a.v + t * (b.v - a.v)))
            }
        }
        return result
    }

    /// A tower on a hill of sand, a flag on top, the tower a little off the
    /// summit so two hills are never twins.
    private static func hill(seed: Int, width: CGFloat) -> Sketch {
        let centre = CGFloat(pick(seed, 1, 9)) / 50 - 0.08
        let half: CGFloat = 0.17
        let (left, right) = (centre - half, centre + half)
        let top: CGFloat = 0.74
        func slope(_ u: CGFloat) -> CGFloat { 0.46 * max(0, 1 - pow(2 * u, 2)) }
        var outline: [Unit] = [(-0.5, 0)]
        for step in 1...10 {
            let u = -0.5 + (left + 0.5) * CGFloat(step) / 10
            outline.append((u, slope(u)))
        }
        outline += crown(left: left, right: right, top: top,
                         merlons: merlonCount(width: width * 2 * half))
        for step in 0...10 {
            let u = right + (0.5 - right) * CGFloat(step) / 10
            outline.append((u, slope(u)))
        }
        outline.append((0.5, 0))
        var dome: [Unit] = [(-0.5, 0)]
        for step in 0...32 {
            let u = CGFloat(step) / 32 - 0.5
            dome.append((u, slope(u)))
        }
        dome.append((0.5, 0))
        var sketch = Sketch(body: [outline],
                            shade: [clip(dome, from: 0.16),
                                    [(right - 0.1, slope(right - 0.1)), (right, slope(right)),
                                     (right, top), (right - 0.1, top)]],
                            colour: colour(of: seed))
        sketch.marks = [slit(centre, at: 0.5), arch(left - 0.1, width: 0.12, height: 0.17)]
        // A pennant on a stick, planted in the middle of the crown.
        let flagTop: CGFloat = 1
        sketch.plastic = [[(centre - 0.015, top + merlonRise - 0.02), (centre + 0.015, top + merlonRise - 0.02),
                           (centre + 0.015, flagTop), (centre - 0.015, flagTop)],
                          [(centre + 0.015, flagTop), (centre + 0.015, flagTop - 0.1),
                           (centre + 0.2, flagTop - 0.05)]]
        return sketch
    }

    /// A drum of sand turned out of a bucket, crenellated on top: one, or two
    /// stacked.
    private static func tower(seed: Int, width: CGFloat) -> Sketch {
        let stacked = pick(seed, 2, 2) == 1
        let top = 1 - merlonRise
        var sketch = Sketch()
        let pieces: [Piece]
        if stacked {
            pieces = [Piece(left: -0.5, right: -0.28, top: 0.42),
                      Piece(left: -0.28, right: 0.28, top: top,
                            merlons: merlonCount(width: width * 0.56)),
                      Piece(left: 0.28, right: 0.5, top: 0.42)]
            sketch.marks.append(slit(0, at: 0.6, width: 0.07, height: 0.16))
        } else {
            pieces = [Piece(left: -0.5, right: 0.5, top: top,
                            merlons: merlonCount(width: width))]
            sketch.marks.append(slit(-0.2, at: 0.56))
            sketch.marks.append(slit(0.2, at: 0.56))
        }
        sketch.body = [skyline(pieces)]
        sketch.shade = pieces.map { strip(of: $0, in: pieces) }
        sketch.marks.append(arch(0, width: 0.2, height: 0.3))
        return sketch
    }

    /// A tall keep between two towers, and low walls to join them.
    private static func keep(width: CGFloat) -> Sketch {
        let pieces = [
            Piece(left: -0.5, right: -0.3, top: 0.62,
                  merlons: merlonCount(width: width * 0.2)),
            Piece(left: -0.3, right: -0.14, top: 0.36,
                  merlons: merlonCount(width: width * 0.16)),
            Piece(left: -0.14, right: 0.14, top: 1 - merlonRise,
                  merlons: merlonCount(width: width * 0.28)),
            Piece(left: 0.14, right: 0.3, top: 0.36,
                  merlons: merlonCount(width: width * 0.16)),
            Piece(left: 0.3, right: 0.5, top: 0.62,
                  merlons: merlonCount(width: width * 0.2)),
        ]
        var sketch = Sketch(body: [skyline(pieces)], shade: pieces.map { strip(of: $0, in: pieces) })
        sketch.marks = [arch(0, width: 0.12, height: 0.26), slit(0, at: 0.58, width: 0.05),
                        slit(-0.4, at: 0.36, width: 0.05), slit(0.4, at: 0.36, width: 0.05)]
        return sketch
    }

    /// Three terraces, each narrower than the one below, the top one crowned.
    private static func terraces(width: CGFloat) -> Sketch {
        let pieces = [
            Piece(left: -0.5, right: -0.36, top: 0.32),
            Piece(left: -0.36, right: -0.2, top: 0.62),
            Piece(left: -0.2, right: 0.2, top: 1 - merlonRise,
                  merlons: merlonCount(width: width * 0.4)),
            Piece(left: 0.2, right: 0.36, top: 0.62),
            Piece(left: 0.36, right: 0.5, top: 0.32),
        ]
        var sketch = Sketch(body: [skyline(pieces)], shade: pieces.map { strip(of: $0, in: pieces) })
        sketch.marks = [arch(0, width: 0.16, height: 0.22), slit(-0.28, at: 0.4, width: 0.05),
                        slit(0.28, at: 0.4, width: 0.05), slit(0, at: 0.56, width: 0.06)]
        return sketch
    }

    /// Three drip spires on a low base, the tallest in the middle; the seed
    /// swaps the two smaller ones.
    private static func spires(seed: Int) -> Sketch {
        let swapped = pick(seed, 3, 2) == 1
        let towers: [(centre: CGFloat, half: CGFloat, peak: CGFloat)] = [
            (-0.33, 0.2, swapped ? 0.5 : 0.62), (0, 0.27, 1), (0.34, 0.19, swapped ? 0.62 : 0.5),
        ]
        func reach(_ tower: (centre: CGFloat, half: CGFloat, peak: CGFloat), at u: CGFloat) -> CGFloat {
            tower.peak * pow(max(0, 1 - abs(u - tower.centre) / tower.half), 1.15)
        }
        let crest: [Unit] = (0...72).map { step in
            let u = CGFloat(step) / 72 - 0.5
            return (u, max(0.1, towers.map { reach($0, at: u) }.max() ?? 0))
        }
        let outline = [(u: CGFloat(-0.5), v: CGFloat(0))] + crest + [(u: CGFloat(0.5), v: CGFloat(0))]
        // The right half of every spire, down to the base.
        let shade: [[Unit]] = towers.map { tower in
            var half: [Unit] = [(tower.centre, 0), (tower.centre, tower.peak)]
            for step in 1...12 {
                let u = min(0.5, tower.centre + tower.half * CGFloat(step) / 12)
                half.append((u, reach(tower, at: u)))
            }
            return half
        }
        return Sketch(body: [outline], shade: shade,
                      marks: [slit(0, at: 0.36, width: 0.06, height: 0.16),
                              arch(0, width: 0.12, height: 0.2)])
    }

    // MARK: Furniture

    /// A striped beach umbrella: a pole planted a little askew, under a
    /// dome of alternating vivid and white ribs with a scalloped edge.
    private static func parasol(seed: Int) -> Sketch {
        let tilt = (CGFloat(pick(seed, 5, 9)) - 4) / 60
        func leaning(_ points: [Unit]) -> [Unit] { points.map { ($0.u + tilt * $0.v, $0.v) } }
        let rim: CGFloat = 0.58, half: CGFloat = 0.45, ribs = 6
        func dome(_ u: CGFloat) -> CGFloat {
            rim + (1 - rim) * max(0, 1 - pow(u / half, 2)).squareRoot()
        }
        var sketch = Sketch(colour: colour(of: seed))
        sketch.marks = [leaning(bar((0, 0), (0, rim + 0.08), width: 0.045))]
        for rib in 0..<ribs {
            let from = -half + 2 * half * CGFloat(rib) / CGFloat(ribs)
            let to = -half + 2 * half * CGFloat(rib + 1) / CGFloat(ribs)
            var cloth: [Unit] = [(from, rim)]
            for step in 0...4 {
                let u = from + (to - from) * CGFloat(step) / 4
                cloth.append((u, dome(u)))
            }
            // The edge between two ribs rises: the scallop.
            cloth += [(to, rim), ((from + to) / 2, rim + 0.04)]
            if rib % 2 == 0 {
                sketch.plastic.append(leaning(cloth))
            } else {
                sketch.canvas.append(leaning(cloth))
            }
            if rib >= ribs - 2 { sketch.tint.append(leaning(cloth)) }
        }
        return sketch
    }

    /// A folding deckchair seen from the side: an X of wooden legs under a
    /// striped sling that hangs from the top of the back, sags where one sits
    /// and rises to the front rail.
    private static func deckchair(seed: Int) -> Sketch {
        var sketch = Sketch(colour: colour(of: seed))
        sketch.marks = [bar((-0.42, 0.97), (0.22, 0), width: 0.05),
                        bar((0.42, 0.6), (-0.3, 0), width: 0.05),
                        bar((0.42, 0.6), (0.42, 0.48), width: 0.05)]
        let sling: [Unit] = [(-0.4, 0.92), (-0.06, 0.34), (0.4, 0.54)]
        var index = 0
        for (a, b) in zip(sling, sling.dropFirst()) {
            for step in 0..<3 {
                let from = CGFloat(step) / 3, to = CGFloat(step + 1) / 3
                let piece = bar((a.u + (b.u - a.u) * from, a.v + (b.v - a.v) * from),
                                (a.u + (b.u - a.u) * to, a.v + (b.v - a.v) * to),
                                width: 0.11, extend: 0.012)
                if index % 2 == 0 {
                    sketch.plastic.append(piece)
                } else {
                    sketch.canvas.append(piece)
                }
                index += 1
            }
        }
        return sketch
    }

    /// A surfboard planted in the sand, leaning a little: a pointed nose, a
    /// blunt tail, a white stripe down the middle and two thin ones beside it.
    private static func surfboard(seed: Int) -> Sketch {
        let tilt = (CGFloat(pick(seed, 7, 9)) - 4) / 40
        func leaning(_ points: [Unit]) -> [Unit] { points.map { ($0.u + tilt * $0.v, $0.v) } }
        // Half the width of the board at height `v`: widest a little under the
        // middle, pointed at the nose, round at the tail.
        func half(_ v: CGFloat) -> CGFloat {
            let pivot: CGFloat = 0.42
            if v >= pivot {
                return 0.4 * pow(max(0, 1 - pow((v - pivot) / (1 - pivot), 2)), 0.55)
            }
            return 0.4 * pow(max(0, 1 - pow((pivot - v) / pivot, 3)), 0.5)
        }
        var left: [Unit] = [], right: [Unit] = []
        for step in 0...32 {
            let v = CGFloat(step) / 32
            left.append((-half(v), v))
            right.append((half(v), v))
        }
        let board = left + right.reversed()
        let main = colour(of: seed)
        let accent = (main + 3) % toyColours.count
        var sketch = Sketch(colour: main)
        sketch.plastic = [leaning(board)]
        sketch.canvas = [leaning(bar((0, 0.1), (0, 0.9), width: 0.12))]
        sketch.extras = [(accent, leaning(bar((-0.2, 0.22), (-0.16, 0.7), width: 0.045))),
                         (accent, leaning(bar((0.2, 0.22), (0.16, 0.7), width: 0.045)))]
        sketch.tint = [leaning(clip(board, from: 0.14))]
        return sketch
    }

    /// A beach ball seen from the side: wedges of two vivid colours and white,
    /// meeting at the poles, turned a little differently from one ball to the next.
    private static func ball(seed: Int) -> Sketch {
        let turn = CGFloat(pick(seed, 8, 8)) / 8 * .pi / 4
        let main = colour(of: seed)
        var sketch = Sketch(colour: main)
        // The wedge between two meridians, seen from the front.
        func wedge(from: CGFloat, to: CGFloat) -> [Unit] {
            var points: [Unit] = []
            for step in 0...12 {
                let latitude = -CGFloat.pi / 2 + CGFloat.pi * CGFloat(step) / 12
                points.append((0.5 * sin(from) * cos(latitude), 0.5 + 0.5 * sin(latitude)))
            }
            for step in stride(from: 12, through: 0, by: -1) {
                let latitude = -CGFloat.pi / 2 + CGFloat.pi * CGFloat(step) / 12
                points.append((0.5 * sin(to) * cos(latitude), 0.5 + 0.5 * sin(latitude)))
            }
            return points
        }
        for panel in -1..<5 {
            let from = max(-CGFloat.pi / 2, -CGFloat.pi / 2 + turn + CGFloat(panel) * .pi / 4)
            let to = min(CGFloat.pi / 2, -CGFloat.pi / 2 + turn + CGFloat(panel + 1) * .pi / 4)
            guard to - from > 0.01 else { continue }
            switch (panel + 4) % 4 {
            case 0: sketch.plastic.append(wedge(from: from, to: to))
            case 2: sketch.extras.append(((main + 2) % toyColours.count, wedge(from: from, to: to)))
            default: sketch.canvas.append(wedge(from: from, to: to))
            }
        }
        let disc: [Unit] = (0..<24).map { step in
            let angle = CGFloat(step) / 24 * 2 * .pi
            return (0.5 * cos(angle), 0.5 + 0.5 * sin(angle))
        }
        sketch.tint = [clip(disc, from: 0.16)]
        return sketch
    }

    /// A scallop and a cone shell lying side by side, which one on the left
    /// the seed picks: the scallop a fan of ridges, the cone ringed.
    private static func shells(seed: Int) -> Sketch {
        let scallopAt: CGFloat = pick(seed, 9, 2) == 0 ? -0.22 : 0.26
        let coneAt: CGFloat = scallopAt < 0 ? 0.3 : -0.3
        var sketch = Sketch()
        // The fan, with its edge scalloped, opening up from the hinge.
        var fan: [Unit] = [(scallopAt, 0)]
        for step in 0...28 {
            let angle = CGFloat.pi * (1 - CGFloat(step) / 28)
            let lobe = 1 + 0.045 * cos(10 * angle)
            fan.append((scallopAt + 0.23 * cos(angle) * lobe, 0.4 + 0.58 * sin(angle) * lobe))
        }
        sketch.peach = [fan]
        for ridge in 1...4 {
            let angle = CGFloat.pi * CGFloat(ridge) / 5
            sketch.marks.append(bar((scallopAt, 0.04),
                                    (scallopAt + 0.23 * cos(angle) * 0.93, 0.4 + 0.58 * sin(angle) * 0.93),
                                    width: 0.02))
        }
        sketch.canvas = [[(coneAt - 0.12, 0), (coneAt + 0.12, 0), (coneAt + 0.085, 0.4),
                          (coneAt + 0.05, 0.7), (coneAt, 0.95), (coneAt - 0.05, 0.7),
                          (coneAt - 0.085, 0.4)]]
        for (v, reach) in [(0.2, 0.1), (0.45, 0.075), (0.68, 0.05)] as [(CGFloat, CGFloat)] {
            sketch.marks.append(bar((coneAt - reach, v), (coneAt + reach, v), width: 0.02))
        }
        return sketch
    }

    /// An ice-cream tricycle parked on the sand, seen from the side and facing
    /// left: a bicycle front, behind which a freezer box rides on its own
    /// wheel under a striped canopy with a scalloped edge, and on top of it
    /// all a big cone, two scoops and a cherry.
    private static func iceCream(seed: Int, aspect: CGFloat, turned: Bool) -> Sketch {
        let main = colour(of: seed)
        let other = (main + 1) % toyColours.count
        let red = 0
        var sketch = Sketch(colour: main)
        // Sizes are shares of the height: a circle is narrower in `u`.
        func wide(_ size: CGFloat) -> CGFloat { size / aspect }
        func round(_ centre: Unit, _ radius: CGFloat) -> [Unit] {
            ellipse(at: centre, rx: wide(radius), ry: radius)
        }
        func rod(_ a: Unit, _ b: Unit, _ width: CGFloat = 0.022) -> [Unit] {
            bar(a, b, width: width, aspect: aspect)
        }
        // A bicycle wheel: a tyre of short bars, three diameters of spokes, a hub.
        func wheel(at centre: Unit, radius: CGFloat) -> [[Unit]] {
            let steps = 24
            func rim(_ step: Int) -> Unit {
                let angle = CGFloat(step) / CGFloat(steps) * 2 * .pi
                return (centre.u + cos(angle) * wide(radius), centre.v + sin(angle) * radius)
            }
            var parts: [[Unit]] = (0..<steps).map { rod(rim($0), rim($0 + 1), 0.026) }
            parts += [0, 4, 8].map { rod(rim($0), rim($0 + 12), 0.012) }
            parts.append(round(centre, 0.024))
            return parts
        }
        let wheelRadius: CGFloat = 0.13
        let front: Unit = (-0.38, wheelRadius), rear: Unit = (0.28, wheelRadius)
        sketch.ink = wheel(at: front, radius: wheelRadius) + wheel(at: rear, radius: wheelRadius)
        sketch.ink += [
            rod(front, (-0.35, 0.42)),                  // the fork and the steering column
            rod((-0.41, 0.43), (-0.3, 0.45)),           // the handlebar
            rod((-0.35, 0.38), (-0.12, 0.2)),           // the frame, down to the box
            rod((-0.14, 0.2), (0.49, 0.2), 0.03),       // the chassis under the box
            rod((-0.08, 0.47), (-0.08, 0.58), 0.016),   // the posts of the canopy
            rod((0.47, 0.47), (0.47, 0.58), 0.016),
        ]

        // The freezer box: its colour, a white lid, a round badge with a scoop.
        sketch.plastic = [[(-0.1, 0.21), (0.49, 0.21), (0.49, 0.44), (-0.1, 0.44)]]
        sketch.canvas = [[(-0.11, 0.43), (0.5, 0.43), (0.5, 0.47), (-0.11, 0.47)],
                         round((0.2, 0.32), 0.06)]
        sketch.extras = [(other, round((0.2, 0.32), 0.037))]
        // The light comes from the left, whichever way the cart faces: the
        // shade is drawn on the left of a picture that is going to be turned.
        sketch.tint = [turned ? [(-0.1, 0.21), (0.01, 0.21), (0.01, 0.44), (-0.1, 0.44)]
                              : [(0.38, 0.21), (0.49, 0.21), (0.49, 0.44), (0.38, 0.44)]]

        // The canopy: ribs of its colour and of white, sloping at both ends,
        // the valance hanging in scallops under the hem.
        let (left, right, hem, ridge): (CGFloat, CGFloat, CGFloat, CGFloat) = (-0.2, 0.5, 0.58, 0.66)
        func roof(_ u: CGFloat) -> CGFloat {
            min(ridge, hem + (u - left) * 1.2, hem + (right - u) * 1.6)
        }
        let ribs = 8
        for rib in 0..<ribs {
            let from = left + (right - left) * CGFloat(rib) / CGFloat(ribs)
            let to = left + (right - left) * CGFloat(rib + 1) / CGFloat(ribs)
            var cloth: [Unit] = [(from, hem)]
            for step in 0...3 {
                let u = from + (to - from) * CGFloat(step) / 3
                cloth.append((u, roof(u)))
            }
            cloth.append((to, hem))
            for step in 1..<6 {
                let u = to - (to - from) * CGFloat(step) / 6
                cloth.append((u, hem - 0.045 * sin(CGFloat.pi * CGFloat(step) / 6)))
            }
            if rib % 2 == 0 {
                sketch.plastic.append(cloth)
            } else {
                sketch.canvas.append(cloth)
            }
            if turned ? rib < 2 : rib >= ribs - 2 { sketch.tint.append(cloth) }
        }

        // The ice cream on the roof, as big as the cart can carry.
        let sx = (left + right) / 2
        sketch.ink.append(rod((sx, 0.655), (sx, 0.68), 0.016))
        // A waffle cone, as wide as a scoop: tan, with a diamond grid of two
        // lines crossing each way.
        let (rim, tip, half): (CGFloat, CGFloat, CGFloat) = (0.8, 0.67, 0.058)
        func edge(_ side: CGFloat, _ t: CGFloat) -> Unit {
            (sx + side * wide(half) * (1 - t), rim - (rim - tip) * t)
        }
        sketch.shade = [[edge(-1, 0), edge(1, 0), edge(0, 1)]]
        for (a, b) in [(edge(-1, 0), edge(1, 0.5)), (edge(-1, 0.5), edge(1, 1)),
                       (edge(1, 0), edge(-1, 0.5)), (edge(1, 0.5), edge(-1, 1))] {
            sketch.marks.append(bar(a, b, width: 0.01, aspect: aspect))
        }
        // A scoop is a dome over a wavy skirt, the waves rounded.
        func scoop(_ centre: Unit, _ radius: CGFloat) -> [Unit] {
            let shoulder = centre.v + 0.15 * radius
            var points: [Unit] = (0...14).map { step in
                let angle = CGFloat.pi * CGFloat(step) / 14
                return (centre.u + cos(angle) * wide(radius), shoulder + sin(angle) * radius)
            }
            for step in 0...20 {
                let along = CGFloat(step) / 20
                let wave = 0.5 + 0.5 * cos(along * 6 * .pi)
                points.append((centre.u - wide(radius) + 2 * wide(radius) * along,
                               shoulder - 0.12 * radius - 0.26 * radius * wave))
            }
            return points
        }
        // The lower scoop's skirt overlaps the rim of the cone, the upper one's
        // the lower scoop's dome: no daylight between them.
        let lower = scoop((sx, 0.794), 0.064), upper = scoop((sx, 0.86), 0.053)
        // A drop of the lower scoop runs down the cone, and a cherry crowns it all.
        let drop = (u: sx + wide(0.036), v: CGFloat(0.77))
        sketch.extras += [(other, lower),
                          (other, [(drop.u - wide(0.009), 0.805), (drop.u + wide(0.009), 0.805),
                                   (drop.u + wide(0.009), drop.v), (drop.u - wide(0.009), drop.v)]),
                          (other, round((drop.u, drop.v), 0.013)),
                          (red, round((sx, 0.933), 0.024))]
        sketch.canvas.append(upper)
        sketch.tint += [clip(lower, from: sx + wide(0.028)), clip(upper, from: sx + wide(0.022))]
        return sketch
    }

    /// A beach hut from the Île d'Oléron, the simple kind: white boards with a
    /// few stripes of paint, a white door, and a gable roof whose bargeboards
    /// run down the two slopes, white or painted in another colour, with a
    /// little diamond window in the gable. No porch, no skids, nothing else.
    private static func hut(seed: Int) -> Sketch {
        // The eaves at the top of the walls, the ridge at the top of the box,
        // and a roof band a seventh of the box deep the whole way down.
        let eaves: CGFloat = 0.66
        let ridge: CGFloat = 0.97
        let band: CGFloat = 0.1
        func roof(_ u: CGFloat) -> CGFloat { eaves + (1 - abs(u) / 0.48) * (ridge - eaves) }
        // The walls stop under the roof band: where the paint of the stripes and
        // the paint of the roof would otherwise overlap, the lower colour would
        // cover the higher one, and half the roofs would go missing.
        func inner(_ u: CGFloat) -> CGFloat { roof(u) - band }
        var sketch = Sketch(colour: colour(of: seed))
        sketch.plastic = [[(-0.45, 0), (0.45, 0), (0.45, inner(0.45)), (0, inner(0)),
                           (-0.45, inner(0.45))]]
        // Five white boards, which leave four stripes of paint between them,
        // each cut off by the roof.
        let boards: [(CGFloat, CGFloat)] = [(-0.45, -0.35), (-0.25, -0.15), (-0.05, 0.05),
                                            (0.15, 0.25), (0.35, 0.45)]
        sketch.canvas = boards.map {
            [($0.0, 0), ($0.1, 0), ($0.1, inner($0.1)), ($0.0, inner($0.0))]
        }
        // The roof: white one hut in three, and one of the other colours of the
        // palette for the rest, never the colour of the stripes.
        let slopes: [[Unit]] = [
            [(-0.48, eaves), (0, ridge), (0, inner(0)), (-0.48, inner(0.48))],
            [(0.48, eaves), (0, ridge), (0, inner(0)), (0.48, inner(0.48))],
        ]
        if pick(seed, 11, 3) == 0 {
            sketch.canvas += slopes
        } else {
            sketch.extras = [((colour(of: seed) + 3) % toyColours.count, slopes[0]),
                             ((colour(of: seed) + 3) % toyColours.count, slopes[1])]
        }
        // The door, with its two hinges and its latch, and the diamond window
        // of the gable.
        sketch.canvas.append([(-0.2, 0), (0.2, 0), (0.2, 0.54), (-0.2, 0.54)])
        sketch.marks = [[(-0.175, 0.36), (-0.145, 0.36), (-0.145, 0.4), (-0.175, 0.4)],
                        [(-0.175, 0.14), (-0.145, 0.14), (-0.145, 0.18), (-0.175, 0.18)],
                        [(0.14, 0.24), (0.17, 0.24), (0.17, 0.3), (0.14, 0.3)],
                        [(0, 0.9), (0.045, 0.83), (0, 0.76), (-0.045, 0.83)]]
        // The shade of the right side and of the right slope, the light coming
        // from the left.
        sketch.tint = [[(0.35, 0), (0.45, 0), (0.45, roof(0.45)), (0.35, roof(0.35))],
                       [(0, ridge), (0.48, eaves), (0, eaves)]]
        return sketch
    }

    /// The same sketch, turned round: what was on the left is on the right.
    private static func mirrored(_ sketch: Sketch) -> Sketch {
        func flip(_ polygon: [Unit]) -> [Unit] { polygon.map { (-$0.u, $0.v) } }
        var turned = sketch
        turned.body = sketch.body.map(flip)
        turned.shade = sketch.shade.map(flip)
        turned.marks = sketch.marks.map(flip)
        turned.canvas = sketch.canvas.map(flip)
        turned.peach = sketch.peach.map(flip)
        turned.ink = sketch.ink.map(flip)
        turned.plastic = sketch.plastic.map(flip)
        turned.extras = sketch.extras.map { ($0.colour, flip($0.polygon)) }
        turned.tint = sketch.tint.map(flip)
        return turned
    }

    // MARK: Toys

    private static func sketch(of toy: BeachItem.Toy) -> Sketch {
        var drawing = toy.kind == .bucket ? bucket(upsideDown: toy.flipped) : shovel()
        drawing.colour = toy.colour
        // A shovel leans the other way: the same drawing, mirrored.
        return toy.kind == .shovel && toy.flipped ? mirrored(drawing) : drawing
    }

    /// A plastic bucket: wider at the rim, a lip, and a handle over the top;
    /// or turned over on its rim, the mould a castle came out of.
    private static func bucket(upsideDown: Bool) -> Sketch {
        guard !upsideDown else {
            return Sketch(
                plastic: [[(-0.38, 0.76), (0.38, 0.76), (0.5, 0), (-0.5, 0)],
                          [(-0.5, 0.12), (0.5, 0.12), (0.5, 0), (-0.5, 0)]],
                tint: [[(0.14, 0.76), (0.38, 0.76), (0.5, 0), (0.18, 0)]])
        }
        return Sketch(
            plastic: [[(-0.46, 0.8), (0.46, 0.8), (0.34, 0), (-0.34, 0)],
                      [(-0.5, 0.8), (0.5, 0.8), (0.5, 0.68), (-0.5, 0.68)],
                      ring(over: (0, 0.8), outer: (0.46, 0.2), inner: (0.36, 0.12))],
            tint: [[(0.16, 0.68), (0.46, 0.68), (0.34, 0), (0.12, 0)]])
    }

    /// A plastic spade planted blade down, its handle leaning and a grip on
    /// the end.
    private static func shovel() -> Sketch {
        Sketch(
            plastic: [[(-0.26, 0), (0.26, 0), (0.32, 0.1), (0.27, 0.42), (-0.27, 0.42), (-0.32, 0.1)],
                      [(-0.06, 0.4), (0.06, 0.4), (0.18, 0.92), (0.06, 0.92)],
                      [(-0.1, 0.88), (0.34, 0.88), (0.34, 1), (-0.1, 1)]],
            tint: [[(0.12, 0), (0.26, 0), (0.32, 0.1), (0.27, 0.42), (0.12, 0.42)]])
    }
}

import CoreGraphics
import Foundation

/// What stays on the ground once it is there: tombstones and pumpkins, and
/// what is left of them when they are smashed.
extension HalloweenArt {
    /// A pumpkin is drawn in units of its own, this many creatures high.
    static let pumpkinScale: CGFloat = 0.78

    // MARK: Tombstones

    /// A tombstone: a grey slab with a rounded top on a plinth, RIP cut into
    /// its face, lit from the left, a little moss and grass at its foot. It
    /// rises out of the ground and leans as far as the stone says, about the
    /// middle of its base.
    static func stone(_ k: Canvas, _ stone: Halloween.Stone, out: CGFloat, size: CGSize,
                      ground: CGFloat) {
        let half = size.width / size.height / 2
        let arch = half * 0.86
        let top = 1 - arch
        place(k, x: stone.x, y: ground + (1 - out) * size.height, unit: size.height,
              turn: stone.tilt)
        let face: [Spot] = [(-half, -0.04)] + Canvas.arc((0, top), rx: half, ry: arch, from: .pi, to: 0,
                                                         steps: 16) + [(half, -0.04)]
        // The plinth, wider than the slab, and the slab in front of it.
        k.polygon(.stoneShade, [(-half - 0.13, -0.04), (-half - 0.11, 0.11), (half + 0.11, 0.11),
                                (half + 0.13, -0.04)], smoothing: 1)
        k.polygon(.stone, face)
        // The right of it in the shade, the top left catching the light.
        let edge: CGFloat = half * 0.4
        let cut = top + arch * (1 - (edge / half) * (edge / half)).squareRoot()
        k.polygon(.stoneShade, [(edge, -0.04), (edge, cut)]
            + Canvas.arc((0, top), rx: half, ry: arch, from: acos(edge / half), to: 0, steps: 8)
            + [(half, -0.04)])
        k.polygon(.stoneLight, Canvas.arc((0, top), rx: half - 0.04, ry: arch - 0.04, from: 2.95, to: 1.85, steps: 8)
            + Canvas.arc((0, top), rx: half - 0.1, ry: arch - 0.1, from: 1.85, to: 2.95, steps: 8))
        k.bar(.stoneLight, (-half + 0.07, 0.12), (-half + 0.07, top), 0.04)
        // Moss in the corner, and a crack on some.
        k.polygon(.moss, [(-half, -0.04), (-half, 0.2), (-half * 0.62, 0.17), (-half * 0.4, 0.11),
                          (-half * 0.22, 0.12), (-half * 0.16, -0.04)], smoothing: 1)
        if hash(Int(stone.x), 3) > 0.45 {
            k.stroke(.carving, [(half * 0.5, top + arch * 0.78), (half * 0.28, top + arch * 0.5),
                                (half * 0.5, top + arch * 0.28), (half * 0.34, top)])
        }
        // R I P, in single strokes, cut into the face.
        let base: CGFloat = 0.36, tall: CGFloat = 0.22, wide: CGFloat = 0.15
        func bowl(_ x: CGFloat) -> [Spot] {
            [(x, base + tall), (x + wide * 0.75, base + tall), (x + wide, base + tall * 0.86),
             (x + wide, base + tall * 0.66), (x + wide * 0.75, base + tall * 0.52),
             (x, base + tall * 0.52)]
        }
        k.stroke(.carving, [(-0.28, base), (-0.28, base + tall)])
        k.stroke(.carving, bowl(-0.28))
        k.stroke(.carving, [(-0.28 + wide * 0.4, base + tall * 0.52), (-0.28 + wide, base)])
        k.stroke(.carving, [(0, base), (0, base + tall)])
        k.stroke(.carving, [(-0.04, base + tall), (0.04, base + tall)])
        k.stroke(.carving, [(-0.04, base), (0.04, base)])
        k.stroke(.carving, [(0.13, base), (0.13, base + tall)])
        k.stroke(.carving, bowl(0.13))
        // Grass at its feet.
        for side in [CGFloat(-1), 1] {
            let root = side * (half + 0.1)
            for (lean, blade) in [(CGFloat(-0.05), CGFloat(0.16)), (0.0, 0.2), (0.06, 0.14)] {
                k.stroke(.grass, [(root, -0.03), (root + side * lean * 0.5, blade * 0.5),
                                  (root + side * lean * 1.5 + 0.02 * side, blade)])
            }
        }
    }

    // MARK: Pumpkins

    /// A jack-o'-lantern: three tones of orange in five lobes, a curled stem
    /// and a leaf, a carved face lit from inside. It grows out of the ground
    /// as `out` goes to one, and sits a little crooked, as the seed says.
    static func pumpkin(_ k: Canvas, _ pumpkin: Halloween.Pumpkin, out: CGFloat, unit: CGFloat,
                        ground: CGFloat) {
        place(k, x: pumpkin.x, y: ground, unit: unit * pumpkinScale * out,
              turn: (hash(pumpkin.seed, 2) - 0.5) * 0.14)
        for side in [CGFloat(-1), 1] {
            k.ellipse(.pumpkinDark, (side * 0.37, 0.4), rx: 0.2, ry: 0.34)
            k.ellipse(.pumpkin, (side * 0.2, 0.42), rx: 0.27, ry: 0.4)
        }
        k.ellipse(.pumpkinFront, (0, 0.43), rx: 0.25, ry: 0.42)
        k.polygon(.pumpkinLight, Canvas.arc((0, 0.43), rx: 0.2, ry: 0.36, from: 2.9, to: 1.75, steps: 6)
            + Canvas.arc((0, 0.43), rx: 0.15, ry: 0.3, from: 1.75, to: 2.9, steps: 6))
        // The stem, curled, with its leaf and a tendril.
        k.ribbon(.stem, [(-0.01, 0.8), (0.0, 0.9), (0.06, 0.98)], [0.115, 0.095, 0.075])
        k.polygon(.leaf, [(0.06, 0.88), (0.18, 0.97), (0.33, 0.95), (0.27, 0.86), (0.15, 0.84)], smoothing: 1)
        k.stroke(.grass, [(0.02, 0.92), (-0.1, 0.99), (-0.18, 0.94), (-0.13, 0.89)])
        face(k, variant: pumpkin.seed % 3)
    }

    /// The face cut into a pumpkin, in the light that shines through it.
    private static func face(_ k: Canvas, variant: Int) {
        switch variant {
        case 0:
            // Triangle eyes and nose, a wide grin of teeth.
            for side in [CGFloat(-1), 1] {
                k.polygon(.glow, [(side * 0.28, 0.54), (side * 0.12, 0.54), (side * 0.2, 0.69)])
            }
            k.polygon(.glow, [(-0.045, 0.45), (0.045, 0.45), (0, 0.53)])
            k.polygon(.glow, [(-0.34, 0.37), (-0.22, 0.31), (-0.11, 0.38), (0, 0.31), (0.11, 0.38),
                              (0.22, 0.31), (0.34, 0.37), (0.26, 0.2), (0.13, 0.13), (0, 0.11),
                              (-0.13, 0.13), (-0.26, 0.2)])
        case 1:
            // Round eyes and a big curved smile.
            for side in [CGFloat(-1), 1] {
                k.circle(.glow, (side * 0.17, 0.6), 0.085)
            }
            k.polygon(.glow, [(0, 0.47), (-0.04, 0.42), (0.04, 0.42)])
            k.polygon(.glow, Canvas.arc((0, 0.5), rx: 0.33, ry: 0.3, from: 3.55, to: 5.87, steps: 10)
                + Canvas.arc((0, 0.54), rx: 0.24, ry: 0.2, from: 5.87, to: 3.55, steps: 10))
        default:
            // Slanted eyes, and a wide mouth with two fangs hanging from it.
            k.polygon(.glow, [(-0.3, 0.68), (-0.1, 0.55), (-0.16, 0.7)])
            k.polygon(.glow, [(0.3, 0.68), (0.1, 0.55), (0.16, 0.7)])
            k.polygon(.glow, [(-0.04, 0.46), (0.04, 0.46), (0, 0.52)])
            k.polygon(.glow, [(-0.31, 0.38), (-0.18, 0.34), (-0.13, 0.2), (-0.07, 0.34), (0.07, 0.34),
                              (0.13, 0.2), (0.18, 0.34), (0.31, 0.38), (0.23, 0.18), (0.0, 0.1),
                              (-0.23, 0.18)])
        }
    }

    // MARK: Wrecks

    /// A smashed pumpkin: an orange flash, a cloud of orange puffs that swells,
    /// rises and thins out, rind, the carved eyes, the stem, seeds and drops
    /// thrown up and falling back. Everything has shrunk to nothing by the end.
    static func splash(_ k: Canvas, _ wreck: Halloween.Wreck, unit: CGFloat, ground: CGFloat) {
        let p = Halloween.wreckProgress(wreck)
        let grow = 1 - (1 - p) * (1 - p)
        let seed = wreck.seed
        let seconds = p * Halloween.splashLife
        let thin = 1 - smooth(0.7, 1, p)
        place(k, x: wreck.x, y: ground, unit: unit * pumpkinScale)
        if p < 0.25 {
            k.star(.pumpkinLight, (0, 0.4), 0.2 + 0.55 * (1 - p / 0.25))
        }
        for index in 0..<16 {
            let angle = hash(seed, index * 3) * 2 * .pi
            let reach = (0.08 + 0.4 * hash(seed, index * 3 + 1)) * (0.35 + 0.65 * grow)
            let own = 0.14 + 0.12 * hash(seed, index * 3 + 2)
            let gone = smooth(0.45 + 0.35 * hash(seed, 70 + index), 1, p)
            let radius = own * (0.5 + 0.7 * grow) * (1 - gone)
            guard radius > 0.005 else { continue }
            let centre: Spot = (cos(angle) * reach * 1.45, 0.4 + sin(angle) * reach * 0.8 + 0.12 * grow)
            k.circle(.splashDark, centre, radius)
            k.circle(.splash, (centre.x - radius * 0.14, centre.y + radius * 0.14), radius * 0.78)
        }
        // A thing thrown up from the middle of the pumpkin, falling back on the ground.
        func thrown(_ index: Int, speed: CGFloat) -> Spot {
            let angle = (0.1 + 0.8 * hash(seed, 100 + index)) * .pi
            let v = speed * (0.7 + 0.6 * hash(seed, 130 + index))
            return (cos(angle) * v * seconds, max(0.03, 0.4 + sin(angle) * v * seconds - 2.2 * seconds * seconds))
        }
        for index in 0..<5 {
            let at = thrown(index, speed: 1.9), size = (0.12 + 0.07 * hash(seed, 160 + index)) * thin
            let turn = seconds * (6 + 6 * hash(seed, 170 + index)) * (index.isMultiple(of: 2) ? 1 : -1)
            guard size > 0.01 else { continue }
            k.polygon(.pumpkin, [(at.x + cos(turn) * size, at.y + sin(turn) * size),
                                 (at.x + cos(turn + 1.9) * size * 0.8, at.y + sin(turn + 1.9) * size * 0.8),
                                 (at.x + cos(turn + 3.3) * size * 0.6, at.y + sin(turn + 3.3) * size * 0.6),
                                 (at.x + cos(turn + 4.6) * size, at.y + sin(turn + 4.6) * size)])
        }
        for index in 0..<2 {
            let at = thrown(10 + index, speed: 1.7), size = 0.085 * thin
            let turn = seconds * 9 + CGFloat(index) * 2
            guard size > 0.01 else { continue }
            k.polygon(.glow, [(at.x + cos(turn) * size, at.y + sin(turn) * size),
                              (at.x + cos(turn + 2.1) * size, at.y + sin(turn + 2.1) * size),
                              (at.x + cos(turn + 4.2) * size, at.y + sin(turn + 4.2) * size)])
        }
        let stem = thrown(20, speed: 1.2)
        if thin > 0.05 {
            k.bar(.stem, stem, (stem.x + cos(seconds * 7) * 0.14 * thin, stem.y + sin(seconds * 7) * 0.14 * thin),
                  0.085 * thin)
        }
        for index in 0..<11 {
            let at = thrown(30 + index, speed: 2.3)
            k.ellipse(.tooth, at, rx: 0.026 * thin, ry: 0.04 * thin, turn: seconds * 8 + CGFloat(index))
        }
        for index in 0..<16 {
            let at = thrown(50 + index, speed: 2.8), radius = 0.04 * thin
            guard radius > 0.004 else { continue }
            k.circle(index.isMultiple(of: 2) ? .splashDark : .splash, at, radius)
        }
    }

    /// A smashed tombstone: it shakes and cracks, then breaks into gravel that
    /// falls and bounces into a heap while grey dust goes up, and the heap
    /// sinks into the ground. Each piece falls on its own from where it was in
    /// the stone.
    static func gravel(_ k: Canvas, _ wreck: Halloween.Wreck, size: CGSize, ground: CGFloat) {
        let p = Halloween.wreckProgress(wreck)
        let seed = wreck.seed
        let cracking: CGFloat = 0.08
        if p < cracking {
            let shake = sin(p * 260) * 0.02 * size.width
            stone(k, Halloween.Stone(x: wreck.x + shake, tilt: wreck.tilt, age: 1), out: 1, size: size, ground: ground)
            k.stroke(.carving, [(-0.22, 0.95), (-0.08, 0.76), (-0.2, 0.6), (0.0, 0.42)])
            k.stroke(.carving, [(0.25, 0.3), (0.1, 0.2), (0.2, 0.08)])
            return
        }
        let seconds = (p - cracking) * Halloween.gravelLife
        let sink = smooth(0.62, 1, p) * 0.34
        place(k, x: wreck.x, y: ground + sink * size.height, unit: size.height)
        let half = size.width / size.height / 2
        let arch = half * 0.86, top = 1 - arch
        let (sine, cosine) = (sin(wreck.tilt), cos(wreck.tilt))
        for index in 0..<12 {
            // Where it was in the stone (turned with it), and how it goes.
            let height = 0.07 + 0.88 * hash(seed, index * 7)
            var reach = half * 0.9
            if height > top { reach = half * (max(0, 1 - ((height - top) / arch) * ((height - top) / arch))).squareRoot() * 0.9 }
            let across = (hash(seed, index * 7 + 1) * 2 - 1) * reach
            let start: Spot = (across * cosine - height * sine, across * sine + height * cosine)
            let radius = 0.085 + 0.085 * hash(seed, index * 7 + 2)
            let (vx, vy) = (across * 2.4 + (hash(seed, index * 7 + 3) - 0.5) * 1.2, hash(seed, index * 7 + 4) * 2.4 - 0.4)
            let gravity: CGFloat = 14
            let lands = start.x + vx * 0.4
            let rest = radius * 1.0 + max(0, 0.2 * (1 - abs(lands) / 0.6)) * hash(seed, index * 7 + 5)
            let fall = (vy + (vy * vy + 2 * gravity * max(0, start.y - rest)).squareRoot()) / gravity
            let aloft = min(seconds, fall)
            var at: Spot = (start.x + vx * aloft, seconds < fall ? start.y + vy * seconds - 0.5 * gravity * seconds * seconds : rest)
            if seconds >= fall {
                let after = seconds - fall
                at.y += 0.04 * abs(sin(after * 16)) * exp(-after * 9)
            }
            let turn = aloft * (hash(seed, index * 7 + 6) * 16 - 8)
            var corners: [Spot] = []
            for corner in 0..<5 {
                let angle = turn + (CGFloat(corner) + 0.3 * hash(seed, index * 11 + corner)) / 5 * 2 * .pi
                let reachOfCorner = radius * (0.75 + 0.4 * hash(seed, index * 13 + corner))
                corners.append((at.x + cos(angle) * reachOfCorner, at.y + sin(angle) * reachOfCorner))
            }
            k.polygon(index.isMultiple(of: 3) ? .stoneShade : .stone, corners)
        }
        // Dust: puffs that start over the whole stone, rise and thin out.
        for index in 0..<7 {
            let gone = smooth(0.1 + 0.2 * hash(seed, 200 + index), 0.45, p)
            let radius = (0.1 + 0.1 * hash(seed, 220 + index)) * (1 - gone)
            guard radius > 0.01 else { continue }
            let spread = (hash(seed, 240 + index) * 2 - 1) * (half + 0.15 * min(1, seconds * 3))
            k.circle(.dust, (spread, 0.12 + 0.5 * hash(seed, 260 + index) * (1 - 0.5 * gone) + 0.25 * min(1, seconds * 2) * hash(seed, 280 + index)), radius)
        }
    }
}

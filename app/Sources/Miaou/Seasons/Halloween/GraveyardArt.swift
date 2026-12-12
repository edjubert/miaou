import CoreGraphics
import Foundation

/// What stays on the ground once it is there: tombstones and pumpkins.
extension HalloweenArt {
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
        place(k, x: pumpkin.x, y: ground, unit: unit * 0.78 * out,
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
}

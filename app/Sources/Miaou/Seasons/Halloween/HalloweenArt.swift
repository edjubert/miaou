import CoreGraphics
import Foundation

/// How the Halloween night looks. The model says where everything is and how
/// far along it is; this draws it, as one vector path per ink, from that state
/// alone, so the picture has nothing to remember between two frames.
///
/// Everything is cartoon, and drawn to be read small: a creature is half a cat
/// high, so its shapes are chunky, outlined, and flat in two or three tones.
/// A pale shape is outlined in the dark and a dark one is edged in violet,
/// which keeps both visible over a white window and over a black one.
///
/// The creatures live in their own files, by family: `UndeadArt` for what
/// climbs out of the ground, `GraveyardArt` for what stays in it, `SkyArt`
/// for what crosses the screen. Each is drawn in units of its own height, on
/// a `Sketch` whose frame the night moves from one creature to the next.
enum HalloweenArt {
    typealias Canvas = Sketch<Ink>
    typealias Spot = Sketch<Ink>.Spot

    /// How an ink is painted: a fill, with an edge when it has one, or a line
    /// of one width.
    enum Look {
        case fill(CGColor, edge: CGColor? = nil, width: CGFloat = 1)
        case line(CGColor, width: CGFloat)
    }

    /// One colour of the night, in the order it is painted, back to front.
    /// The outline of a line is the ink just before it, drawn wider under it.
    enum Ink: Int, SketchInk {
        // The ground: the dirt a grave opens in, the stones and their grass.
        case earth, stoneShade, stone, stoneLight, moss, carvingEdge, carving, grass
        // The pumpkins.
        case pumpkinDark, pumpkin, pumpkinFront, pumpkinLight, stem, leaf, glow
        // What climbs out of the ground.
        case skinShade, skin, pants, shoe, shirtShade, shirt, hair, eyeWhite
        case boneEdge, boneLine, bone, boneShade, dark, tooth, eyeGlow
        // The soil heaped in front of it, over its feet.
        case soil
        // What a zombie bursts into, what a pumpkin splashes into, what a stone leaves in the air.
        case bloodDark, blood, bloodLight, splashDark, splash, dust
        // What crosses the screen: spiders, bats and witches.
        case threadHalo, thread, spiderLegRim, spiderLeg, spider, spiderMark, spiderEye
        case batWing, batRib, batBody, batEye, fang
        case broomEdge, broom, straw, witchHair, witchDress, witchSkin, witchEye, witchHat
        case hatBand, buckle, inkTop

        var outline: Ink? {
            switch self {
            case .carving: return .carvingEdge
            case .boneLine: return .boneEdge
            case .thread: return .threadHalo
            case .spiderLeg: return .spiderLegRim
            case .broom: return .broomEdge
            default: return nil
            }
        }

        var look: Look {
            let line = HalloweenArt.rgb(0.10, 0.07, 0.14)
            let violet = HalloweenArt.rgb(0.68, 0.58, 0.92)
            let pumpkinEdge = HalloweenArt.rgb(0.42, 0.16, 0.03)
            switch self {
            case .earth: return .fill(HalloweenArt.rgb(0.34, 0.24, 0.21), edge: line)
            case .stoneShade: return .fill(HalloweenArt.rgb(0.50, 0.51, 0.63), edge: line)
            case .stone: return .fill(HalloweenArt.rgb(0.73, 0.74, 0.83), edge: line)
            case .stoneLight: return .fill(HalloweenArt.rgb(0.90, 0.91, 0.97))
            case .moss: return .fill(HalloweenArt.rgb(0.43, 0.63, 0.34))
            case .carvingEdge: return .line(HalloweenArt.rgb(0.93, 0.94, 0.99, 0.95), width: 2.2)
            case .carving: return .line(HalloweenArt.rgb(0.29, 0.30, 0.42), width: 1.1)
            case .grass: return .line(HalloweenArt.rgb(0.30, 0.56, 0.26), width: 1.2)
            case .pumpkinDark: return .fill(HalloweenArt.rgb(0.84, 0.42, 0.07), edge: pumpkinEdge)
            case .pumpkin: return .fill(HalloweenArt.rgb(0.99, 0.60, 0.13), edge: pumpkinEdge)
            case .pumpkinFront: return .fill(HalloweenArt.rgb(1.0, 0.67, 0.18), edge: pumpkinEdge)
            case .pumpkinLight: return .fill(HalloweenArt.rgb(1.0, 0.80, 0.45, 0.9))
            case .stem: return .fill(HalloweenArt.rgb(0.42, 0.48, 0.20), edge: HalloweenArt.rgb(0.17, 0.20, 0.07))
            case .leaf: return .fill(HalloweenArt.rgb(0.40, 0.66, 0.27), edge: HalloweenArt.rgb(0.14, 0.28, 0.09))
            case .glow: return .fill(HalloweenArt.rgb(1.0, 0.89, 0.34), edge: HalloweenArt.rgb(0.58, 0.22, 0.02), width: 0.7)
            case .skinShade: return .fill(HalloweenArt.rgb(0.41, 0.60, 0.33), edge: line)
            case .skin: return .fill(HalloweenArt.rgb(0.64, 0.82, 0.45), edge: line)
            case .pants: return .fill(HalloweenArt.rgb(0.30, 0.32, 0.48), edge: line)
            case .shoe: return .fill(HalloweenArt.rgb(0.27, 0.18, 0.15), edge: line)
            case .shirt: return .fill(HalloweenArt.rgb(0.58, 0.46, 0.76), edge: line)
            case .shirtShade: return .fill(HalloweenArt.rgb(0.42, 0.32, 0.58), edge: line)
            case .hair: return .fill(HalloweenArt.rgb(0.26, 0.18, 0.22), edge: line)
            case .eyeWhite: return .fill(HalloweenArt.rgb(1.0, 0.99, 0.92), edge: line, width: 0.6)
            case .boneEdge: return .line(line, width: 3.2)
            case .boneLine: return .line(HalloweenArt.rgb(0.98, 0.96, 0.87), width: 1.8)
            case .boneShade: return .fill(HalloweenArt.rgb(0.83, 0.79, 0.66))
            case .bone: return .fill(HalloweenArt.rgb(0.98, 0.96, 0.87), edge: line)
            case .dark: return .fill(HalloweenArt.rgb(0.09, 0.06, 0.12))
            case .tooth: return .fill(HalloweenArt.rgb(0.99, 0.98, 0.88))
            case .eyeGlow: return .fill(HalloweenArt.rgb(0.74, 1.0, 0.40))
            case .soil: return .fill(HalloweenArt.rgb(0.42, 0.30, 0.24), edge: line)
            case .bloodDark: return .fill(HalloweenArt.rgb(0.52, 0.05, 0.10))
            case .blood: return .fill(HalloweenArt.rgb(0.82, 0.11, 0.14))
            case .bloodLight: return .fill(HalloweenArt.rgb(0.99, 0.38, 0.32))
            case .splashDark: return .fill(HalloweenArt.rgb(0.86, 0.40, 0.06))
            case .splash: return .fill(HalloweenArt.rgb(1.0, 0.62, 0.14))
            case .dust: return .fill(HalloweenArt.rgb(0.82, 0.82, 0.88, 0.55))
            case .threadHalo: return .line(HalloweenArt.rgb(0.10, 0.10, 0.22, 0.30), width: 1.6)
            case .thread: return .line(HalloweenArt.rgb(1, 1, 1, 0.96), width: 0.6)
            case .spiderLegRim: return .line(violet, width: 2.8)
            case .spiderLeg: return .line(HalloweenArt.rgb(0.13, 0.10, 0.19), width: 1.5)
            case .spider: return .fill(HalloweenArt.rgb(0.16, 0.11, 0.22), edge: violet, width: 0.9)
            case .spiderMark: return .fill(HalloweenArt.rgb(0.90, 0.17, 0.21))
            case .spiderEye: return .fill(HalloweenArt.rgb(0.98, 0.98, 0.84), edge: line, width: 0.5)
            case .batWing: return .fill(HalloweenArt.rgb(0.34, 0.23, 0.52), edge: violet, width: 0.9)
            case .batRib: return .line(HalloweenArt.rgb(0.66, 0.54, 0.90, 0.9), width: 0.7)
            case .batBody: return .fill(HalloweenArt.rgb(0.20, 0.14, 0.30), edge: violet, width: 0.9)
            case .batEye: return .fill(HalloweenArt.rgb(1.0, 0.91, 0.30))
            case .fang: return .fill(HalloweenArt.rgb(1, 1, 1))
            case .broomEdge: return .line(line, width: 3.4)
            case .broom: return .line(HalloweenArt.rgb(0.58, 0.38, 0.21), width: 2.0)
            case .straw: return .fill(HalloweenArt.rgb(0.92, 0.74, 0.32), edge: HalloweenArt.rgb(0.42, 0.26, 0.05))
            case .witchHair: return .fill(HalloweenArt.rgb(0.22, 0.15, 0.32), edge: violet, width: 0.8)
            case .witchDress: return .fill(HalloweenArt.rgb(0.52, 0.30, 0.70), edge: HalloweenArt.rgb(0.14, 0.08, 0.22))
            case .witchSkin: return .fill(HalloweenArt.rgb(0.66, 0.84, 0.44), edge: HalloweenArt.rgb(0.14, 0.08, 0.22))
            case .witchEye: return .fill(HalloweenArt.rgb(1.0, 0.99, 0.90), edge: HalloweenArt.rgb(0.14, 0.08, 0.22), width: 0.5)
            case .witchHat: return .fill(HalloweenArt.rgb(0.19, 0.13, 0.30), edge: violet, width: 0.9)
            case .hatBand: return .fill(HalloweenArt.rgb(0.99, 0.60, 0.13), edge: HalloweenArt.rgb(0.14, 0.08, 0.22), width: 0.7)
            case .buckle: return .fill(HalloweenArt.rgb(1.0, 0.87, 0.32), edge: HalloweenArt.rgb(0.14, 0.08, 0.22), width: 0.6)
            case .inkTop: return .fill(HalloweenArt.rgb(0.08, 0.05, 0.11))
            }
        }
    }

    /// The whole night, one path per ink in the order of `Ink.allCases`: the
    /// ground first, what comes out of it, then what crosses the sky.
    static func paths(for night: Halloween, in size: CGSize) -> [CGPath] {
        let unit = night.height
        let sketch = Canvas(frame: .init(origin: .zero, scale: max(unit, 1)))
        guard size.width > 0, size.height > 0 else { return sketch.paths }
        let ground = size.height

        for stone in night.stones {
            let out = night.stoneOut(stone)
            guard out > 0 else { continue }
            self.stone(sketch, stone, out: out, size: night.stoneSize, ground: ground)
        }
        for pumpkin in night.pumpkins {
            let out = night.pumpkinOut(pumpkin)
            guard out > 0 else { continue }
            self.pumpkin(sketch, pumpkin, out: out, unit: unit, ground: ground)
        }
        for grave in night.graves {
            mound(sketch, at: grave.x, unit: unit, ground: ground)
            let body = night.bodyOut(grave)
            if body > 0 {
                switch grave.kind {
                case .zombie: zombie(sketch, grave, out: body, unit: unit, ground: ground)
                case .skeleton: skeleton(sketch, grave, out: body, unit: unit, ground: ground)
                }
            } else if night.handOut(grave) > 0 {
                hand(sketch, grave, out: night.handOut(grave), unit: unit, ground: ground)
            }
            clods(sketch, at: grave.x, unit: unit, ground: ground)
        }
        for burst in night.bursts {
            self.burst(sketch, burst, unit: unit)
        }
        for pile in night.bones {
            self.bones(sketch, pile, unit: unit, ground: ground)
        }
        for wreck in night.wrecks {
            switch wreck.kind {
            case .pumpkin: splash(sketch, wreck, unit: unit, ground: ground)
            case .stone: gravel(sketch, wreck, size: night.stoneSize, ground: ground)
            }
        }
        for spider in night.spiders {
            self.spider(sketch, spider, unit: unit)
        }
        for bat in night.bats {
            self.bat(sketch, bat, unit: unit)
        }
        for witch in night.witches {
            self.witch(sketch, witch, unit: unit)
        }
        return sketch.paths
    }

    // MARK: Helpers

    static func rgb(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat, _ alpha: CGFloat = 1) -> CGColor {
        CGColor(red: red, green: green, blue: blue, alpha: alpha)
    }

    /// 0 below `from`, 1 above `to`, an S in between.
    static func smooth(_ from: CGFloat, _ to: CGFloat, _ value: CGFloat) -> CGFloat {
        let t = min(1, max(0, (value - from) / (to - from)))
        return t * t * (3 - 2 * t)
    }

    static func mix(_ a: CGFloat, _ b: CGFloat, _ t: CGFloat) -> CGFloat {
        a + (b - a) * t
    }

    /// A stable pseudo-random number in 0..<1 for the same two integers, so a
    /// creature has the same quirks on every frame.
    static func hash(_ a: Int, _ b: Int) -> CGFloat {
        let value = sin(Double(a &* 127 &+ b &* 311) * 12.9898) * 43758.5453
        return CGFloat(value - value.rounded(.down))
    }

    /// Draws a part of a picture in a frame of its own: its `pivot` (the
    /// origin, unless the part is drawn where it stands) set down on `spot`,
    /// turned and scaled about it, so a skull rolls about itself and a leg
    /// falls about its middle, not about the feet of the skeleton they belong
    /// to. The frame is put back afterwards.
    static func inset(_ sketch: Canvas, at spot: Spot, turn: CGFloat = 0, scale: CGFloat = 1,
                      pivot: Spot = (0, 0), _ draw: () -> Void) {
        let saved = sketch.frame
        sketch.frame = .init(origin: sketch.at(spot), scale: saved.scale * scale,
                             mirror: saved.mirror, turn: saved.turn + turn, pan: pivot)
        draw()
        sketch.frame = saved
    }

    /// Sets the frame the next shapes are drawn in: the origin at (`x`, `y`) of
    /// the view, a unit worth `unit` points, optionally mirrored and turned.
    /// A creature still coming out of the ground is given a `y` below it.
    static func place(_ sketch: Canvas, x: CGFloat, y: CGFloat, unit: CGFloat, mirror: CGFloat = 1,
                      turn: CGFloat = 0) {
        sketch.frame = .init(origin: CGPoint(x: x, y: y), scale: unit,
                             mirror: mirror >= 0 ? 1 : -1, turn: turn)
    }
}

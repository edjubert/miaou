import CoreGraphics
import Foundation

/// What crosses the screen: a spider on its thread, a bat, a witch on her
/// broom. They are dark creatures on a screen that may be dark, so each is
/// edged in a lighter violet.
extension HalloweenArt {
    /// How big a witch and a spider are drawn, in creatures: a witch's whole
    /// figure is about two and a half units wide, a spider's legs about nine tenths of its side.
    static let witchScale: CGFloat = 0.6
    static let spiderScale: CGFloat = 1.0

    // MARK: The spider

    /// A spider on its thread: a white thread from the top of the screen to
    /// the abdomen, the body hanging from it and swaying, eight legs that
    /// work while it climbs or falls and while it hangs.
    static func spider(_ k: Canvas, _ spider: Halloween.Spider, unit: CGFloat) {
        let side = unit * spiderScale
        place(k, x: spider.x, y: spider.y, unit: side)
        k.stroke(.thread, [(0, spider.y / side), (0, 0.17)])
        let moving = spider.state != .hanging
        let phase = moving ? spider.y * 0.22 : spider.waited * 5
        let sway = moving ? 0 : sin(spider.waited * 2.4) * 0.08
        // The body hangs from the thread, so it swings about the point it hangs from.
        inset(k, at: (0, 0.17), turn: sway) {
            // Legs first, four a side, each bent at the knee and moving on its own beat.
            let legs: [(Spot, Spot, Spot)] = [
                ((0.06, -0.30), (0.22, -0.28), (0.33, -0.50)),
                ((0.075, -0.275), (0.27, -0.2), (0.43, -0.37)),
                ((0.08, -0.25), (0.28, -0.12), (0.45, -0.15)),
                ((0.07, -0.22), (0.24, -0.01), (0.37, 0.09)),
            ]
            for (index, leg) in legs.enumerated() {
                let beat = sin(phase + CGFloat(index) * 1.3) * 0.035
                for mirror in [CGFloat(-1), 1] {
                    let kneeLift = beat * (index.isMultiple(of: 2) ? 1 : -1)
                    k.stroke(.spiderLeg, [(mirror * leg.0.x, leg.0.y),
                                          (mirror * leg.1.x, leg.1.y + kneeLift),
                                          (mirror * leg.2.x, leg.2.y + beat)])
                }
            }
            k.ellipse(.spider, (0, -0.17), rx: 0.118, ry: 0.15)
            k.polygon(.spiderMark, [(-0.032, -0.1), (0.032, -0.1), (0, -0.17)])
            k.polygon(.spiderMark, [(-0.036, -0.245), (0.036, -0.245), (0, -0.17)])
            k.ellipse(.spider, (0, -0.35), rx: 0.088, ry: 0.082)
            for eye in [CGFloat(-1), 1] {
                k.circle(.spiderEye, (eye * 0.037, -0.36), 0.034)
                k.circle(.inkTop, (eye * 0.037, -0.37), 0.016)
                k.circle(.spiderEye, (eye * 0.07, -0.325), 0.017)
                k.polygon(.fang, [(eye * 0.045, -0.425), (eye * 0.012, -0.425), (eye * 0.03, -0.475)])
            }
        }
    }

    // MARK: The bat

    /// A bat seen from the front, its wings beating: a small furred body with
    /// pointed ears and two glowing eyes, two scalloped wings with their
    /// finger bones, wrist up when the wing is up.
    static func bat(_ k: Canvas, _ bat: Halloween.Bat, unit: CGFloat) {
        let span = unit * 0.84
        let flap = sin(bat.flap + bat.phase)
        place(k, x: bat.x, y: bat.y, unit: span, turn: -flap * 0.04 * (bat.speed >= 0 ? 1 : -1))
        for side in [CGFloat(-1), 1] {
            func wing(_ x: CGFloat, _ y: CGFloat, _ lift: CGFloat) -> Spot { (side * x, y + lift * flap) }
            let shoulder = wing(0.07, 0.03, 0)
            let wrist = wing(0.27, 0.12, 0.18)
            let tip = wing(0.5, 0.06, 0.34)
            let edge = [wing(0.40, -0.08, 0.22), wing(0.355, -0.01, 0.2), wing(0.28, -0.13, 0.15),
                        wing(0.22, -0.05, 0.1), wing(0.14, -0.15, 0.06)]
            k.polygon(.batWing, [shoulder, wrist, tip] + edge + [(side * 0.07, -0.1)])
            k.stroke(.batRib, [shoulder, wrist, tip])
            for point in [edge[0], edge[2], edge[4]] { k.stroke(.batRib, [wrist, point]) }
        }
        k.ellipse(.batBody, (0, 0), rx: 0.085, ry: 0.14)
        k.circle(.batBody, (0, 0.15), 0.075)
        for side in [CGFloat(-1), 1] {
            k.polygon(.batBody, [(side * 0.035, 0.2), (side * 0.085, 0.31), (side * 0.01, 0.23)])
            k.circle(.batEye, (side * 0.032, 0.16), 0.026)
        }
    }

    // MARK: The witch

    /// A witch on her broom, in profile, flying right (the night mirrors her
    /// when she flies left): hooked nose, hair and cloak streaming behind,
    /// the tip of the hat flopped over, a bundle of straw at the end of the
    /// broom and a few sparks falling off it.
    static func witch(_ k: Canvas, _ witch: Halloween.Witch, unit: CGFloat) {
        let flutter = sin(witch.phase * 2)
        let bob = sin(witch.phase) * 0.06
        place(k, x: witch.x, y: witch.y - bob * unit, unit: unit * witchScale,
              mirror: witch.speed >= 0 ? 1 : -1)

        // The broom: a stick, and straw bound at the end of it.
        k.stroke(.broom, [(-0.66, -0.16), (1.0, 0.02)])
        k.polygon(.straw, [(-0.62, -0.08), (-1.28, 0.02 + 0.03 * flutter), (-1.4, -0.14),
                           (-1.3, -0.3 - 0.03 * flutter), (-0.64, -0.23)], smoothing: 1)
        for (index, y) in [CGFloat(-0.02), -0.09, -0.16, -0.23].enumerated() {
            k.bar(.inkTop, (-0.7, -0.15 + CGFloat(index) * -0.02),
                  (-1.32, y - 0.04 + 0.02 * flutter), 0.014)
        }
        k.bar(.hatBand, (-0.61, -0.07), (-0.63, -0.24), 0.055)

        // Hair, streaming back.
        k.ribbon(.witchHair, [(0.27, 0.72), (0.04, 0.72), (-0.2, 0.62 + 0.05 * flutter),
                              (-0.42, 0.55 + 0.08 * flutter)], [0.2, 0.19, 0.14, 0.05])
        k.ribbon(.witchHair, [(0.2, 0.62), (-0.02, 0.56 + 0.03 * flutter),
                              (-0.2, 0.44 + 0.07 * flutter)], [0.12, 0.1, 0.03])

        // A leg and a boot, hanging under the broom.
        k.ribbon(.witchHair, [(0.32, -0.08), (0.38, -0.26), (0.31, -0.46)], [0.1, 0.085, 0.07])
        k.polygon(.witchHat, [(0.22, -0.43), (0.36, -0.41), (0.54, -0.49), (0.5, -0.57),
                              (0.22, -0.56)], smoothing: 1)

        // The dress, one piece from the collar down to a hem that streams back.
        k.polygon(.witchDress, [(0.18, 0.54), (0.04, 0.37), (-0.04, 0.12),
                                (-0.2, 0.02), (-0.46, -0.04 + 0.04 * flutter),
                                (-0.66, -0.22 + 0.07 * flutter), (-0.44, -0.3 + 0.03 * flutter),
                                (-0.22, -0.42), (0.0, -0.34), (0.2, -0.4), (0.38, -0.28),
                                (0.42, -0.1), (0.3, 0.12), (0.43, 0.34), (0.34, 0.54)],
                  smoothing: 1)
        k.ribbon(.witchDress, [(0.31, 0.42), (0.47, 0.22), (0.52, 0.05)], [0.11, 0.095, 0.08])
        k.circle(.witchSkin, (0.53, 0.03), 0.052)

        // The head, in profile: a hooked nose with a wart, a sharp chin.
        k.ellipse(.witchSkin, (0.36, 0.68), rx: 0.15, ry: 0.145)
        k.polygon(.witchSkin, [(0.46, 0.73), (0.63, 0.63), (0.67, 0.56), (0.59, 0.58), (0.47, 0.6)],
                  smoothing: 1)
        k.ellipse(.witchSkin, (0.45, 0.54), rx: 0.045, ry: 0.04)
        k.circle(.inkTop, (0.61, 0.6), 0.014)
        k.ellipse(.witchEye, (0.43, 0.71), rx: 0.042, ry: 0.047)
        k.circle(.inkTop, (0.447, 0.705), 0.021)
        k.bar(.inkTop, (0.36, 0.775), (0.47, 0.745), 0.022)
        k.bar(.inkTop, (0.4, 0.585), (0.49, 0.58), 0.018)

        // The hat: a brim, a cone that leans back and flops over at the tip,
        // an orange band with a buckle.
        k.ellipse(.witchHat, (0.33, 0.83), rx: 0.3, ry: 0.056, turn: 0.1)
        k.polygon(.witchHat, [(0.5, 0.85), (0.4, 1.0), (0.24, 1.16), (0.0, 1.3 + 0.04 * flutter),
                              (-0.14, 1.25 + 0.06 * flutter), (-0.02, 1.16), (0.12, 1.02),
                              (0.18, 0.9), (0.17, 0.85)], smoothing: 1)
        k.polygon(.hatBand, [(0.17, 0.85), (0.5, 0.86), (0.49, 0.93), (0.18, 0.93)], smoothing: 1)
        k.polygon(.buckle, [(0.3, 0.855), (0.37, 0.855), (0.37, 0.925), (0.3, 0.925)])

        // Sparks off the end of the broom.
        for index in 0..<4 {
            let age = (witch.phase * 0.5 + CGFloat(index) * 0.25).truncatingRemainder(dividingBy: 1)
            k.star(.batEye, (-1.35 - age * 0.55, -0.12 - 0.2 * CGFloat(index % 2) + age * 0.1),
                   0.1 * sin(age * .pi))
        }
    }
}

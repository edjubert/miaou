import CoreGraphics
import Foundation

/// What climbs out of the ground, and what a touch leaves of it: the mound, a
/// hand, a zombie, a skeleton, a heap of bones, a red cloud. Each is drawn
/// about the middle of its feet, in units of its own height, facing right;
/// the night mirrors it when it faces left.
extension HalloweenArt {
    // MARK: The grave

    /// The dirt a grave opens in, heaped behind whatever climbs out of it.
    static func mound(_ k: Canvas, at x: CGFloat, unit: CGFloat, ground: CGFloat) {
        place(k, x: x, y: ground, unit: unit)
        k.polygon(.earth, [(-0.50, -0.08), (-0.47, 0.0), (-0.35, 0.07), (-0.16, 0.115),
                           (0.08, 0.12), (0.28, 0.085), (0.44, 0.02), (0.50, -0.08)], smoothing: 2)
    }

    /// Clods of it in front, over the feet of whatever stands there.
    static func clods(_ k: Canvas, at x: CGFloat, unit: CGFloat, ground: CGFloat) {
        place(k, x: x, y: ground, unit: unit)
        let clods: [(CGFloat, CGFloat, CGFloat)] = [(-0.33, 0.025, 0.055), (-0.17, 0.06, 0.045),
                                                    (0.13, 0.05, 0.05), (0.3, 0.03, 0.05),
                                                    (0.42, -0.005, 0.04)]
        for (x, y, radius) in clods {
            k.ellipse(.soil, (x, y), rx: radius, ry: radius * 0.78)
        }
    }

    // MARK: The hand

    /// The first thing out of the ground: a forearm and a hand, fingers
    /// clawing at the air, half a creature high once it is all out.
    static func hand(_ k: Canvas, _ grave: Halloween.Grave, out: CGFloat, unit: CGFloat,
                     ground: CGFloat) {
        place(k, x: grave.x + 0.02 * unit, y: ground + (1 - out) * 0.5 * unit, unit: unit,
              mirror: grave.facing)
        let claw = sin(grave.age * 9) * 0.5 + 0.5
        let sway = sin(grave.age * 5) * 0.02
        k.ribbon(.skin, [(0, -0.12), (sway * 0.5, 0.1), (sway, 0.29)], [0.118, 0.098, 0.088])
        k.ellipse(.skin, (sway, 0.335), rx: 0.094, ry: 0.076)
        for index in 0..<4 {
            let spread = (CGFloat(index) - 1.5) * 0.42 * (1 - 0.45 * claw)
            let base: Spot = (sway + (CGFloat(index) - 1.5) * 0.052, 0.37)
            let tip: Spot = (base.x + sin(spread) * 0.115, base.y + cos(spread) * 0.115 * (1 - 0.18 * claw))
            k.ribbon(.skin, [base, tip], [0.064, 0.05])
        }
        k.ribbon(.skin, [(sway - 0.08, 0.32), (sway - 0.145, 0.375 + claw * 0.02)], [0.062, 0.048])
    }

    // MARK: The zombie

    /// A zombie: green, ragged, one eye bigger than the other, its arms out
    /// in front of it. It climbs out with its arms up and lowers them once it
    /// is out, and then it shuffles.
    static func zombie(_ k: Canvas, _ grave: Halloween.Grave, out: CGFloat, unit: CGFloat,
                       ground: CGFloat) {
        let walking = grave.age >= Halloween.bodyTime
        let gait = walking ? (grave.age - Halloween.bodyTime) * 5 : 0
        let step: CGFloat = walking ? sin(gait) : 0
        let bob: CGFloat = walking ? abs(sin(gait)) * 0.014 : 0
        let reach = smooth(0.45, 1, out)
        let wobble = (1 - out) * sin(grave.age * 17) * 0.02
        place(k, x: grave.x + wobble * unit, y: ground + (1 - out) * 1.05 * unit, unit: unit,
              mirror: grave.facing)
        let hip: CGFloat = 0.40 + bob

        // The legs, the one behind first.
        for (x, swing) in [(CGFloat(-0.07), -step), (0.08, step)] {
            let foot: Spot = (x + swing * 0.09, 0.045 + max(0, swing) * 0.04)
            let knee: Spot = ((x + foot.x) / 2 + 0.012, (hip + foot.y) / 2 + 0.01)
            k.ribbon(.pants, [(x, hip), knee, foot], [0.16, 0.14, 0.125])
            k.ellipse(.shoe, (foot.x + 0.04, foot.y - 0.004), rx: 0.08, ry: 0.042)
        }

        // An arm: up while it climbs, out in front once it is up.
        func arm(from shoulder: Spot, skin: Ink, sleeve: Ink, bounce: CGFloat) {
            let elbow: Spot = (shoulder.x + mix(0.05, 0.16, reach),
                               shoulder.y + mix(0.17, -0.03, reach) + bounce)
            let hand: Spot = (elbow.x + mix(0.04, 0.17, reach), elbow.y + mix(0.17, -0.012, reach) + bounce)
            k.ribbon(skin, [shoulder, elbow, hand], [0.085, 0.07, 0.06])
            k.ellipse(skin, hand, rx: 0.064, ry: 0.055)
            let aim = atan2(hand.y - elbow.y, hand.x - elbow.x)
            for finger in [CGFloat(-0.6), 0, 0.6] {
                let base: Spot = (hand.x + cos(aim) * 0.03, hand.y + sin(aim) * 0.03)
                let tip: Spot = (hand.x + cos(aim + finger) * 0.105, hand.y + sin(aim + finger) * 0.105)
                k.ribbon(skin, [base, tip], [0.05, 0.038])
            }
            let cuff: Spot = (mix(shoulder.x, elbow.x, 0.8), mix(shoulder.y, elbow.y, 0.8))
            k.ribbon(sleeve, [shoulder, cuff], [0.118, 0.1])
        }
        arm(from: (-0.05, 0.62), skin: .skinShade, sleeve: .shirtShade, bounce: -0.012 * step)

        // The torso: skin under a shirt in tatters, torn at the side and along the hem.
        k.polygon(.skin, [(-0.12, 0.62), (0.14, 0.62), (0.14, 0.40), (-0.11, 0.40)])
        k.polygon(.shirt, [(-0.155, 0.655), (-0.09, 0.69), (0.11, 0.695), (0.185, 0.64),
                           (0.16, 0.57), (0.095, 0.53), (0.17, 0.485), (0.165, 0.43),
                           (0.12, 0.38), (0.08, 0.43), (0.03, 0.365), (-0.02, 0.43),
                           (-0.065, 0.375), (-0.1, 0.43), (-0.15, 0.385), (-0.17, 0.5)],
                  smoothing: 0)
        arm(from: (0.10, 0.625), skin: .skin, sleeve: .shirt, bounce: 0.012 * step)

        // The head.
        let head: Spot = (0.035, 0.85 + bob)
        k.ellipse(.skinShade, (head.x - 0.15, head.y - 0.02), rx: 0.04, ry: 0.055)
        k.ellipse(.skin, head, rx: 0.17, ry: 0.162, turn: -0.1)
        k.ellipse(.skin, (head.x + 0.165, head.y - 0.012), rx: 0.034, ry: 0.03)
        k.polygon(.hair, [(head.x - 0.15, head.y + 0.03), (head.x - 0.175, head.y + 0.135),
                          (head.x - 0.09, head.y + 0.12), (head.x - 0.095, head.y + 0.225),
                          (head.x - 0.02, head.y + 0.15), (head.x + 0.03, head.y + 0.235),
                          (head.x + 0.075, head.y + 0.145), (head.x + 0.145, head.y + 0.17),
                          (head.x + 0.125, head.y + 0.07), (head.x + 0.02, head.y + 0.09),
                          (head.x - 0.075, head.y + 0.06)])
        // One eye bigger than the other, both staring.
        k.ellipse(.eyeWhite, (head.x + 0.08, head.y + 0.02), rx: 0.054, ry: 0.06)
        k.ellipse(.eyeWhite, (head.x - 0.035, head.y + 0.03), rx: 0.037, ry: 0.043)
        k.circle(.dark, (head.x + 0.095, head.y + 0.012), 0.022)
        k.circle(.dark, (head.x - 0.022, head.y + 0.022), 0.015)
        k.bar(.dark, (head.x + 0.025, head.y + 0.098), (head.x + 0.13, head.y + 0.078), 0.022)
        k.bar(.dark, (head.x - 0.08, head.y + 0.085), (head.x + 0.0, head.y + 0.092), 0.018)
        // A slack mouth with two teeth, and a stitched scar across the cheek.
        k.ellipse(.dark, (head.x + 0.05, head.y - 0.08), rx: 0.078, ry: 0.04, turn: -0.1)
        k.bar(.tooth, (head.x + 0.025, head.y - 0.056), (head.x + 0.025, head.y - 0.082), 0.024)
        k.bar(.tooth, (head.x + 0.075, head.y - 0.06), (head.x + 0.075, head.y - 0.086), 0.024)
    }

    // MARK: The skeleton

    /// A skeleton: a skull whose jaw chatters on a spine and four pairs of
    /// ribs, one hand waving. Bones are lines, so they stay thin and light.
    /// It is drawn in parts (legs, pelvis, ribs, arms, skull) because that is
    /// how it comes apart.
    static func skeleton(_ k: Canvas, _ grave: Halloween.Grave, out: CGFloat, unit: CGFloat,
                         ground: CGFloat) {
        let sway = sin(grave.age * 2.4) * 0.012
        let wave = sin(grave.age * 7)
        let chatter = max(0, sin(grave.age * 6.5)) * 0.032
        place(k, x: grave.x + sway * unit, y: ground + (1 - out) * 1.05 * unit, unit: unit,
              mirror: grave.facing)
        for side in [CGFloat(-1), 1] { legBones(k, side: side) }
        pelvisBone(k)
        ribcage(k)
        armBones(k, waving: false, wave: 0)
        armBones(k, waving: true, wave: wave)
        inset(k, at: (0, 0.825)) { skull(k, open: chatter) }
    }

    /// A leg: thigh, shin, a knee that shows, a flat foot.
    private static func legBones(_ k: Canvas, side: CGFloat) {
        let ankle: Spot = (side * 0.065, 0.055)
        k.stroke(.boneLine, [(side * 0.05, 0.41), (side * 0.07, 0.225), ankle, (ankle.x + 0.08, 0.042)])
        k.circle(.bone, (side * 0.07, 0.225), 0.03)
        k.ellipse(.bone, (ankle.x + 0.05, 0.04), rx: 0.055, ry: 0.025)
    }

    private static func pelvisBone(_ k: Canvas) {
        k.ellipse(.bone, (0, 0.415), rx: 0.105, ry: 0.045)
    }

    /// The spine, four pairs of ribs and the collar bone.
    private static func ribcage(_ k: Canvas) {
        k.stroke(.boneLine, [(0, 0.43), (0, 0.67)])
        let ribs: [(CGFloat, CGFloat)] = [(0.62, 0.115), (0.565, 0.125), (0.51, 0.115), (0.455, 0.09)]
        for (height, reach) in ribs {
            for side in [CGFloat(-1), 1] {
                k.stroke(.boneLine, [(0, height), (side * reach * 0.55, height + 0.018),
                                     (side * reach, height - 0.012),
                                     (side * reach * 0.92, height - 0.045)])
            }
        }
        k.stroke(.boneLine, [(-0.14, 0.655), (0, 0.67), (0.14, 0.655)])
    }

    /// An arm: it hangs, or it waves with a hand held up.
    private static func armBones(_ k: Canvas, waving: Bool, wave: CGFloat) {
        let arm: [Spot] = waving
            ? [(0.14, 0.655), (0.235, 0.585), (0.27 + 0.015 * wave, 0.745 + 0.02 * wave)]
            : [(-0.14, 0.655), (-0.19, 0.52), (-0.17, 0.39)]
        k.stroke(.boneLine, arm)
        k.circle(.bone, arm[1], 0.026)
        let wrist = arm[2]
        for finger in [CGFloat(-0.5), 0, 0.5] {
            let aim: CGFloat = (waving ? .pi / 2 : -.pi / 2) + finger
            k.stroke(.boneLine, [wrist, (wrist.x + cos(aim) * 0.065, wrist.y + sin(aim) * 0.065)])
        }
    }

    /// A skull about its own centre, facing right: cranium, jaw, sockets with
    /// a green glint in them, a nose, teeth.
    static func skull(_ k: Canvas, open: CGFloat) {
        k.polygon(.bone, [(-0.085, -0.1 - open), (0.085, -0.1 - open), (0.072, -0.152 - open),
                          (-0.072, -0.152 - open)], smoothing: 1)
        k.ellipse(.bone, (0, 0), rx: 0.15, ry: 0.14)
        k.polygon(.boneShade, Canvas.arc((0, 0), rx: 0.14, ry: 0.13, from: -1.9, to: -0.2, steps: 8)
            + Canvas.arc((0.025, 0.02), rx: 0.115, ry: 0.105, from: -0.2, to: -1.9, steps: 8))
        for side in [CGFloat(-1), 1] {
            k.ellipse(.dark, (side * 0.056, -0.005), rx: 0.046, ry: 0.053)
            k.circle(.eyeGlow, (side * 0.056 + 0.008, -0.005), 0.014)
        }
        k.polygon(.dark, [(0, -0.04), (-0.02, -0.082), (0.02, -0.082)])
        for x in [CGFloat(-0.045), -0.015, 0.015, 0.045] {
            k.bar(.dark, (x, -0.1), (x, -0.135 - open), 0.017)
        }
    }

    // MARK: What a touch leaves

    /// The red cloud a zombie goes up in: a flash, then puffs that swell and
    /// rise and thin out one by one, drops flung further, a few green scraps.
    static func burst(_ k: Canvas, _ burst: Halloween.Burst, unit: CGFloat) {
        let p = Halloween.burstProgress(burst)
        let grow = 1 - (1 - p) * (1 - p)
        place(k, x: burst.x, y: burst.y, unit: unit)
        if p < 0.25 {
            k.star(.bloodLight, (0, 0.04), 0.15 + 0.5 * (1 - p / 0.25))
        }
        for index in 0..<18 {
            let angle = hash(burst.seed, index * 3) * 2 * .pi
            let reach = (0.05 + 0.27 * hash(burst.seed, index * 3 + 1)) * (0.35 + 0.65 * grow)
            let own = 0.12 + 0.1 * hash(burst.seed, index * 3 + 2)
            let gone = smooth(0.5 + 0.35 * hash(burst.seed, 70 + index), 1, p)
            let radius = own * (0.5 + 0.7 * grow) * (1 - gone)
            guard radius > 0.004 else { continue }
            let centre: Spot = (cos(angle) * reach * 1.2, sin(angle) * reach * 0.9 + (0.14 + 0.1 * p) * grow)
            k.circle(.bloodDark, centre, radius)
            k.circle(.blood, (centre.x - radius * 0.14, centre.y + radius * 0.14), radius * 0.76)
        }
        for index in 0..<14 {
            let angle = hash(burst.seed, 40 + index) * 2 * .pi
            let speed = 0.5 + 0.7 * hash(burst.seed, 60 + index)
            let drop: Spot = (cos(angle) * speed * p * 0.85,
                              sin(angle) * speed * p * 0.85 + 0.35 * p - 0.9 * p * p)
            let radius = 0.034 * (1 - p * 0.9)
            guard radius > 0.006 else { continue }
            k.circle(index.isMultiple(of: 3) ? .bloodDark : .blood, drop, radius)
        }
        for index in 0..<3 {
            let angle = (CGFloat(index) / 3 + hash(burst.seed, 90 + index) * 0.3) * 2 * .pi
            let at: Spot = (cos(angle) * 0.46 * grow, sin(angle) * 0.4 * grow + 0.18 * grow - 0.45 * p * p)
            let turn = p * 6 + CGFloat(index)
            let size = 0.085 * (1 - smooth(0.6, 1, p))
            guard size > 0.01 else { continue }
            k.polygon(.skin, [(at.x + cos(turn) * size, at.y + sin(turn) * size),
                              (at.x + cos(turn + 2.2) * size, at.y + sin(turn + 2.2) * size),
                              (at.x + cos(turn + 4.1) * size, at.y + sin(turn + 4.1) * size)])
        }
    }

    /// The heap a skeleton falls into: it comes apart in the parts it is
    /// made of, each falling from where it stood to where it lies, turning as
    /// it goes, the skull last, bouncing, and then the heap sinks into the
    /// ground. At the start it is the skeleton, so nothing jumps when it falls.
    static func bones(_ k: Canvas, _ pile: Halloween.Bones, unit: CGFloat, ground: CGFloat) {
        let p = Halloween.bonesProgress(pile)
        let sink = smooth(0.62, 1, p) * 0.26
        place(k, x: pile.x, y: ground + sink * unit, unit: unit, mirror: pile.facing)
        func fall(_ delay: CGFloat) -> CGFloat {
            let raw = min(1, max(0, (p - delay) / 0.22))
            return raw * raw
        }
        func drop(_ delay: CGFloat, pivot: Spot, lands: Spot, turn: CGFloat, _ draw: () -> Void) {
            let t = fall(delay)
            inset(k, at: (mix(pivot.x, lands.x, t), mix(pivot.y, lands.y, t)), turn: turn * t,
                  pivot: pivot, draw)
        }
        drop(0.00, pivot: (0.065, 0.23), lands: (0.2, 0.05), turn: -1.45) { legBones(k, side: 1) }
        drop(0.00, pivot: (-0.065, 0.23), lands: (-0.2, 0.045), turn: 1.5) { legBones(k, side: -1) }
        drop(0.02, pivot: (0, 0.415), lands: (0.02, 0.04), turn: 0.2) { pelvisBone(k) }
        drop(0.04, pivot: (0, 0.55), lands: (-0.08, 0.1), turn: 1.05) { ribcage(k) }
        drop(0.06, pivot: (-0.17, 0.52), lands: (-0.34, 0.04), turn: 1.45) {
            armBones(k, waving: false, wave: 0)
        }
        drop(0.06, pivot: (0.23, 0.64), lands: (0.34, 0.07), turn: -1.2) {
            armBones(k, waving: true, wave: 0)
        }
        let head = fall(0.08)
        let landed = max(0, p - 0.3)
        let hop: CGFloat = landed > 0 ? 0.05 * abs(sin(landed * 22)) * exp(-landed * 14) : 0
        inset(k, at: (mix(0, 0.12, head), mix(0.825, 0.13, head) + hop), turn: 0.65 * head) {
            skull(k, open: mix(0, 0.035, head))
        }
    }
}

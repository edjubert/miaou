import CoreGraphics
import QuartzCore

/// The Halloween night: zombies and skeletons climbing out of the ground along
/// the bottom edge, bats crossing the screen, and what a touch leaves behind. A
/// pure model like `Beach`: `HalloweenLayers` draws it, `SnowField` carries it.
struct Halloween {
    /// The cat's height without its decoration: everything here is sized on it.
    let petHeight: CGFloat

    enum Kind {
        case zombie
        case skeleton
    }

    /// Something coming out of the ground. The hand shows first, then the body.
    struct Grave {
        var kind: Kind
        var x: CGFloat
        var age: CGFloat = 0
        /// Which way a zombie shuffles once it is out.
        var facing: CGFloat = 1
    }

    /// A tombstone: it comes up where the grave opened and stays there, long
    /// after whatever climbed out of it is gone.
    struct Stone {
        var x: CGFloat
        /// How far it leans, in radians.
        var tilt: CGFloat
        var age: CGFloat = 0
    }

    struct Bat {
        var x: CGFloat
        var y: CGFloat
        var speed: CGFloat
        var flap: CGFloat
        var phase: CGFloat
    }

    /// A witch on her broom, crossing the sky.
    struct Witch {
        var x: CGFloat
        var y: CGFloat
        var speed: CGFloat
        var phase: CGFloat
    }

    /// A spider on its thread: down, hanging for a moment, then back up.
    struct Spider {
        enum State {
            case down
            case hanging
            case up
        }

        var x: CGFloat
        /// Where it stops, from the top of the screen.
        var depth: CGFloat
        var y: CGFloat = -10
        var state: State = .down
        var waited: CGFloat = 0
        /// How long it hangs before it climbs back.
        var wait: CGFloat = 1.5
    }

    /// A zombie that burst on contact, in a cloud of red.
    struct Burst {
        var x: CGFloat
        var y: CGFloat
        var age: CGFloat = 0
        var seed: Int
    }

    /// What is left of a skeleton: a heap of bones that fades away.
    struct Bones {
        var x: CGFloat
        var age: CGFloat = 0
        var seed: Int
    }

    private(set) var graves: [Grave] = []
    private(set) var bats: [Bat] = []
    /// Tombstones still standing, oldest first.
    private(set) var stones: [Stone] = []
    private(set) var witches: [Witch] = []
    private(set) var spiders: [Spider] = []
    private(set) var bursts: [Burst] = []
    private(set) var bones: [Bones] = []
    /// Moves on every grave that appears or goes, so a view could redraw them
    /// only when something happened.
    private(set) var version = 0

    private var clock: CGFloat = 0
    private var due: CGFloat = Halloween.firstGrave
    private var batClock: CGFloat = 0
    private var batDue: CGFloat = 1
    private var witchClock: CGFloat = 0
    private var witchDue: CGFloat = 6
    private var spiderClock: CGFloat = 0
    private var spiderDue: CGFloat = 3

    init(petHeight: CGFloat) {
        self.petHeight = petHeight
    }

    /// A night already holding these graves: the tests pin the touch without
    /// waiting for the spawn clock.
    init(petHeight: CGFloat, graves: [Grave]) {
        self.petHeight = petHeight
        self.graves = graves
    }

    /// Seconds between two graves, and the wait before the first of a night.
    static let interval: ClosedRange<CGFloat> = 5...11
    static let firstGrave: CGFloat = 2
    /// Graves a screen holds, and how many a busy step adds.
    static let cap = 5
    static let busyCap = 7
    /// A tombstone comes up first, then a hand for a zombie, then the body.
    static let stoneTime: CGFloat = 0.5
    /// Tombstones a screen keeps: they stay, so the oldest make room.
    static let stoneCap = 8
    static let handTime: CGFloat = 0.7
    static let bodyTime: CGFloat = 2.4
    static let walkSpeed: CGFloat = 12
    static let burstLife: CGFloat = 0.75
    static let bonesLife: CGFloat = 1.8
    /// Bats come in on their own clock and cross the screen.
    static let batInterval: ClosedRange<CGFloat> = 2.5...6
    static let batCap = 4
    static let batSpeed: ClosedRange<CGFloat> = 50...90
    /// Witches cross the sky on their own clock, slower and higher than the
    /// bats.
    static let witchInterval: ClosedRange<CGFloat> = 9...18
    static let witchCap = 2
    static let witchSpeed: ClosedRange<CGFloat> = 26...46
    /// Spiders come down from the top, hang at their own depth, and climb back.
    static let spiderInterval: ClosedRange<CGFloat> = 4...9
    static let spiderCap = 3
    static let spiderSpeed: ClosedRange<CGFloat> = 22...38
    static let spiderDepth: ClosedRange<CGFloat> = 90...320
    static let spiderWait: ClosedRange<CGFloat> = 1...2.6
    /// Share of the creature's height a touch reaches on each side.
    static let touchReach: CGFloat = 0.4

    /// Height of a zombie or a skeleton, in points.
    var height: CGFloat { max(16, petHeight * 0.5) }

    mutating func advance<R: RandomNumberGenerator>(by elapsed: CGFloat, size: CGSize,
                                                    intensity: SnowIntensity,
                                                    obstacles: [CGRect],
                                                    using random: inout R) {
        let dt = min(max(elapsed, 0), 0.05)
        guard size.width > 0, size.height > 0 else { return }
        for index in stones.indices { stones[index].age += dt }
        if stones.count > Self.stoneCap {
            stones.removeFirst(stones.count - Self.stoneCap)
        }
        for index in bursts.indices { bursts[index].age += dt }
        bursts.removeAll { $0.age >= Self.burstLife }
        for index in bones.indices { bones[index].age += dt }
        bones.removeAll { $0.age >= Self.bonesLife }
        for index in graves.indices { graves[index].age += dt }
        // A zombie shuffles once it is out of the ground.
        for index in graves.indices where graves[index].kind == .zombie {
            guard graves[index].age >= Self.bodyTime else { continue }
            graves[index].x += Self.walkSpeed * graves[index].facing * dt
            let margin = height / 2
            if graves[index].x < margin || graves[index].x > size.width - margin {
                graves[index].facing *= -1
                graves[index].x = min(max(margin, graves[index].x), size.width - margin)
            }
        }
        // The cat or the pointer: a zombie bursts, a skeleton comes apart.
        var survivors: [Grave] = []
        survivors.reserveCapacity(graves.count)
        for grave in graves {
            guard grave.age >= Self.bodyTime, touched(grave, size: size, obstacles: obstacles)
            else {
                survivors.append(grave)
                continue
            }
            switch grave.kind {
            case .zombie:
                bursts.append(Burst(x: grave.x, y: size.height - height / 2,
                                    seed: Int.random(in: 0..<1_000, using: &random)))
            case .skeleton:
                bones.append(Bones(x: grave.x, seed: Int.random(in: 0..<1_000, using: &random)))
            }
            version += 1
        }
        graves = survivors
        // A new grave on its own clock.
        clock += dt
        let cap = intensity.profile.density > 1.5 ? Self.busyCap : Self.cap
        if clock >= due, graves.count < cap {
            clock = 0
            due = .random(in: Self.interval, using: &random)
            let margin = height / 2
            let kind: Kind = Bool.random(using: &random) ? .zombie : .skeleton
            let x: CGFloat = .random(in: margin...(size.width - margin), using: &random)
            graves.append(Grave(kind: kind, x: x,
                                facing: Bool.random(using: &random) ? 1 : -1))
            stones.append(Stone(x: x, tilt: .random(in: -0.26...0.26, using: &random)))
            version += 1
        }
        // Bats.
        batClock += dt
        if batClock >= batDue, bats.count < Self.batCap {
            batClock = 0
            batDue = .random(in: Self.batInterval, using: &random)
            let fromLeft = Bool.random(using: &random)
            bats.append(Bat(x: fromLeft ? -24 : size.width + 24,
                            y: .random(in: size.height * 0.3...size.height * 0.9, using: &random),
                            speed: (fromLeft ? 1 : -1) * .random(in: Self.batSpeed, using: &random),
                            flap: 0,
                            phase: .random(in: 0...(2 * .pi), using: &random)))
        }
        for index in bats.indices {
            bats[index].x += bats[index].speed * dt
            bats[index].flap += dt * 9
        }
        bats.removeAll { $0.x < -60 || $0.x > size.width + 60 }
        // Witches.
        witchClock += dt
        if witchClock >= witchDue, witches.count < Self.witchCap {
            witchClock = 0
            witchDue = .random(in: Self.witchInterval, using: &random)
            let fromLeft = Bool.random(using: &random)
            witches.append(Witch(x: fromLeft ? -48 : size.width + 48,
                                 y: .random(in: size.height * 0.45...size.height * 0.85,
                                            using: &random),
                                 speed: (fromLeft ? 1 : -1) * .random(in: Self.witchSpeed,
                                                                     using: &random),
                                 phase: .random(in: 0...(2 * .pi), using: &random)))
        }
        for index in witches.indices {
            witches[index].x += witches[index].speed * dt
            witches[index].phase += dt * 2
        }
        witches.removeAll { $0.x < -90 || $0.x > size.width + 90 }
        // Spiders.
        spiderClock += dt
        if spiderClock >= spiderDue, spiders.count < Self.spiderCap {
            spiderClock = 0
            spiderDue = .random(in: Self.spiderInterval, using: &random)
            let deepest = max(Self.spiderDepth.lowerBound + 20, size.height * 0.5)
            spiders.append(Spider(x: .random(in: 40...max(60, size.width - 40), using: &random),
                                  depth: .random(in: Self.spiderDepth.lowerBound...deepest,
                                                 using: &random),
                                  wait: .random(in: Self.spiderWait, using: &random)))
        }
        for index in spiders.indices {
            switch spiders[index].state {
            case .down:
                spiders[index].y += Self.spiderSpeed.upperBound * dt
                if spiders[index].y >= spiders[index].depth {
                    spiders[index].y = spiders[index].depth
                    spiders[index].state = .hanging
                }
            case .hanging:
                spiders[index].waited += dt
                if spiders[index].waited >= spiders[index].wait {
                    spiders[index].state = .up
                }
            case .up:
                spiders[index].y -= Self.spiderSpeed.upperBound * dt
            }
        }
        spiders.removeAll { $0.y < -20 }
    }

    /// Whether a footprint or a pointer reaches the creature standing at `x`.
    private func touched(_ grave: Grave, size: CGSize, obstacles: [CGRect]) -> Bool {
        let reach = height * Self.touchReach
        let top = size.height - height
        return obstacles.contains {
            $0.maxY > top && $0.minX <= grave.x + reach && grave.x - reach <= $0.maxX
        }
    }

    /// The desktop changed: nothing of the old one stays.
    mutating func clear() {
        graves.removeAll()
        stones.removeAll()
        bats.removeAll()
        witches.removeAll()
        spiders.removeAll()
        bursts.removeAll()
        bones.removeAll()
        version += 1
    }

    /// 0 while the tombstone is underground, 1 once it stands.
    func stoneOut(_ stone: Stone) -> CGFloat {
        min(1, stone.age / Self.stoneTime)
    }

    /// 0 until the stone is up, 1 once the hand is out. A skeleton has no
    /// hand: only the zombie claws its way out first.
    func handOut(_ grave: Grave) -> CGFloat {
        guard grave.kind == .zombie else { return 0 }
        return min(1, max(0, (grave.age - Self.stoneTime) / Self.handTime))
    }

    /// 0 until what comes before the body is done, 1 once it stands.
    func bodyOut(_ grave: Grave) -> CGFloat {
        let start = Self.stoneTime + (grave.kind == .zombie ? Self.handTime : 0)
        return min(1, max(0, (grave.age - start) / max(Self.bodyTime - start, 0.01)))
    }

    static func burstProgress(_ burst: Burst) -> CGFloat {
        min(1, burst.age / burstLife)
    }

    static func bonesProgress(_ pile: Bones) -> CGFloat {
        min(1, pile.age / bonesLife)
    }
}

/// The drawing of the Halloween night, in vector paths and colours. The model
/// knows where everything is, this knows what it looks like. Every shape is
/// built in a rect whose `maxY` is the ground the thing stands on.
enum HalloweenArt {
    static let earth = CGColor(red: 0.20, green: 0.17, blue: 0.22, alpha: 1)
    static let stone = CGColor(red: 0.32, green: 0.30, blue: 0.36, alpha: 1)
    static let skin = CGColor(red: 0.45, green: 0.66, blue: 0.38, alpha: 1)
    static let rags = CGColor(red: 0.26, green: 0.22, blue: 0.32, alpha: 1)
    static let bone = CGColor(red: 0.94, green: 0.93, blue: 0.86, alpha: 1)
    static let blood = CGColor(red: 0.74, green: 0.11, blue: 0.13, alpha: 1)
    static let wing = CGColor(red: 0.15, green: 0.12, blue: 0.19, alpha: 1)
    static let witchGown = CGColor(red: 0.24, green: 0.15, blue: 0.32, alpha: 1)
    static let spider = CGColor(red: 0.09, green: 0.08, blue: 0.11, alpha: 1)
    static let thread = CGColor(red: 0.96, green: 0.96, blue: 0.98, alpha: 1)
    static let stoneEdge = CGColor(red: 0.13, green: 0.12, blue: 0.16, alpha: 1)
    static let carving = CGColor(red: 0.32, green: 0.31, blue: 0.35, alpha: 1)

    /// The mound the creature comes out of.
    static func mound(x: CGFloat, ground: CGFloat, width: CGFloat) -> CGPath {
        let path = CGMutablePath()
        path.addEllipse(in: CGRect(x: x - width / 2, y: ground - width * 0.26,
                                   width: width, height: width * 0.52))
        path.addRect(CGRect(x: x - width / 2, y: ground - width * 0.02,
                            width: width, height: width * 0.04))
        return path
    }

    /// A tombstone: an arched grey slab on its base, leaning as it likes. The
    /// edge is the same shape, a hair wider, drawn under it.
    static func tombstone(in rect: CGRect, tilt: CGFloat, inset: CGFloat = 0) -> CGPath {
        let slab = rect.insetBy(dx: inset, dy: inset)
        let path = CGMutablePath()
        path.addRoundedRect(in: CGRect(x: slab.minX, y: slab.minY,
                                       width: slab.width, height: slab.height * 0.88),
                            cornerWidth: slab.width * 0.5,
                            cornerHeight: slab.width * 0.5)
        path.addRect(CGRect(x: slab.minX - slab.width * 0.12,
                            y: slab.maxY - slab.height * 0.12,
                            width: slab.width * 1.24, height: slab.height * 0.12))
        return leaned(path, in: rect, tilt: tilt)
    }

    /// RIP, cut into the face of the stone: three letters out of small bars,
    /// dark on the grey.
    static func tombstoneLetters(in rect: CGRect, tilt: CGFloat) -> CGPath {
        let path = CGMutablePath()
        let tall = rect.height * 0.2
        let bar = max(0.9, tall * 0.26)
        let wide = rect.width * 0.14
        let top = rect.minY + rect.height * 0.24
        let gap = rect.width * 0.1
        let left = rect.midX - wide - gap / 2
        // R
        path.addRect(CGRect(x: left, y: top, width: bar, height: tall))
        path.addRect(CGRect(x: left, y: top, width: wide, height: bar))
        path.addRect(CGRect(x: left, y: top + tall * 0.42, width: wide, height: bar))
        path.addRect(CGRect(x: left + wide - bar, y: top, width: bar, height: tall * 0.5))
        path.addRect(CGRect(x: left + wide - bar, y: top + tall * 0.42,
                            width: bar, height: tall * 0.58))
        // I
        path.addRect(CGRect(x: rect.midX - bar / 2, y: top, width: bar, height: tall))
        // P
        let p = rect.midX + wide - bar + gap
        path.addRect(CGRect(x: p, y: top, width: bar, height: tall))
        path.addRect(CGRect(x: p, y: top, width: wide, height: bar))
        path.addRect(CGRect(x: p, y: top + tall * 0.42, width: wide, height: bar))
        path.addRect(CGRect(x: p + wide - bar, y: top, width: bar, height: tall * 0.5))
        return leaned(path, in: rect, tilt: tilt)
    }

    /// Turns a shape around the base of the rect it was drawn in.
    private static func leaned(_ path: CGPath, in rect: CGRect, tilt: CGFloat) -> CGPath {
        guard tilt != 0 else { return path }
        let base = CGPoint(x: rect.midX, y: rect.maxY)
        let turn = CGAffineTransform(translationX: base.x, y: base.y)
            .rotated(by: tilt)
            .translatedBy(x: -base.x, y: -base.y)
        let turned = CGMutablePath()
        turned.addPath(path, transform: turn)
        return turned
    }

    /// A hand on its forearm: the first thing that comes out of the ground.
    static func hand(in rect: CGRect) -> CGPath {
        let path = CGMutablePath()
        let arm = rect.width * 0.5
        path.addRect(CGRect(x: rect.midX - arm / 2, y: rect.midY,
                            width: arm, height: rect.height / 2))
        let palm = rect.width
        path.addRoundedRect(in: CGRect(x: rect.midX - palm / 2, y: rect.minY,
                                       width: palm, height: rect.height / 2),
                            cornerWidth: palm * 0.3, cornerHeight: palm * 0.3)
        for finger in 0..<3 {
            let width = palm * 0.16
            let x = rect.midX - palm * 0.3 + CGFloat(finger) * palm * 0.3
            path.addRect(CGRect(x: x, y: rect.minY - palm * 0.22,
                                width: width, height: palm * 0.3))
        }
        return path
    }

    /// What the zombie wears: the body and the legs.
    static func zombieBody(in rect: CGRect, facing: CGFloat) -> CGPath {
        let path = CGMutablePath()
        let width = rect.width
        let height = rect.height
        let leg = width * 0.22
        for side in 0..<2 {
            let x = rect.midX - width * 0.26 + CGFloat(side) * width * 0.34
            path.addRect(CGRect(x: x, y: rect.maxY - height * 0.36,
                                width: leg, height: height * 0.36))
        }
        path.addRoundedRect(in: CGRect(x: rect.midX - width * 0.34,
                                       y: rect.maxY - height * 0.74,
                                       width: width * 0.68, height: height * 0.4),
                            cornerWidth: width * 0.12, cornerHeight: width * 0.12)
        // The arms: one hangs, the one on the side it faces is out.
        path.addRect(CGRect(x: rect.midX + width * 0.34 * (facing >= 0 ? 1 : -1)
                                - (facing >= 0 ? 0 : width * 0.14),
                            y: rect.maxY - height * 0.9,
                            width: width * 0.14, height: height * 0.34))
        path.addRect(CGRect(x: rect.midX - width * 0.48,
                            y: rect.maxY - height * 0.66,
                            width: width * 0.14, height: height * 0.3))
        return path
    }

    /// What the zombie is: the head and the hands, in rotten skin.
    static func zombieSkin(in rect: CGRect) -> CGPath {
        let path = CGMutablePath()
        let width = rect.width
        let height = rect.height
        let head = width * 0.5
        path.addEllipse(in: CGRect(x: rect.midX - head / 2, y: rect.minY,
                                   width: head, height: head))
        path.addRect(CGRect(x: rect.midX - width * 0.5, y: rect.maxY - height * 0.38,
                            width: width * 0.16, height: width * 0.16))
        path.addRect(CGRect(x: rect.midX + width * 0.34, y: rect.maxY - height * 0.58,
                            width: width * 0.16, height: width * 0.16))
        return path
    }

    /// A skeleton: skull, spine, ribs, and the four limbs in bare bone.
    static func skeleton(in rect: CGRect) -> CGPath {
        let path = CGMutablePath()
        let width = rect.width
        let height = rect.height
        let skull = width * 0.46
        path.addEllipse(in: CGRect(x: rect.midX - skull / 2, y: rect.minY,
                                   width: skull, height: skull * 0.9))
        path.addRect(CGRect(x: rect.midX - width * 0.05, y: rect.minY + skull * 0.8,
                            width: width * 0.1, height: height * 0.44))
        for rib in 0..<3 {
            let y = rect.minY + skull + height * (0.1 + CGFloat(rib) * 0.11)
            path.addRect(CGRect(x: rect.midX - width * 0.28, y: y,
                                width: width * 0.56, height: height * 0.05))
        }
        for side in 0..<2 {
            let x = rect.midX - width * 0.34 + CGFloat(side) * width * 0.58
            path.addRect(CGRect(x: x, y: rect.maxY - height * 0.64,
                                width: width * 0.1, height: height * 0.34))
            path.addRect(CGRect(x: x, y: rect.maxY - height * 0.34,
                                width: width * 0.1, height: height * 0.34))
        }
        return path
    }

    /// A bat: a small body and two wings that beat with `flap`.
    static func bat(in rect: CGRect, flap: CGFloat) -> CGPath {
        let path = CGMutablePath()
        let body = rect.width * 0.26
        path.addEllipse(in: CGRect(x: rect.midX - body / 2, y: rect.midY - body / 2,
                                   width: body, height: body * 1.2))
        let lift = sin(flap) * rect.height * 0.5
        for side in 0..<2 {
            let sign: CGFloat = side == 0 ? -1 : 1
            let wing = CGMutablePath()
            wing.move(to: CGPoint(x: rect.midX, y: rect.midY))
            wing.addQuadCurve(to: CGPoint(x: rect.midX + sign * rect.width * 0.5,
                                          y: rect.midY - lift),
                              control: CGPoint(x: rect.midX + sign * rect.width * 0.34,
                                               y: rect.midY - rect.height * 0.4 - lift * 0.4))
            wing.addQuadCurve(to: CGPoint(x: rect.midX, y: rect.midY + body * 0.5),
                              control: CGPoint(x: rect.midX + sign * rect.width * 0.26,
                                               y: rect.midY + rect.height * 0.2))
            wing.closeSubpath()
            path.addPath(wing)
        }
        return path
    }

    /// A witch on her broom: a hooded shape with a pointed hat, over a slanting
    /// stick with its bristles.
    static func witch(in rect: CGRect) -> CGPath {
        let path = CGMutablePath()
        let width = rect.width
        let height = rect.height
        path.addRect(CGRect(x: rect.minX, y: rect.midY, width: width, height: height * 0.08))
        path.addRect(CGRect(x: rect.minX - width * 0.08, y: rect.midY - height * 0.07,
                            width: width * 0.24, height: height * 0.22))
        path.addRoundedRect(in: CGRect(x: rect.midX - width * 0.18,
                                       y: rect.minY + height * 0.12,
                                       width: width * 0.36, height: height * 0.42),
                            cornerWidth: width * 0.14, cornerHeight: width * 0.14)
        path.addRect(CGRect(x: rect.midX - width * 0.26, y: rect.minY + height * 0.1,
                            width: width * 0.52, height: height * 0.06))
        path.move(to: CGPoint(x: rect.midX - width * 0.14, y: rect.minY + height * 0.12))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.midX + width * 0.14, y: rect.minY + height * 0.12))
        path.closeSubpath()
        return path
    }

    /// The thread a spider hangs from, from the top of the screen down to it.
    static func thread(in rect: CGRect, top: CGFloat) -> CGPath {
        let path = CGMutablePath()
        path.addRect(CGRect(x: rect.midX - 0.6, y: top,
                            width: 1.2, height: max(0, rect.midY - top)))
        return path
    }

    /// A spider: its body and its eight legs.
    static func spider(in rect: CGRect) -> CGPath {
        let path = CGMutablePath()
        let body = rect.width * 0.36
        path.addEllipse(in: CGRect(x: rect.midX - body / 2, y: rect.midY - body / 2,
                                   width: body, height: body * 1.15))
        for leg in 0..<4 {
            let dy = CGFloat(leg) * rect.height * 0.13 - rect.height * 0.2
            for side in 0..<2 {
                let sign: CGFloat = side == 0 ? -1 : 1
                let x = sign < 0 ? rect.midX - body * 0.4 - body * 0.7
                                 : rect.midX + body * 0.4
                path.addRect(CGRect(x: x, y: rect.midY + dy,
                                    width: body * 0.7, height: max(0.8, rect.height * 0.05)))
            }
        }
        return path
    }

    /// The red cloud a zombie goes up in.
    static func burst(in rect: CGRect, progress: CGFloat, seed: Int) -> CGPath {
        let path = CGMutablePath()
        let grow = 0.4 + progress * 0.8
        for puff in 0..<7 {
            let angle = CGFloat((seed &* 37 &+ puff &* 73) % 360) * .pi / 180
            let far = rect.width * (0.16 + CGFloat((seed &* 11 &+ puff &* 29) % 30) / 60)
            let radius = rect.width * (0.14 + CGFloat((seed &* 7 &+ puff &* 17) % 20) / 100) * grow
            let centre = CGPoint(x: rect.midX + cos(angle) * far * grow,
                                 y: rect.midY + sin(angle) * far * grow)
            path.addEllipse(in: CGRect(x: centre.x - radius, y: centre.y - radius,
                                       width: radius * 2, height: radius * 2))
        }
        return path
    }

    /// The heap of bones a skeleton falls into.
    static func bones(in rect: CGRect, progress: CGFloat) -> CGPath {
        let path = CGMutablePath()
        let flat = 0.4 + progress * 0.6
        for stick in 0..<7 {
            let angle = CGFloat((stick &* 53) % 360) * .pi / 180
            let far = rect.width * CGFloat(stick % 3) * 0.16
            let centre = CGPoint(x: rect.midX + cos(angle) * far,
                                 y: rect.maxY - rect.height * 0.06 * flat)
            let length = rect.width * 0.36
            let thickness = rect.height * 0.05
            var turn = CGAffineTransform(translationX: centre.x, y: centre.y)
                .rotated(by: angle)
            let stick = CGRect(x: -length / 2, y: -thickness / 2,
                               width: length, height: thickness).applying(turn)
            path.addRoundedRect(in: stick, cornerWidth: thickness / 2,
                                cornerHeight: thickness / 2)
            turn = .identity
        }
        return path
    }
}

/// The layers the Halloween night is drawn with: one per colour, plus the bats
/// and the fading piles, so a frame is a handful of path builds.
final class HalloweenLayers {
    private let earthLayer = CAShapeLayer()
    private let stoneLayer = CAShapeLayer()
    private let skinLayer = CAShapeLayer()
    private let ragsLayer = CAShapeLayer()
    private let boneLayer = CAShapeLayer()
    private let bloodLayer = CAShapeLayer()
    private let batLayer = CAShapeLayer()
    private let witchLayer = CAShapeLayer()
    private let spiderLayer = CAShapeLayer()
    private let threadLayer = CAShapeLayer()
    private let edgeLayer = CAShapeLayer()
    private let carveLayer = CAShapeLayer()
    private var layers: [CAShapeLayer] {
        [earthLayer, edgeLayer, stoneLayer, carveLayer, skinLayer, ragsLayer, boneLayer,
         bloodLayer, batLayer, witchLayer, threadLayer, spiderLayer]
    }

    func attach(to parent: CALayer?, frame: CGRect) {
        let colours: [(CAShapeLayer, CGColor?)] = [
            (earthLayer, HalloweenArt.earth),
            (stoneLayer, HalloweenArt.stone),
            (skinLayer, HalloweenArt.skin),
            (ragsLayer, HalloweenArt.rags),
            (boneLayer, HalloweenArt.bone),
            (bloodLayer, HalloweenArt.blood),
            (batLayer, HalloweenArt.wing),
            (witchLayer, HalloweenArt.witchGown),
            (threadLayer, HalloweenArt.thread),
            (spiderLayer, HalloweenArt.spider),
            (edgeLayer, HalloweenArt.stoneEdge),
            (carveLayer, HalloweenArt.carving),
        ]
        for (layer, colour) in colours {
            layer.fillColor = colour
            layer.strokeColor = nil
            layer.frame = frame
            parent?.addSublayer(layer)
        }
    }

    func resize(to frame: CGRect) {
        for layer in layers { layer.frame = frame }
    }

    func clear() {
        for layer in layers { layer.path = nil }
    }

    func draw(_ night: Halloween, in size: CGSize) {
        let ground = size.height
        let height = night.height
        let skin = CGMutablePath()
        let rags = CGMutablePath()
        let bone = CGMutablePath()
        let blood = CGMutablePath()
        let bats = CGMutablePath()
        let earth = CGMutablePath()
        let stones = CGMutablePath()
        let edges = CGMutablePath()
        let carvings = CGMutablePath()
        for stone in night.stones {
            let out = night.stoneOut(stone)
            guard out > 0 else { continue }
            let width = height * 0.72 * 0.68
            let rect = CGRect(x: stone.x - width / 2,
                              y: ground - height * 0.46 * out,
                              width: width, height: height * 0.46)
            stones.addPath(HalloweenArt.tombstone(in: rect, tilt: stone.tilt))
            edges.addPath(HalloweenArt.tombstone(in: rect, tilt: stone.tilt, inset: -1.4))
            carvings.addPath(HalloweenArt.tombstoneLetters(in: rect, tilt: stone.tilt))
        }
        let witches = CGMutablePath()
        let spiders = CGMutablePath()
        let threads = CGMutablePath()
        for grave in night.graves {
            let width = height * 0.72
            earth.addPath(HalloweenArt.mound(x: grave.x, ground: ground,
                                             width: width * 1.5))
            let out = night.bodyOut(grave)
            if out <= 0 {
                let hand = night.handOut(grave)
                guard hand > 0 else { continue }
                let rect = CGRect(x: grave.x - width * 0.3,
                                  y: ground - height * 0.5 * hand,
                                  width: width * 0.6, height: height * 0.5 * hand)
                skin.addPath(HalloweenArt.hand(in: rect))
                continue
            }
            let rect = CGRect(x: grave.x - width / 2, y: ground - height * out,
                              width: width, height: height)
            switch grave.kind {
            case .zombie:
                rags.addPath(HalloweenArt.zombieBody(in: rect, facing: grave.facing))
                skin.addPath(HalloweenArt.zombieSkin(in: rect))
            case .skeleton:
                bone.addPath(HalloweenArt.skeleton(in: rect))
            }
        }
        for burst in night.bursts {
            let progress = Halloween.burstProgress(burst)
            let side = height * 0.9
            let rect = CGRect(x: burst.x - side / 2, y: burst.y - side / 2,
                              width: side, height: side)
            blood.addPath(HalloweenArt.burst(in: rect, progress: progress,
                                             seed: burst.seed))
        }
        for pile in night.bones {
            let progress = Halloween.bonesProgress(pile)
            let rect = CGRect(x: pile.x - height * 0.3, y: ground - height * 0.4,
                              width: height * 0.6, height: height * 0.4)
            bone.addPath(HalloweenArt.bones(in: rect, progress: progress))
        }
        for witch in night.witches {
            let width = height * 3.3
            let tall = height * 1.8
            let bob = sin(witch.phase) * height * 0.06
            let rect = CGRect(x: witch.x - width / 2, y: witch.y - tall / 2 + bob,
                              width: width, height: tall)
            witches.addPath(HalloweenArt.witch(in: rect))
        }
        for spider in night.spiders {
            let side = height * 1.5
            let rect = CGRect(x: spider.x - side / 2, y: spider.y - side / 2,
                              width: side, height: side)
            spiders.addPath(HalloweenArt.spider(in: rect))
            threads.addPath(HalloweenArt.thread(in: rect, top: 0))
        }
        for bat in night.bats {
            let span = height * 0.84
            let rect = CGRect(x: bat.x - span / 2, y: bat.y - span / 2,
                              width: span, height: span)
            bats.addPath(HalloweenArt.bat(in: rect, flap: bat.flap + bat.phase))
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        earthLayer.path = earth
        stoneLayer.path = stones
        skinLayer.path = skin
        ragsLayer.path = rags
        boneLayer.path = bone
        bloodLayer.path = blood
        batLayer.path = bats
        witchLayer.path = witches
        spiderLayer.path = spiders
        threadLayer.path = threads
        edgeLayer.path = edges
        carveLayer.path = carvings
        // The clouds and the piles thin out as they go.
        let fade = night.bursts.map { Halloween.burstProgress($0) }.max() ?? 0
        bloodLayer.opacity = Float(1 - fade * 0.8)
        let gone = night.bones.map { Halloween.bonesProgress($0) }.max() ?? 0
        boneLayer.opacity = Float(1 - gone * 0.5)
        CATransaction.commit()
    }
}

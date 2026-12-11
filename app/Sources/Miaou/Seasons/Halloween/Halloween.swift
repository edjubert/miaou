import CoreGraphics
import QuartzCore

/// The Halloween night: zombies and skeletons climbing out of the ground along
/// the bottom edge, bats crossing the screen, and what a touch leaves behind. A
/// pure model like `Beach`: `HalloweenLayers` draws it, `WeatherField` carries it.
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

    /// A pumpkin sitting on the ground: it comes up on its own clock and
    /// stays until the night ends.
    struct Pumpkin {
        var x: CGFloat
        var age: CGFloat = 0
        /// Which face it was carved with.
        var seed: Int = 0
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
    /// Pumpkins on the ground.
    private(set) var pumpkins: [Pumpkin] = []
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
    private var pumpkinClock: CGFloat = 0
    private var pumpkinDue: CGFloat = 5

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
    /// Pumpkins come up on their own clock, a few at a time.
    static let pumpkinInterval: ClosedRange<CGFloat> = 7...14
    static let pumpkinCap = 4
    /// How long one takes to come out of the ground.
    static let pumpkinTime: CGFloat = 0.4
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
        // The cat or the pointer smashes the tombstones it walks through: the
        // stone goes, whatever still climbs out of it stays.
        if !obstacles.isEmpty {
            let stoneHeight = height
            let width = stoneHeight * 0.5
            stones.removeAll { stone in
                obstacles.contains {
                    $0.maxY > size.height - stoneHeight * 0.5
                        && $0.minX <= stone.x + width / 2 + 4
                        && stone.x - width / 2 - 4 <= $0.maxX
                }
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
        // Pumpkins.
        pumpkinClock += dt
        if pumpkinClock >= pumpkinDue, pumpkins.count < Self.pumpkinCap {
            pumpkinClock = 0
            pumpkinDue = .random(in: Self.pumpkinInterval, using: &random)
            let margin = height * 0.4
            pumpkins.append(Pumpkin(x: .random(in: margin...(size.width - margin),
                                                 using: &random),
                                    seed: Int.random(in: 0..<1_000, using: &random)))
        }
        for index in pumpkins.indices { pumpkins[index].age += dt }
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
        pumpkins.removeAll()
        bats.removeAll()
        witches.removeAll()
        spiders.removeAll()
        bursts.removeAll()
        bones.removeAll()
        version += 1
    }

    /// 0 while the pumpkin is underground, 1 once it lies on the ground.
    func pumpkinOut(_ pumpkin: Pumpkin) -> CGFloat {
        min(1, pumpkin.age / Self.pumpkinTime)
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
    static let stone = CGColor(red: 0.52, green: 0.51, blue: 0.56, alpha: 1)
    static let stoneEdge = CGColor(red: 0.14, green: 0.13, blue: 0.17, alpha: 1)
    static let carving = CGColor(red: 0.34, green: 0.33, blue: 0.38, alpha: 1)
    static let skin = CGColor(red: 0.48, green: 0.68, blue: 0.40, alpha: 1)
    static let rags = CGColor(red: 0.24, green: 0.21, blue: 0.30, alpha: 1)
    static let bone = CGColor(red: 0.94, green: 0.93, blue: 0.86, alpha: 1)
    static let blood = CGColor(red: 0.74, green: 0.11, blue: 0.13, alpha: 1)
    static let wing = CGColor(red: 0.16, green: 0.13, blue: 0.20, alpha: 1)
    static let witchGown = CGColor(red: 0.26, green: 0.17, blue: 0.36, alpha: 1)
    static let spider = CGColor(red: 0.10, green: 0.09, blue: 0.12, alpha: 1)
    static let thread = CGColor(red: 0.96, green: 0.96, blue: 0.98, alpha: 1)
    static let pumpkin = CGColor(red: 0.95, green: 0.55, blue: 0.08, alpha: 1)
    static let ridge = CGColor(red: 0.76, green: 0.40, blue: 0.05, alpha: 1)
    static let glow = CGColor(red: 1.00, green: 0.84, blue: 0.30, alpha: 1)
    /// Eyes, mouths, outlines: the darkest thing on the night.
    static let dark = CGColor(red: 0.05, green: 0.05, blue: 0.06, alpha: 1)

    /// Turns a shape around the base of the rect it was drawn in, so a leaning
    /// tombstone pivots where it meets the ground.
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

    /// A tombstone: an arched grey slab on its base. The edge is the same shape,
    /// a hair wider, drawn under it.
    static func tombstone(in rect: CGRect, tilt: CGFloat, inset: CGFloat = 0) -> CGPath {
        let slab = rect.insetBy(dx: inset, dy: inset)
        let path = CGMutablePath()
        path.addRoundedRect(in: CGRect(x: slab.minX, y: slab.minY,
                                       width: slab.width, height: slab.height * 0.88),
                            cornerWidth: slab.width * 0.5,
                            cornerHeight: slab.width * 0.5)
        path.addRect(CGRect(x: slab.minX - slab.width * 0.1,
                            y: slab.maxY - slab.height * 0.1,
                            width: slab.width * 1.2, height: slab.height * 0.1))
        return leaned(path, in: rect, tilt: tilt)
    }

    /// RIP, cut into the face of the stone.
    static func tombstoneLetters(in rect: CGRect, tilt: CGFloat) -> CGPath {
        let path = CGMutablePath()
        let tall = rect.height * 0.2
        let bar = max(0.9, tall * 0.26)
        let wide = rect.width * 0.14
        let top = rect.minY + rect.height * 0.24
        let gap = rect.width * 0.12
        let left = rect.midX - wide - gap / 2
        func letter(_ x: CGFloat, _ closed: Bool) {
            path.addRoundedRect(in: CGRect(x: x, y: top, width: bar, height: tall),
                                cornerWidth: bar / 2, cornerHeight: bar / 2)
            path.addRoundedRect(in: CGRect(x: x, y: top, width: wide, height: bar),
                                cornerWidth: bar / 2, cornerHeight: bar / 2)
            path.addRoundedRect(in: CGRect(x: x, y: top + tall * 0.42, width: wide, height: bar),
                                cornerWidth: bar / 2, cornerHeight: bar / 2)
            if closed {
                path.addRoundedRect(in: CGRect(x: x + wide - bar, y: top, width: bar,
                                               height: tall * 0.52),
                                    cornerWidth: bar / 2, cornerHeight: bar / 2)
            }
        }
        letter(left, true)                                   // R
        path.addRoundedRect(in: CGRect(x: rect.midX - bar / 2, y: top,
                                       width: bar, height: tall),
                            cornerWidth: bar / 2, cornerHeight: bar / 2)   // I
        letter(rect.midX + gap / 2, true)                    // P
        return leaned(path, in: rect, tilt: tilt)
    }

    /// A hand on its forearm: the first thing that comes out of the ground.
    static func hand(in rect: CGRect) -> CGPath {
        let path = CGMutablePath()
        let arm = rect.width * 0.42
        path.addRoundedRect(in: CGRect(x: rect.midX - arm / 2, y: rect.midY,
                                       width: arm, height: rect.height * 0.55),
                            cornerWidth: arm / 2, cornerHeight: arm / 2)
        let palm = rect.width * 0.9
        path.addRoundedRect(in: CGRect(x: rect.midX - palm / 2, y: rect.minY,
                                       width: palm, height: rect.height * 0.5),
                            cornerWidth: palm * 0.35, cornerHeight: palm * 0.35)
        for finger in 0..<3 {
            let width = palm * 0.16
            let x = rect.midX - palm * 0.3 + CGFloat(finger) * palm * 0.32
            path.addRoundedRect(in: CGRect(x: x, y: rect.minY - palm * 0.2,
                                            width: width, height: palm * 0.32),
                                cornerWidth: width / 2, cornerHeight: width / 2)
        }
        return path
    }

    /// What the zombie wears: the body and the legs, in rags.
    static func zombieBody(in rect: CGRect) -> CGPath {
        let path = CGMutablePath()
        let width = rect.width
        let height = rect.height
        let leg = width * 0.2
        for side in 0..<2 {
            let x = rect.midX - width * 0.27 + CGFloat(side) * width * 0.36
            path.addRoundedRect(in: CGRect(x: x, y: rect.maxY - height * 0.36,
                                            width: leg, height: height * 0.36),
                                cornerWidth: leg * 0.4, cornerHeight: leg * 0.4)
        }
        path.addRoundedRect(in: CGRect(x: rect.midX - width * 0.32,
                                       y: rect.maxY - height * 0.76,
                                       width: width * 0.64, height: height * 0.42),
                            cornerWidth: width * 0.16, cornerHeight: width * 0.16)
        return path
    }

    /// What the zombie is: the head and the arms, in rotten skin. One arm is
    /// raised, the way one climbs out of a grave.
    static func zombieSkin(in rect: CGRect, facing: CGFloat) -> CGPath {
        let path = CGMutablePath()
        let width = rect.width
        let height = rect.height
        let head = width * 0.48
        path.addEllipse(in: CGRect(x: rect.midX - head / 2, y: rect.minY,
                                   width: head, height: head * 0.92))
        let arm = width * 0.13
        let raisedX = rect.midX + width * 0.3 * (facing >= 0 ? 1 : -1)
            - (facing >= 0 ? 0 : arm)
        path.addRoundedRect(in: CGRect(x: raisedX, y: rect.maxY - height * 0.95,
                                       width: arm, height: height * 0.4),
                            cornerWidth: arm / 2, cornerHeight: arm / 2)
        path.addRoundedRect(in: CGRect(x: rect.midX - width * 0.45,
                                       y: rect.maxY - height * 0.7,
                                       width: arm, height: height * 0.32),
                            cornerWidth: arm / 2, cornerHeight: arm / 2)
        return path
    }

    /// The zombie's face: two hollow eyes and a slack mouth.
    static func zombieFace(in rect: CGRect) -> CGPath {
        let path = CGMutablePath()
        let width = rect.width
        let head = width * 0.48
        let eye = head * 0.14
        for side in 0..<2 {
            let x = rect.midX - head * 0.2 + CGFloat(side) * head * 0.4
            path.addEllipse(in: CGRect(x: x - eye / 2, y: rect.minY + head * 0.3,
                                       width: eye, height: eye * 1.3))
        }
        path.addRoundedRect(in: CGRect(x: rect.midX - head * 0.14,
                                       y: rect.minY + head * 0.62,
                                       width: head * 0.28, height: head * 0.07),
                            cornerWidth: head * 0.035, cornerHeight: head * 0.035)
        return path
    }

    /// A skeleton: skull, spine and ribs in bone.
    static func skeleton(in rect: CGRect) -> CGPath {
        let path = CGMutablePath()
        let width = rect.width
        let height = rect.height
        let skull = width * 0.44
        path.addEllipse(in: CGRect(x: rect.midX - skull / 2, y: rect.minY,
                                   width: skull, height: skull * 0.9))
        path.addRoundedRect(in: CGRect(x: rect.midX - width * 0.04,
                                       y: rect.minY + skull * 0.85,
                                       width: width * 0.08, height: height * 0.4),
                            cornerWidth: width * 0.04, cornerHeight: width * 0.04)
        for rib in 0..<3 {
            let ribWidth = width * (0.56 - CGFloat(rib) * 0.1)
            let y = rect.minY + skull * 0.95 + CGFloat(rib) * height * 0.11
            path.addRoundedRect(in: CGRect(x: rect.midX - ribWidth / 2, y: y,
                                           width: ribWidth, height: height * 0.05),
                                cornerWidth: height * 0.025, cornerHeight: height * 0.025)
        }
        return path
    }

    /// The skeleton's face: two hollow eyes and the jaw line.
    static func skeletonFace(in rect: CGRect) -> CGPath {
        let path = CGMutablePath()
        let skull = rect.width * 0.44
        let eye = skull * 0.18
        for side in 0..<2 {
            let x = rect.midX - skull * 0.22 + CGFloat(side) * skull * 0.44
            path.addEllipse(in: CGRect(x: x - eye / 2, y: rect.minY + skull * 0.3,
                                       width: eye, height: eye * 1.2))
        }
        path.addRoundedRect(in: CGRect(x: rect.midX - skull * 0.16,
                                       y: rect.minY + skull * 0.72,
                                       width: skull * 0.32, height: skull * 0.1),
                            cornerWidth: skull * 0.05, cornerHeight: skull * 0.05)
        return path
    }

    /// The skeleton's limbs, in bare bone: drawn as lines, not as blocks.
    static func skeletonLimbs(in rect: CGRect) -> CGPath {
        let path = CGMutablePath()
        let width = rect.width
        let height = rect.height
        for side in 0..<2 {
            let sign: CGFloat = side == 0 ? -1 : 1
            let shoulder = CGPoint(x: rect.midX + sign * width * 0.3,
                                    y: rect.minY + height * 0.42)
            let hand = CGPoint(x: rect.midX + sign * width * 0.46,
                               y: rect.minY + height * 0.72)
            path.move(to: shoulder)
            path.addLine(to: hand)
            let hip = CGPoint(x: rect.midX + sign * width * 0.12,
                              y: rect.maxY - height * 0.42)
            let foot = CGPoint(x: rect.midX + sign * width * 0.2,
                               y: rect.maxY)
            path.move(to: hip)
            path.addLine(to: foot)
        }
        return path
    }

    /// A bat: a small body with ears and two scalloped wings that beat.
    static func bat(in rect: CGRect, flap: CGFloat) -> CGPath {
        let path = CGMutablePath()
        let body = rect.width * 0.24
        path.addEllipse(in: CGRect(x: rect.midX - body / 2, y: rect.midY - body * 0.6,
                                   width: body, height: body * 1.2))
        for side in 0..<2 {
            let sign: CGFloat = side == 0 ? -1 : 1
            let ear = CGMutablePath()
            ear.move(to: CGPoint(x: rect.midX + sign * body * 0.2, y: rect.midY - body * 0.5))
            ear.addLine(to: CGPoint(x: rect.midX + sign * body * 0.45, y: rect.midY - body))
            ear.addLine(to: CGPoint(x: rect.midX + sign * body * 0.5, y: rect.midY - body * 0.4))
            ear.closeSubpath()
            path.addPath(ear)
        }
        let lift = sin(flap) * rect.height * 0.55
        for side in 0..<2 {
            let sign: CGFloat = side == 0 ? -1 : 1
            let wing = CGMutablePath()
            wing.move(to: CGPoint(x: rect.midX + sign * body * 0.3, y: rect.midY))
            wing.addQuadCurve(to: CGPoint(x: rect.midX + sign * rect.width * 0.5,
                                          y: rect.midY - rect.height * 0.4 - lift),
                              control: CGPoint(x: rect.midX + sign * rect.width * 0.32,
                                               y: rect.midY - rect.height * 0.45 - lift * 0.5))
            // The scalloped lower edge of the wing.
            for scallop in 0..<2 {
                let x = rect.midX + sign * rect.width * (0.5 - CGFloat(scallop) * 0.2)
                wing.addQuadCurve(to: CGPoint(x: rect.midX + sign * rect.width * (0.3 - CGFloat(scallop) * 0.2),
                                              y: rect.midY + rect.height * 0.12),
                                  control: CGPoint(x: x - sign * rect.width * 0.06,
                                                   y: rect.midY - rect.height * 0.1))
            }
            wing.addQuadCurve(to: CGPoint(x: rect.midX + sign * body * 0.3,
                                          y: rect.midY + body * 0.5),
                              control: CGPoint(x: rect.midX + sign * rect.width * 0.12,
                                               y: rect.midY + rect.height * 0.2))
            wing.closeSubpath()
            path.addPath(wing)
        }
        return path
    }

    /// A witch on her broom: a pointed hat over a hooded cloak, the stick slanting
    /// under her, bristles at its end.
    static func witch(in rect: CGRect) -> CGPath {
        let path = CGMutablePath()
        let width = rect.width
        let height = rect.height
        // The cloak: a rounded triangle, wide at the hem.
        path.move(to: CGPoint(x: rect.midX, y: rect.minY + height * 0.18))
        path.addQuadCurve(to: CGPoint(x: rect.midX - width * 0.3, y: rect.minY + height * 0.55),
                          control: CGPoint(x: rect.midX - width * 0.12, y: rect.minY + height * 0.3))
        path.addLine(to: CGPoint(x: rect.midX - width * 0.26, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.midX + width * 0.26, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.midX + width * 0.3, y: rect.minY + height * 0.55))
        path.addQuadCurve(to: CGPoint(x: rect.midX, y: rect.minY + height * 0.18),
                          control: CGPoint(x: rect.midX + width * 0.12, y: rect.minY + height * 0.3))
        path.closeSubpath()
        return path
    }

    /// The witch's hat and the broom: hat in the dark, stick as a line.
    static func witchHead(in rect: CGRect) -> CGPath {
        let path = CGMutablePath()
        let width = rect.width
        let height = rect.height
        path.addEllipse(in: CGRect(x: rect.midX - width * 0.3, y: rect.minY + height * 0.14,
                                   width: width * 0.6, height: height * 0.07))
        path.move(to: CGPoint(x: rect.midX - width * 0.13, y: rect.minY + height * 0.18))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.midX + width * 0.13, y: rect.minY + height * 0.18))
        path.closeSubpath()
        return path
    }

    /// The broom under the witch, as a line from her hands to the bristles.
    static func broom(in rect: CGRect) -> CGPath {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: rect.midX - rect.width * 0.1, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.minX - rect.width * 0.1, y: rect.midY + rect.height * 0.06))
        path.move(to: CGPoint(x: rect.minX - rect.width * 0.1, y: rect.midY + rect.height * 0.06))
        path.addLine(to: CGPoint(x: rect.minX - rect.width * 0.22, y: rect.midY + rect.height * 0.16))
        path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.02, y: rect.midY + rect.height * 0.16))
        path.closeSubpath()
        return path
    }

    /// The thread a spider hangs from, from the top of the screen down to it.
    static func thread(in rect: CGRect, top: CGFloat) -> CGPath {
        let path = CGMutablePath()
        path.addRect(CGRect(x: rect.midX - 0.25, y: top,
                            width: 0.5, height: max(0, rect.midY - top)))
        return path
    }

    /// A spider: a round abdomen and a small head.
    static func spider(in rect: CGRect) -> CGPath {
        let path = CGMutablePath()
        let body = rect.width * 0.42
        path.addEllipse(in: CGRect(x: rect.midX - body / 2, y: rect.midY - body * 0.1,
                                   width: body, height: body * 1.15))
        let head = rect.width * 0.2
        path.addEllipse(in: CGRect(x: rect.midX - head / 2, y: rect.midY - head * 0.9,
                                   width: head, height: head))
        return path
    }

    /// The spider's eight legs, as lines out of the body and bent down.
    static func spiderLegs(in rect: CGRect) -> CGPath {
        let path = CGMutablePath()
        let body = rect.width * 0.42
        for side in 0..<2 {
            let sign: CGFloat = side == 0 ? -1 : 1
            for leg in 0..<4 {
                let y = rect.midY - body * 0.3 + CGFloat(leg) * body * 0.28
                path.move(to: CGPoint(x: rect.midX + sign * body * 0.3, y: y))
                path.addLine(to: CGPoint(x: rect.midX + sign * rect.width * 0.42, y: y + rect.height * 0.12))
                path.addLine(to: CGPoint(x: rect.midX + sign * rect.width * 0.5, y: y + rect.height * 0.3))
            }
        }
        return path
    }

    /// A pumpkin: a round orange body with ridges and a stem.
    static func pumpkinBody(in rect: CGRect) -> CGPath {
        let path = CGMutablePath()
        path.addEllipse(in: rect)
        return path
    }

    /// The ridges of the pumpkin and its stem, a shade darker.
    static func pumpkinRidges(in rect: CGRect) -> CGPath {
        let path = CGMutablePath()
        for ridge in 0..<3 {
            let inset = rect.width * (0.22 + CGFloat(ridge) * 0.2)
            path.addEllipse(in: rect.insetBy(dx: inset, dy: 0))
        }
        path.addRoundedRect(in: CGRect(x: rect.midX - rect.width * 0.05,
                                        y: rect.minY - rect.height * 0.08,
                                        width: rect.width * 0.1,
                                        height: rect.height * 0.12),
                            cornerWidth: rect.width * 0.04, cornerHeight: rect.width * 0.04)
        return path
    }

    /// The face carved into the pumpkin: two triangle eyes, a nose, and a jagged
    /// mouth. Drawn in the glow first, then in the dark a hair smaller, so the
    /// cuts shine around their edge.
    static func pumpkinFace(in rect: CGRect, seed: Int, inset: CGFloat) -> CGPath {
        let face = rect.insetBy(dx: rect.width * inset, dy: rect.height * inset)
        let path = CGMutablePath()
        let eyeY = face.minY + face.height * 0.32
        let eyeW = face.width * 0.16
        let eyeH = face.height * 0.16
        for side in 0..<2 {
            let sign: CGFloat = side == 0 ? -1 : 1
            let centre = CGPoint(x: face.midX + sign * face.width * 0.22, y: eyeY)
            path.move(to: CGPoint(x: centre.x - eyeW, y: centre.y + eyeH))
            path.addLine(to: CGPoint(x: centre.x, y: centre.y - eyeH))
            path.addLine(to: CGPoint(x: centre.x + eyeW, y: centre.y + eyeH))
            path.closeSubpath()
        }
        // The nose.
        path.move(to: CGPoint(x: face.midX - face.width * 0.05,
                              y: face.minY + face.height * 0.5))
        path.addLine(to: CGPoint(x: face.midX, y: face.minY + face.height * 0.58))
        path.addLine(to: CGPoint(x: face.midX + face.width * 0.05,
                                  y: face.minY + face.height * 0.5))
        path.closeSubpath()
        // The mouth: a zigzag, wider on one side as the seed says.
        let teeth = 3 + (seed % 3)
        let mouthY = face.minY + face.height * 0.72
        let mouthW = face.width * (0.34 + CGFloat(seed % 5) * 0.03)
        path.move(to: CGPoint(x: face.midX - mouthW, y: mouthY))
        for tooth in 0...teeth {
            let x = face.midX - mouthW + mouthW * 2 * CGFloat(tooth) / CGFloat(teeth)
            let up = tooth % 2 == 0
            path.addLine(to: CGPoint(x: x, y: mouthY + (up ? -face.height * 0.07
                                                             : face.height * 0.07)))
        }
        path.addLine(to: CGPoint(x: face.midX + mouthW, y: mouthY))
        path.closeSubpath()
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
            let turn = CGAffineTransform(translationX: centre.x, y: centre.y)
                .rotated(by: angle)
            let stickRect = CGRect(x: -length / 2, y: -thickness / 2,
                                   width: length, height: thickness).applying(turn)
            path.addRoundedRect(in: stickRect, cornerWidth: thickness / 2,
                                cornerHeight: thickness / 2)
        }
        return path
    }
}

/// The layers the Halloween night is drawn with: one per colour, plus the bats
/// and the fading piles, so a frame is a handful of path builds.
final class HalloweenLayers {
    private let earthLayer = CAShapeLayer()
    private let edgeLayer = CAShapeLayer()
    private let stoneLayer = CAShapeLayer()
    private let carveLayer = CAShapeLayer()
    private let ragsLayer = CAShapeLayer()
    private let skinLayer = CAShapeLayer()
    private let boneLayer = CAShapeLayer()
    private let darkLayer = CAShapeLayer()
    private let lineLayer = CAShapeLayer()
    private let bloodLayer = CAShapeLayer()
    private let batLayer = CAShapeLayer()
    private let witchLayer = CAShapeLayer()
    private let witchDarkLayer = CAShapeLayer()
    private let broomLayer = CAShapeLayer()
    private let threadLayer = CAShapeLayer()
    private let spiderLayer = CAShapeLayer()
    private let legLayer = CAShapeLayer()
    private let pumpkinLayer = CAShapeLayer()
    private let ridgeLayer = CAShapeLayer()
    private let glowLayer = CAShapeLayer()

    private var fills: [(CAShapeLayer, CGColor)] {
        [(earthLayer, HalloweenArt.earth),
         (edgeLayer, HalloweenArt.stoneEdge),
         (stoneLayer, HalloweenArt.stone),
         (carveLayer, HalloweenArt.carving),
         (ragsLayer, HalloweenArt.rags),
         (skinLayer, HalloweenArt.skin),
         (boneLayer, HalloweenArt.bone),
         (darkLayer, HalloweenArt.dark),
         (bloodLayer, HalloweenArt.blood),
         (batLayer, HalloweenArt.wing),
         (witchLayer, HalloweenArt.witchGown),
         (witchDarkLayer, HalloweenArt.dark),
         (threadLayer, HalloweenArt.thread),
         (spiderLayer, HalloweenArt.spider),
         (pumpkinLayer, HalloweenArt.pumpkin),
         (ridgeLayer, HalloweenArt.ridge),
         (glowLayer, HalloweenArt.glow)]
    }

    private var strokes: [CAShapeLayer] { [lineLayer, broomLayer, legLayer] }

    private var layers: [CAShapeLayer] {
        fills.map(\.0) + strokes
    }

    func attach(to parent: CALayer?, frame: CGRect) {
        for (layer, colour) in fills {
            layer.fillColor = colour
            layer.strokeColor = nil
            layer.frame = frame
            parent?.addSublayer(layer)
        }
        for layer in strokes {
            layer.fillColor = nil
            layer.strokeColor = HalloweenArt.dark
            layer.lineWidth = 1.4
            layer.lineCap = .round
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
        let earth = CGMutablePath()
        let edges = CGMutablePath()
        let stones = CGMutablePath()
        let carvings = CGMutablePath()
        let rags = CGMutablePath()
        let skin = CGMutablePath()
        let bone = CGMutablePath()
        let dark = CGMutablePath()
        let lines = CGMutablePath()
        let blood = CGMutablePath()
        let bats = CGMutablePath()
        let witches = CGMutablePath()
        let witchDark = CGMutablePath()
        let brooms = CGMutablePath()
        let spiders = CGMutablePath()
        let legs = CGMutablePath()
        let threads = CGMutablePath()
        let pumpkins = CGMutablePath()
        let ridges = CGMutablePath()
        let glows = CGMutablePath()

        for stone in night.stones {
            let out = night.stoneOut(stone)
            guard out > 0 else { continue }
            let width = height * 0.5
            let rect = CGRect(x: stone.x - width / 2,
                              y: ground - height * 0.46 * out,
                              width: width, height: height * 0.46)
            stones.addPath(HalloweenArt.tombstone(in: rect, tilt: stone.tilt))
            edges.addPath(HalloweenArt.tombstone(in: rect, tilt: stone.tilt, inset: -1.4))
            carvings.addPath(HalloweenArt.tombstoneLetters(in: rect, tilt: stone.tilt))
        }
        for pumpkin in night.pumpkins {
            let out = night.pumpkinOut(pumpkin)
            guard out > 0 else { continue }
            let radius = height * 0.32 * out
            let rect = CGRect(x: pumpkin.x - radius, y: ground - radius * 2,
                              width: radius * 2, height: radius * 2)
            pumpkins.addPath(HalloweenArt.pumpkinBody(in: rect))
            ridges.addPath(HalloweenArt.pumpkinRidges(in: rect))
            glows.addPath(HalloweenArt.pumpkinFace(in: rect, seed: pumpkin.seed, inset: 0))
            dark.addPath(HalloweenArt.pumpkinFace(in: rect, seed: pumpkin.seed, inset: 0.12))
        }
        for grave in night.graves {
            let width = height * 0.72
            earth.addEllipse(in: CGRect(x: grave.x - width * 0.75, y: ground - width * 0.2,
                                        width: width * 1.5, height: width * 0.4))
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
                rags.addPath(HalloweenArt.zombieBody(in: rect))
                skin.addPath(HalloweenArt.zombieSkin(in: rect, facing: grave.facing))
                dark.addPath(HalloweenArt.zombieFace(in: rect))
            case .skeleton:
                bone.addPath(HalloweenArt.skeleton(in: rect))
                dark.addPath(HalloweenArt.skeletonFace(in: rect))
                lines.addPath(HalloweenArt.skeletonLimbs(in: rect))
            }
        }
        for burst in night.bursts {
            let progress = Halloween.burstProgress(burst)
            let side = height * 0.9
            let rect = CGRect(x: burst.x - side / 2, y: burst.y - side / 2,
                              width: side, height: side)
            blood.addPath(HalloweenArt.burst(in: rect, progress: progress, seed: burst.seed))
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
            witchDark.addPath(HalloweenArt.witchHead(in: rect))
            brooms.addPath(HalloweenArt.broom(in: rect))
        }
        for spider in night.spiders {
            let side = height * 1.5
            let rect = CGRect(x: spider.x - side / 2, y: spider.y - side / 2,
                              width: side, height: side)
            spiders.addPath(HalloweenArt.spider(in: rect))
            legs.addPath(HalloweenArt.spiderLegs(in: rect))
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
        edgeLayer.path = edges
        stoneLayer.path = stones
        carveLayer.path = carvings
        ragsLayer.path = rags
        skinLayer.path = skin
        boneLayer.path = bone
        darkLayer.path = dark
        lineLayer.path = lines
        bloodLayer.path = blood
        batLayer.path = bats
        witchLayer.path = witches
        witchDarkLayer.path = witchDark
        broomLayer.path = brooms
        threadLayer.path = threads
        spiderLayer.path = spiders
        legLayer.path = legs
        pumpkinLayer.path = pumpkins
        ridgeLayer.path = ridges
        glowLayer.path = glows
        // The clouds and the piles thin out as they go.
        let fade = night.bursts.map { Halloween.burstProgress($0) }.max() ?? 0
        bloodLayer.opacity = Float(1 - fade * 0.8)
        let gone = night.bones.map { Halloween.bonesProgress($0) }.max() ?? 0
        boneLayer.opacity = Float(1 - gone * 0.5)
        CATransaction.commit()
    }
}

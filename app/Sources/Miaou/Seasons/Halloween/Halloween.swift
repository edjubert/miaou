import CoreGraphics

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
        /// Which way the skeleton faced, so that it falls the way it stood.
        var facing: CGFloat = 1
    }

    /// What the cat or the pointer leaves of a pumpkin or a tombstone it
    /// smashes: an orange splash, a heap of grey gravel.
    struct Wreck {
        enum Kind {
            case pumpkin
            case stone
        }

        var kind: Kind
        var x: CGFloat
        /// How far the stone leaned, so that it breaks where it stood.
        var tilt: CGFloat = 0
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
    /// Splashes and heaps of gravel, from what has been smashed.
    private(set) var wrecks: [Wreck] = []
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

    /// A night already holding what it is given: the tests pin a touch, and a
    /// preview draws a creature, without waiting for the spawn clock.
    init(petHeight: CGFloat, graves: [Grave] = [], stones: [Stone] = [],
         pumpkins: [Pumpkin] = [], bats: [Bat] = [], witches: [Witch] = [],
         spiders: [Spider] = [], bursts: [Burst] = [], bones: [Bones] = [],
         wrecks: [Wreck] = []) {
        self.petHeight = petHeight
        self.graves = graves
        self.stones = stones
        self.pumpkins = pumpkins
        self.bats = bats
        self.witches = witches
        self.spiders = spiders
        self.bursts = bursts
        self.bones = bones
        self.wrecks = wrecks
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
    /// A pumpkin splashes for a moment; a stone breaks and its gravel lies a while.
    static let splashLife: CGFloat = 0.7
    static let gravelLife: CGFloat = 1.8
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

    /// Height of a zombie or a skeleton, in points: the unit everything on the
    /// night is sized in.
    var height: CGFloat { max(16, petHeight * 0.5) }

    /// A tombstone, in points: a stone is about as tall as the creature that
    /// climbs out beside it, and wide enough to carry its three letters.
    var stoneSize: CGSize { CGSize(width: height * 0.58, height: height * 0.74) }

    /// A pumpkin, in points: the room it takes on the ground, stem included.
    var pumpkinSize: CGSize { CGSize(width: height * 0.74, height: height * 0.7) }

    mutating func advance<R: RandomNumberGenerator>(by elapsed: CGFloat, size: CGSize,
                                                    intensity: EffectStep,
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
        for index in wrecks.indices { wrecks[index].age += dt }
        wrecks.removeAll { $0.age >= Self.wreckLife($0.kind) }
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
        // The cat or the pointer smashes what it walks through on the ground: a
        // tombstone falls into gravel, a pumpkin bursts in a splash. Whatever
        // still climbs out of a grave stays.
        if !obstacles.isEmpty {
            let (stoneBox, pumpkinBox) = (stoneSize, pumpkinSize)
            func reaches(_ x: CGFloat, _ box: CGSize) -> Bool {
                obstacles.contains {
                    $0.maxY > size.height - box.height * 0.7
                        && $0.minX <= x + box.width / 2 + 4 && x - box.width / 2 - 4 <= $0.maxX
                }
            }
            var standingStones: [Stone] = [], standingPumpkins: [Pumpkin] = []
            for stone in stones {
                guard stoneOut(stone) > 0.25, reaches(stone.x, stoneBox) else {
                    standingStones.append(stone)
                    continue
                }
                wrecks.append(Wreck(kind: .stone, x: stone.x, tilt: stone.tilt,
                                    seed: Int.random(in: 0..<1_000, using: &random)))
                version += 1
            }
            for pumpkin in pumpkins {
                guard pumpkinOut(pumpkin) > 0.25, reaches(pumpkin.x, pumpkinBox) else {
                    standingPumpkins.append(pumpkin)
                    continue
                }
                wrecks.append(Wreck(kind: .pumpkin, x: pumpkin.x,
                                    seed: Int.random(in: 0..<1_000, using: &random)))
                version += 1
            }
            (stones, pumpkins) = (standingStones, standingPumpkins)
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
                bones.append(Bones(x: grave.x, seed: Int.random(in: 0..<1_000, using: &random),
                                   facing: grave.facing))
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
            let kind: Kind = Bool.random(using: &random) ? .zombie : .skeleton
            let x = freeSpot(in: size, margin: height / 2, apart: stoneSize.width * 1.1, using: &random)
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
            let x = freeSpot(in: size, margin: height * 0.4, apart: height * 0.8, using: &random)
            pumpkins.append(Pumpkin(x: x, seed: Int.random(in: 0..<1_000, using: &random)))
        }
        for index in pumpkins.indices { pumpkins[index].age += dt }
    }

    /// Where something new may stand: clear of the stones, graves and pumpkins
    /// already on the ground. A few tries at random, then the one that came
    /// the farthest from the rest, so a crowded screen still gets its night.
    private func freeSpot<R: RandomNumberGenerator>(in size: CGSize, margin: CGFloat,
                                                    apart: CGFloat, using random: inout R) -> CGFloat {
        let taken = stones.map(\.x) + graves.map(\.x) + pumpkins.map(\.x)
        let right = max(margin, size.width - margin)
        var best = margin, bestGap: CGFloat = -1
        for _ in 0..<12 {
            let x: CGFloat = .random(in: margin...right, using: &random)
            let gap = taken.map { abs($0 - x) }.min() ?? .infinity
            if gap >= apart { return x }
            if gap > bestGap { (best, bestGap) = (x, gap) }
        }
        return best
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
        wrecks.removeAll()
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

    /// How long a wreck lasts: a splash is quick, gravel lies a while.
    static func wreckLife(_ kind: Wreck.Kind) -> CGFloat {
        kind == .pumpkin ? splashLife : gravelLife
    }

    /// 0 when it is smashed, 1 when it is gone.
    static func wreckProgress(_ wreck: Wreck) -> CGFloat {
        min(1, wreck.age / wreckLife(wreck.kind))
    }
}

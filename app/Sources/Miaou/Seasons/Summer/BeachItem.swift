import CoreGraphics
import Foundation

/// One thing standing on the summer beach: a sandcastle, a parasol, a
/// deckchair, a surfboard, a beach ball, a few seashells or an ice-cream
/// tricycle. Pure data: the beach decides when one appears and when it goes,
/// `BeachArt` draws it.
struct BeachItem: Equatable {
    enum Kind: Int, CaseIterable {
        /// A tower on a hill of sand, with a flag on top: the castle a child
        /// builds when there is not enough sand to build tall.
        case hill
        /// A bucket tower: a crenellated drum, sometimes two stacked.
        case tower
        /// A keep between two towers, joined by low walls.
        case keep
        /// Three terraces, each narrower than the one below.
        case terraces
        /// Three drip spires, the tallest in the middle.
        case spires
        /// A striped beach umbrella, planted a little askew.
        case parasol
        /// A folding deckchair, its striped sling hung from the frame.
        case deckchair
        /// A surfboard planted upright in the sand, leaning a little.
        case surfboard
        /// A beach ball in wedges of colour.
        case ball
        /// A scallop and a cone shell, lying side by side.
        case shells
        /// An ice-cream tricycle: a freezer box on wheels under a striped
        /// canopy, a big two-scoop cone on top.
        case iceCream
        /// A painted beach hut on short skids, the kind that lines the Île
        /// d'Oléron: a gabled roof, a door and a window, a name board over it.
        case hut

        /// The first five kinds are sandcastles, the rest is what the beach
        /// brings along.
        var isCastle: Bool { rawValue <= Kind.spires.rawValue }

        /// A ball rolls off, a parasol, a deckchair and a surfboard take off,
        /// a tricycle drives away, when the cat or the pointer reaches them.
        /// The castles, the shells and the huts fall where they stand.
        var isSentOff: Bool {
            switch self {
            case .ball, .parasol, .deckchair, .surfboard, .iceCream: return true
            default: return false
            }
        }

        /// Width over height: a keep sprawls, a surfboard stands thin.
        var aspect: ClosedRange<CGFloat> {
            switch self {
            case .hill: return 1.1...1.6
            case .tower: return 0.75...1.05
            case .keep: return 1.3...1.9
            case .terraces: return 1.2...1.6
            case .spires: return 0.85...1.2
            case .parasol: return 0.8...1.2
            case .deckchair: return 1.3...1.7
            case .surfboard: return 0.2...0.26
            case .ball: return 1...1
            case .shells: return 1.8...2.6
            case .iceCream: return 1.2...1.4
            // A changing cabin: just wide enough to stand in, and tall.
            case .hut: return 0.55...0.75
            }
        }

        /// Height of the smallest and of the biggest of its kind, as a share
        /// of the cat's height. A castle never passes the cat.
        var size: ClosedRange<CGFloat> {
            switch self {
            case .hill: return 0.3...0.8
            case .tower, .keep, .terraces, .spires: return 0.3...1
            case .parasol: return 0.8...1.4
            case .deckchair: return 0.4...0.65
            case .surfboard: return 0.9...1.5
            case .ball: return 0.22...0.34
            case .shells: return 0.2...0.3
            case .iceCream: return 1.1...1.5
            case .hut: return 0.75...1.15
            }
        }

        /// How often the dice pick it, out of `totalWeight`: castles are the
        /// beach, the rest its company, and the ice-cream tricycle one in eight.
        var weight: Int {
            switch self {
            case .hill, .tower, .keep, .terraces, .spires: return 9
            case .parasol: return 10
            case .shells: return 9
            case .deckchair, .surfboard, .ball: return 8
            case .iceCream: return 12
            case .hut: return 10
            }
        }

        static let totalWeight = allCases.reduce(0) { $0 + $1.weight }

        /// Seconds it takes to come up: sand is piled slowly, a parasol
        /// opens, a ball is put down.
        var buildTime: CGFloat {
            switch self {
            case .parasol, .iceCream: return 0.9
            case .hut: return 1.1
            case .surfboard: return 0.7
            case .deckchair: return 0.5
            case .ball, .shells: return 0.4
            case .hill, .tower, .keep, .terraces, .spires: return 1.4
            }
        }
    }

    /// What a touched item does instead of falling apart where it stands: a
    /// ball rolls off and bursts, a parasol takes off and is swallowed by the
    /// sand where it comes down, a tricycle drives off the screen.
    enum Motion: Equatable {
        /// Rolls `distance` points the way `heading` says, then bursts.
        case roll(heading: CGFloat, distance: CGFloat)
        /// Lifts off, turns twice round, drifts `distance` points and lands.
        case lift(heading: CGFloat, distance: CGFloat)
        /// Drives off at `pace` points a second until it is past the edge.
        case drive(heading: CGFloat, distance: CGFloat, pace: CGFloat)

        /// Seconds a ball spends rolling before it bursts.
        static let rollTime: CGFloat = 0.7
        /// Seconds a parasol spends in the air, its landing included.
        static let liftTime: CGFloat = 1.6
        /// How high a parasol rises, in its own heights.
        static let liftHeight: CGFloat = 1.8
        /// The share of the flight spent in the air: the rest is the landing.
        static let flight = 0.8
        /// Turns a parasol takes before it comes down.
        static let turns: CGFloat = 2

        var duration: CGFloat {
            switch self {
            case .roll: return Self.rollTime
            case .lift: return Self.liftTime
            case let .drive(_, distance, pace): return max(0.1, distance / max(1, pace))
            }
        }

        /// True for the tricycle, which rolls off without slowing down.
        var isDriving: Bool {
            if case .drive = self { return true }
            return false
        }
    }

    /// A plastic toy left on the sand beside a sandcastle.
    struct Toy: Equatable {
        enum Kind: Int, CaseIterable {
            case bucket
            case shovel
        }

        let kind: Kind
        /// Index into `BeachArt.toyColours`.
        let colour: Int
        /// From the castle's centre to the toy's, signed: negative on the left.
        let offset: CGFloat
        let width: CGFloat
        let height: CGFloat
        /// A bucket turned upside down, a shovel leaning the other way.
        let flipped: Bool
    }

    let kind: Kind
    /// Centre of the base, in the view's own x.
    private(set) var x: CGFloat
    let width: CGFloat
    let height: CGFloat
    /// Picks the details nobody asked for: merlons, windows, stripes.
    let seed: Int
    /// Seconds since the item started to come up.
    var age: CGFloat = 0
    /// What it is doing instead of standing still, once the cat or the
    /// pointer has reached it, and how long it has been at it.
    private(set) var motion: Motion?
    var motionAge: CGFloat = 0
    private(set) var toy: Toy?

    /// When a castle's toy is put down beside it, and how long that takes.
    static let toyDelay: CGFloat = 0.8
    static let toyRise: CGFloat = 0.35
    /// Odds that a toy lies beside a sandcastle.
    static let toyChance = 0.35

    /// Age after which nothing about the item moves any more.
    var settleTime: CGFloat {
        toy == nil ? kind.buildTime : max(kind.buildTime, Self.toyDelay + Self.toyRise)
    }

    /// How far up the item has come, from 0 to 1, easing out: it comes up
    /// fast and settles.
    var progress: CGFloat {
        let step = min(1, max(0, age / kind.buildTime))
        return 1 - pow(1 - step, 3)
    }

    /// The same for the toy, which waits for the castle to be well under way.
    var toyProgress: CGFloat {
        let step = min(1, max(0, (age - Self.toyDelay) / Self.toyRise))
        return 1 - pow(1 - step, 2)
    }

    /// Where the toy stands, if there is one.
    var toyX: CGFloat? { toy.map { x + $0.offset } }

    // MARK: On the move

    /// True from the moment the cat or the pointer sends it off until it is
    /// gone.
    var isMoving: Bool { motion != nil }

    /// True once it has finished what it had to do: the beach then forgets it.
    var isGone: Bool { motion.map { motionAge >= $0.duration } ?? false }

    /// Puts the item in motion, unless it is already at it.
    mutating func start(_ motion: Motion) {
        guard self.motion == nil else { return }
        self.motion = motion
        motionAge = 0
    }

    /// Out of the sand fast, then slowing down: the ease of `progress`, kept
    /// for the motions.
    private static func ease(_ step: CGFloat) -> CGFloat { 1 - pow(1 - step, 2) }

    /// How far through its motion the item is, from 0 to 1.
    var motionProgress: CGFloat {
        guard let motion else { return 0 }
        return min(1, max(0, motionAge / motion.duration))
    }

    /// The way it goes, and how far.
    private var run: (heading: CGFloat, distance: CGFloat)? {
        switch motion {
        case let .roll(heading, distance), let .lift(heading, distance),
             let .drive(heading, distance, _):
            return (heading, distance)
        case nil: return nil
        }
    }

    /// Where it is drawn: a ball rolls away from what touched it, a parasol
    /// drifts as it flies, a tricycle drives off.
    var drawnX: CGFloat {
        guard let run, let motion else { return x }
        // A tricycle leaves at a steady pace: it does not brake on its way out.
        let covered = run.distance * (motion.isDriving ? motionProgress
                                                       : Self.ease(motionProgress))
        return x + run.heading * covered
    }

    /// How far above the sand it is drawn: only a parasol takes off.
    var drawnLift: CGFloat {
        guard case .lift = motion else { return 0 }
        let air = min(1, motionProgress / Motion.flight)
        return height * Motion.liftHeight * sin(.pi * air)
    }

    /// How far it is turned round its own middle, clockwise: a ball rolls, a
    /// parasol spins as it flies.
    var drawnSpin: CGFloat {
        guard let run, let motion else { return 0 }
        switch motion {
        case .roll:
            // A ball rolls without slipping: one turn per turn of its rim.
            let travelled = run.distance * Self.ease(motionProgress)
            return run.heading * travelled / max(1, width / 2)
        case .lift:
            return run.heading * 2 * .pi * Motion.turns * Self.ease(motionProgress)
        case .drive:
            return 0
        }
    }

    /// The share of its size it still shows: a ball bursts in the last stretch
    /// of its roll, a parasol is swallowed by the sand as it lands.
    var drawnScale: CGFloat {
        guard let motion else { return 1 }
        switch motion {
        case .roll:
            let burst = max(0, (motionProgress - 0.86) / 0.14)
            return 1 - burst * burst
        case .lift:
            let sink = max(0, (motionProgress - Motion.flight) / (1 - Motion.flight))
            return 1 - sink * sink
        case .drive:
            return 1
        }
    }

    /// The size it is drawn with: a bursting ball shrinks both ways, a parasol
    /// going under the sand only loses its height.
    var drawnWidth: CGFloat {
        if case .roll = motion { return width * drawnScale }
        return width
    }

    var drawnHeight: CGFloat { height * progress * drawnScale }


    /// The way it faces when it has a front, which only the ice-cream tricycle
    /// has: its picture is drawn facing left, and turned round on an odd seed.
    /// A tricycle never backs out of the beach, so this is also the way it
    /// leaves.
    var facing: CGFloat { seed % 2 != 0 ? 1 : -1 }

    /// Everything the item holds on the beach, toy included: the stretch
    /// nobody else may build on and the cat may not cross unharmed.
    var span: ClosedRange<CGFloat> {
        var low = x - width / 2
        var high = x + width / 2
        if let toy, let toyX {
            low = min(low, toyX - toy.width / 2)
            high = max(high, toyX + toy.width / 2)
        }
        return low...high
    }

    func placed(at x: CGFloat) -> BeachItem {
        var item = self
        item.x = x
        return item
    }

    /// An item of random kind and size, not yet placed. Castles come most
    /// often, small ones are the rule, a cat-sized one the exception.
    static func random(petHeight: CGFloat,
                       using random: inout some RandomNumberGenerator) -> BeachItem {
        var roll = Int.random(in: 0..<Kind.totalWeight, using: &random)
        var kind = Kind.tower
        for candidate in Kind.allCases {
            if roll < candidate.weight {
                kind = candidate
                break
            }
            roll -= candidate.weight
        }
        let range = kind.size
        let share = range.lowerBound + (range.upperBound - range.lowerBound)
            * pow(CGFloat.random(in: 0...1, using: &random), 1.2)
        let height = petHeight * share
        let width = height * CGFloat.random(in: kind.aspect, using: &random)
        var item = BeachItem(kind: kind, x: 0, width: width, height: height,
                             seed: Int.random(in: 0..<1_000_000, using: &random))
        if kind.isCastle, Double.random(in: 0..<1, using: &random) < toyChance {
            item.toy = toy(beside: width, petHeight: petHeight, using: &random)
        }
        return item
    }

    /// A bucket or a shovel, set down on one side of a castle `width` wide.
    private static func toy(beside width: CGFloat, petHeight: CGFloat,
                            using random: inout some RandomNumberGenerator) -> Toy {
        let kind = Toy.Kind.allCases.randomElement(using: &random) ?? .bucket
        let height = petHeight * (kind == .bucket
                                  ? CGFloat.random(in: 0.26...0.36, using: &random)
                                  : CGFloat.random(in: 0.38...0.5, using: &random))
        let toyWidth = kind == .bucket ? height : height * 0.5
        let side: CGFloat = Bool.random(using: &random) ? 1 : -1
        return Toy(kind: kind,
                   colour: Int.random(in: 0..<BeachArt.toyColours.count, using: &random),
                   offset: side * (width / 2 + petHeight * 0.05 + toyWidth / 2),
                   width: toyWidth, height: height,
                   flipped: Bool.random(using: &random))
    }
}

/// A crab scuttling across the sand. Unlike the items it moves: the beach
/// walks it sideways, stops it now and then, turns it round, and sends it
/// back under the sand when its time is up.
struct Crab: Equatable {
    /// Centre of the body, along the beach.
    private(set) var x: CGFloat
    /// -1 scuttles to the left, 1 to the right.
    var heading: CGFloat
    /// Seconds left standing still.
    var pause: CGFloat = 0
    /// Seconds since it came out of the sand, and how long it stays out.
    var age: CGFloat = 0
    let life: CGFloat
    /// Distance walked so far, which drives the legs.
    private(set) var gait: CGFloat = 0
    /// Points left to run when the cat or the pointer has startled it.
    private(set) var flee: CGFloat = 0
    /// Width of the body, and pace in points per second.
    let width: CGFloat
    let pace: CGFloat

    static let emergeTime: CGFloat = 0.5
    static let burrowTime: CGFloat = 0.5
    /// How much faster a startled crab runs, and how far it runs before it
    /// dives, in body widths.
    static let panic: CGFloat = 2.6
    static let fleeDistance: CGFloat = 4

    /// A crab is a little wider than it is tall.
    var height: CGFloat { width * 0.62 }

    var span: ClosedRange<CGFloat> { x - width / 2...x + width / 2 }

    /// How much of the crab is out of the sand, from 0 to 1: it comes up
    /// when it appears and goes back down when its time is up.
    var visibility: CGFloat {
        let up = min(1, age / Self.emergeTime)
        let down = min(1, max(0, (age - life) / Self.burrowTime))
        return (1 - pow(1 - up, 2)) * (1 - down)
    }

    /// True once it is back under the sand.
    var isGone: Bool { age >= life + Self.burrowTime }

    /// True while it walks: not paused, not sinking back into the sand.
    var isWalking: Bool { pause <= 0 && age < life }

    /// True while it runs away from what came down on it.
    var isFleeing: Bool { flee > 0 }

    func placed(at x: CGFloat) -> Crab {
        var crab = self
        crab.x = x
        return crab
    }

    /// One step along its heading, `dt` seconds long: the body and the legs
    /// move together.
    mutating func walk(by dt: CGFloat) {
        x += heading * pace * dt
        gait += pace * dt
    }

    /// Keeps the crab between `margin` and `limit`, turning it round at the
    /// edge instead of letting it walk off the screen.
    mutating func turnBack(within limit: CGFloat, margin: CGFloat) {
        if x < margin {
            x = margin
            heading = 1
        } else if x > limit - margin {
            x = limit - margin
            heading = -1
        }
    }

    /// The cat or the pointer came down on it: it drops what it was doing and
    /// runs the other way, at a pace it does not keep for long.
    mutating func startle(towards side: CGFloat) {
        guard flee <= 0 else { return }
        heading = side
        pause = 0
        flee = width * Self.fleeDistance
    }

    /// One step of that run, `dt` seconds long. True once the distance is
    /// covered and there is nothing left to do but dive.
    mutating func run(by dt: CGFloat) -> Bool {
        let step = pace * Self.panic * dt
        x += heading * step
        gait += step
        flee = max(0, flee - step)
        return flee <= 0
    }

    /// Goes under the sand where it stands, its time served.
    mutating func dive() {
        flee = 0
        age = max(age, life)
    }

    /// A crab of random size, pace, direction and stay, not yet placed.
    static func random(petHeight: CGFloat,
                       using random: inout some RandomNumberGenerator) -> Crab {
        Crab(x: 0, heading: Bool.random(using: &random) ? 1 : -1,
             life: CGFloat.random(in: 25...70, using: &random),
             width: petHeight * CGFloat.random(in: 0.25...0.36, using: &random),
             pace: petHeight * CGFloat.random(in: 0.25...0.45, using: &random))
    }
}

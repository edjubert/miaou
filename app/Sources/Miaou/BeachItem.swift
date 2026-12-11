import CoreGraphics
import Foundation

/// One thing standing on the summer beach: a sandcastle, a parasol, a
/// deckchair, a surfboard, a beach ball, a few seashells or the Sandman. Pure
/// data: the beach decides when one appears and when it goes, `BeachArt` draws
/// it.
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
        /// The Sandman: a little man in a pointed hat, with a white beard and a
        /// sack of sand on his back, who now and then scatters a pinch of it.
        case sandman

        /// The first five kinds are sandcastles, the rest is what the beach
        /// brings along.
        var isCastle: Bool { rawValue <= Kind.spires.rawValue }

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
            case .sandman: return 0.5...0.56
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
            case .sandman: return 0.6...0.75
            }
        }

        /// How often the dice pick it, out of `totalWeight`: castles are the
        /// beach, the rest its company, and the Sandman a rare visitor.
        var weight: Int {
            switch self {
            case .hill, .tower, .keep, .terraces, .spires: return 10
            case .parasol, .shells: return 10
            case .deckchair, .surfboard, .ball: return 8
            case .sandman: return 6
            }
        }

        static let totalWeight = allCases.reduce(0) { $0 + $1.weight }

        /// Seconds it takes to come up: sand is piled slowly, a parasol
        /// opens, a ball is put down.
        var buildTime: CGFloat {
            switch self {
            case .parasol, .sandman: return 0.9
            case .surfboard: return 0.7
            case .deckchair: return 0.5
            case .ball, .shells: return 0.4
            case .hill, .tower, .keep, .terraces, .spires: return 1.4
            }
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

    /// Which way the Sandman faces, picked once and for all by the seed.
    var facesRight: Bool { seed % 2 == 0 }

    /// Where the Sandman's hand is, across the beach and as a share of his
    /// height: the pinch of sand he scatters leaves from there, and the art
    /// draws his arm to it.
    static let handReach: CGFloat = 0.36
    static let handHeight: CGFloat = 0.4
    var handX: CGFloat { x + (facesRight ? 1 : -1) * Self.handReach * width }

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
    /// Width of the body, and pace in points per second.
    let width: CGFloat
    let pace: CGFloat

    static let emergeTime: CGFloat = 0.5
    static let burrowTime: CGFloat = 0.5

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

    /// A crab of random size, pace, direction and stay, not yet placed.
    static func random(petHeight: CGFloat,
                       using random: inout some RandomNumberGenerator) -> Crab {
        Crab(x: 0, heading: Bool.random(using: &random) ? 1 : -1,
             life: CGFloat.random(in: 25...70, using: &random),
             width: petHeight * CGFloat.random(in: 0.25...0.36, using: &random),
             pace: petHeight * CGFloat.random(in: 0.25...0.45, using: &random))
    }
}

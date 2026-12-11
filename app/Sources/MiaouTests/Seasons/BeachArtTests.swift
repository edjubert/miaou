import AppKit
import XCTest
@testable import Miaou

/// The look of the beach: what the dice make of an item, and what the art
/// draws of it, item by item and crab by crab.
final class BeachArtTests: XCTestCase {
    /// A cat of 60 points.
    private let cat: CGFloat = 60

    /// SplitMix64: deterministic, and independent of the system generator.
    private struct Seeded: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state &+= 0x9E3779B97F4A7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
            z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
            return z ^ (z >> 31)
        }
    }

    private func random(_ count: Int, seed: UInt64) -> [BeachItem] {
        var generator = Seeded(state: seed)
        return (0..<count).map { _ in BeachItem.random(petHeight: cat, using: &generator) }
    }

    /// Every point a path goes through, in order.
    private func points(of path: CGPath) -> [CGPoint] {
        var points: [CGPoint] = []
        path.applyWithBlock { element in
            switch element.pointee.type {
            case .moveToPoint, .addLineToPoint: points.append(element.pointee.points[0])
            case .addQuadCurveToPoint: points.append(element.pointee.points[1])
            case .addCurveToPoint: points.append(element.pointee.points[2])
            default: break
            }
        }
        return points
    }

    /// The box around everything an item is drawn with.
    private func whole(_ paths: BeachArt.Paths) -> CGRect {
        var box = CGRect.null
        for path in [paths.light, paths.shade, paths.marks, paths.canvas, paths.peach, paths.ink,
                     paths.tint] + paths.plastic {
            box = box.union(path.boundingBox)
        }
        return box
    }

    // MARK: What the dice make

    /// Kinds and sizes vary. A castle is up to the cat's own height and never
    /// past it; the furniture has its own proportions.
    func testItemsComeInAllKindsAndSizesAndCastlesNeverPassTheCat() {
        let built = random(1000, seed: 1)
        XCTAssertEqual(Set(built.map(\.kind)), Set(BeachItem.Kind.allCases))
        for item in built {
            let share = item.height / cat
            XCTAssertGreaterThanOrEqual(share, item.kind.size.lowerBound - 0.001, "\(item.kind) is too small")
            XCTAssertLessThanOrEqual(share, item.kind.size.upperBound + 0.001, "\(item.kind) is too big")
            let aspect = item.width / item.height
            XCTAssertGreaterThanOrEqual(aspect, item.kind.aspect.lowerBound - 0.001)
            XCTAssertLessThanOrEqual(aspect, item.kind.aspect.upperBound + 0.001)
            if item.kind.isCastle {
                XCTAssertLessThanOrEqual(item.height, cat + 0.001, "a castle taller than the cat")
            }
        }
        let castles = built.filter { $0.kind.isCastle }
        XCTAssertGreaterThan(castles.map(\.height).max() ?? 0, cat * 0.9, "a castle can be as tall as the cat")
        XCTAssertLessThan(castles.map(\.height).min() ?? cat, cat * 0.4, "and a small one is small")
        XCTAssertGreaterThan(castles.filter { $0.height < cat * 0.5 }.count,
                             castles.filter { $0.height > cat * 0.8 }.count,
                             "tall castles are rarer than small ones")
        // Castles are the beach, and the biggest family: five shapes out of
        // eleven kinds, nine chances in a hundred each.
        XCTAssertGreaterThan(castles.count, built.count * 40 / 100)
        XCTAssertLessThan(castles.count, built.count * 55 / 100)
        for kind in BeachItem.Kind.allCases where !kind.isCastle {
            XCTAssertLessThan(built.filter { $0.kind == kind }.count, castles.count / 2,
                              "\(kind) outnumbers the castles")
        }
        XCTAssertGreaterThan(built.filter { $0.kind == .parasol }.map(\.height).max() ?? 0, cat,
                             "a parasol rises over the cat")
        XCTAssertGreaterThan(built.filter { $0.kind == .surfboard }.map(\.height).max() ?? 0, cat,
                             "a surfboard is taller than the cat")
        for shells in built where shells.kind == .shells {
            XCTAssertLessThan(shells.height, cat * 0.35, "shells are small")
        }
        for ball in built where ball.kind == .ball {
            XCTAssertEqual(ball.width, ball.height, accuracy: 0.001, "a ball is round")
        }
        // The dice are the generator's: the same one builds the same item.
        var one = Seeded(state: 77), two = Seeded(state: 77)
        XCTAssertEqual(BeachItem.random(petHeight: cat, using: &one),
                       BeachItem.random(petHeight: cat, using: &two))
        XCTAssertEqual(BeachItem.Kind.allCases.filter(\.isCastle).count, 5)
    }

    /// Now and then a plastic bucket or shovel lies beside a castle, clear of
    /// its base, in one of the vivid colours. Furniture never has one.
    func testSomeCastlesCarryAToyBesideThem() {
        let built = random(1500, seed: 2)
        XCTAssertTrue(built.filter { !$0.kind.isCastle }.allSatisfy { $0.toy == nil }, "furniture with a toy")
        let castles = built.filter { $0.kind.isCastle }
        let withToy = castles.filter { $0.toy != nil }
        XCTAssertGreaterThan(withToy.count, castles.count * 25 / 100, "toys are rare, not absent")
        XCTAssertLessThan(withToy.count, castles.count * 45 / 100, "and not on every castle")
        let toys = withToy.compactMap(\.toy)
        XCTAssertEqual(Set(toys.map(\.kind)), Set(BeachItem.Toy.Kind.allCases))
        XCTAssertEqual(Set(toys.map(\.colour)), Set(0..<BeachArt.toyColours.count))
        XCTAssertEqual(Set(toys.map { $0.offset > 0 }), [true, false], "either side")
        for castle in withToy {
            guard let toy = castle.toy else { continue }
            XCTAssertGreaterThanOrEqual(abs(toy.offset), castle.width / 2 + toy.width / 2 - 0.001,
                                        "the toy lies on the castle")
            XCTAssertLessThan(toy.height, cat, "a toy is smaller than the cat")
            XCTAssertGreaterThan(castle.span.upperBound - castle.span.lowerBound, castle.width,
                                 "the span covers the toy")
        }
    }

    // MARK: What the art draws

    /// Every kind stands on the ground, inside its own box, and reaches close
    /// to the top of it, whatever the seed picks for its details.
    func testEveryKindStandsOnTheGroundInsideItsBox() {
        for kind in BeachItem.Kind.allCases {
            for seed in 0..<8 {
                let item = BeachItem(kind: kind, x: 300, width: 80, height: 60, seed: seed, age: 10)
                let paths = BeachArt.paths(for: [item], ground: 500)
                let box = whole(paths)
                XCTAssertFalse(box.isNull, "\(kind) draws nothing")
                XCTAssertEqual(box.maxY, 500, accuracy: 0.01, "\(kind) floats above the ground")
                XCTAssertGreaterThanOrEqual(box.minY, 500 - 60 - 0.01, "\(kind) is taller than its box")
                XCTAssertLessThanOrEqual(box.minY, 500 - 60 * 0.85, "\(kind) stops short of its top")
                // A parasol leans, a hair past its box at most.
                XCTAssertGreaterThanOrEqual(box.minX, 300 - 40 - 0.8, "\(kind) draws left of its box")
                XCTAssertLessThanOrEqual(box.maxX, 300 + 40 + 0.8, "\(kind) draws right of its box")
                if kind.isCastle {
                    let body = paths.light.boundingBox
                    XCTAssertFalse(paths.shade.isEmpty, "\(kind) has no shaded side")
                    XCTAssertFalse(paths.marks.isEmpty, "\(kind) has no door or window")
                    let loose = body.insetBy(dx: -0.01, dy: -0.01)
                    for part in [paths.shade, paths.marks] {
                        XCTAssertTrue(loose.contains(part.boundingBox), "\(kind) draws outside itself")
                    }
                } else {
                    XCTAssertTrue(paths.light.isEmpty, "\(kind) is made of sand")
                }
            }
        }
    }

    /// What each kind is made of: vivid colours and white for what comes from
    /// the shop, pink and cream for the shells, and a bit of everything for
    /// the ice-cream tricycle.
    func testEachKindIsMadeOfWhatItLooksLike() {
        func paths(_ kind: BeachItem.Kind, seed: Int = 4) -> BeachArt.Paths {
            BeachArt.paths(for: [BeachItem(kind: kind, x: 300, width: 80, height: 60, seed: seed, age: 10)],
                           ground: 500)
        }
        func vivid(_ paths: BeachArt.Paths) -> Int { paths.plastic.filter { !$0.isEmpty }.count }
        let ball = paths(.ball)
        XCTAssertEqual(vivid(ball), 2, "a ball wears two vivid colours")
        XCTAssertFalse(ball.canvas.isEmpty, "and white")
        XCTAssertEqual(vivid(paths(.surfboard)), 2, "a board has its colour and an accent")
        XCTAssertFalse(paths(.surfboard).canvas.isEmpty, "and a white stripe")
        XCTAssertEqual(vivid(paths(.parasol)), 1)
        XCTAssertEqual(vivid(paths(.deckchair)), 1)
        let shells = paths(.shells)
        XCTAssertEqual(vivid(shells), 0, "shells are not plastic")
        XCTAssertFalse(shells.peach.isEmpty, "the scallop is pink")
        XCTAssertFalse(shells.canvas.isEmpty, "the cone is cream")
        XCTAssertFalse(shells.marks.isEmpty, "with its ridges")
        let cart = paths(.iceCream)
        XCTAssertGreaterThanOrEqual(vivid(cart), 2, "a cart, a badge and a cherry")
        XCTAssertLessThanOrEqual(vivid(cart), 3)
        for (name, path) in [("white ribs", cart.canvas), ("wheels", cart.ink), ("cone", cart.shade),
                             ("waffle", cart.marks), ("shade", cart.tint)] {
            XCTAssertFalse(path.isEmpty, "the ice-cream tricycle has no \(name)")
        }
        XCTAssertTrue(cart.light.isEmpty, "a tricycle is not made of sand")
        // A hut is white boards and one colour of paint, and its roof takes the
        // paint too, one time in three only.
        let roofs = (0..<12).map { vivid(paths(.hut, seed: $0)) }
        XCTAssertTrue(roofs.contains(1), "no hut with a white roof")
        XCTAssertTrue(roofs.contains(2), "no hut with a painted roof")
        XCTAssertTrue(roofs.allSatisfy { $0 == 1 || $0 == 2 }, "a hut wears the stripes and one roof")
        let hut = paths(.hut)
        XCTAssertFalse(hut.canvas.isEmpty, "the boards, the door and the roof are white")
        XCTAssertFalse(hut.marks.isEmpty, "the hinges, the latch and the diamond window")
        XCTAssertFalse(hut.tint.isEmpty, "the shaded side")
        XCTAssertTrue(hut.light.isEmpty, "a hut is not made of sand")
        XCTAssertTrue(hut.ink.isEmpty, "nothing black on a hut")
        XCTAssertTrue(hut.peach.isEmpty, "and no name board")
        XCTAssertTrue(cart.peach.isEmpty, "nobody stands by the tricycle")
    }

    /// The tricycle faces left, or right when its seed is odd: the canopy and
    /// the box are on the side opposite the handlebar, and both wheels touch
    /// the ground.
    func testTheTricycleFacesTheWayItsSeedSays() {
        let even = BeachItem(kind: .iceCream, x: 300, width: 100, height: 80, seed: 2, age: 10)
        let odd = BeachItem(kind: .iceCream, x: 300, width: 100, height: 80, seed: 3, age: 10)
        for (item, side) in [(even, CGFloat(1)), (odd, CGFloat(-1))] {
            let paths = BeachArt.paths(for: [item], ground: 500)
            var body = CGRect.null
            for path in paths.plastic { body = body.union(path.boundingBox) }
            XCTAssertEqual(body.midX > 300, side > 0, "seed \(item.seed): the box is on the wrong side")
            XCTAssertGreaterThan(abs(body.midX - 300), 100 * 0.1)
            let wheels = paths.ink.boundingBox
            XCTAssertEqual(wheels.maxY, 500, accuracy: 0.01, "the wheels do not touch the ground")
            XCTAssertGreaterThan(wheels.width, 100 * 0.85, "two wheels and a frame")
        }
    }

    /// The light comes from the left whichever way the cart faces: its shade
    /// is on the right of the canopy and of the box, never on the left.
    func testTheCartsShadeFallsOnTheRightWhicheverWayItFaces() {
        for seed in [2, 3] {
            let cart = BeachItem(kind: .iceCream, x: 300, width: 120, height: 80, seed: seed, age: 10)
            let paths = BeachArt.paths(for: [cart], ground: 500)
            // The middle of the tricycle itself, handlebar left aside: about
            // a fifth of its width from the centre, on the side of the box.
            let middle = 300 + (seed % 2 == 0 ? 0.15 : -0.15) * 120
            XCTAssertGreaterThan(paths.tint.boundingBox.midX, middle, "seed \(seed): the shade is on the left")
        }
    }

    /// A hill carries a flag in a vivid colour, over the top of its tower.
    func testTheHillWearsAFlag() {
        let hill = BeachItem(kind: .hill, x: 300, width: 80, height: 60, seed: 4, age: 10)
        let paths = BeachArt.paths(for: [hill], ground: 500)
        let flag = paths.plastic.map(\.boundingBox).filter { !$0.isNull }
        XCTAssertEqual(flag.count, 1, "one colour of flag")
        XCTAssertLessThan(flag[0].minY, paths.light.boundingBox.minY, "the flag is above the tower")
        XCTAssertLessThan(flag[0].width, 80 * 0.3, "a flag is small")
        // Other castles have none.
        let tower = BeachItem(kind: .tower, x: 300, width: 60, height: 60, seed: 4, age: 10)
        XCTAssertTrue(BeachArt.paths(for: [tower], ground: 500).plastic.allSatisfy(\.isEmpty))
    }

    /// An item comes up out of the sand: nothing at first, then taller, then
    /// at its full height, which it keeps.
    func testAnItemComesUpOutOfTheSand() {
        for kind in BeachItem.Kind.allCases {
            func height(age: CGFloat) -> CGFloat {
                let item = BeachItem(kind: kind, x: 300, width: 60, height: 60, seed: 1, age: age)
                let box = whole(BeachArt.paths(for: [item], ground: 500))
                return box.isNull ? 0 : box.height
            }
            let time = kind.buildTime
            XCTAssertEqual(height(age: 0), 0, "a new \(kind) has not come out of the sand yet")
            let heights = [1.0 / 3, 2.0 / 3, 1].map { height(age: time * CGFloat($0)) }
            XCTAssertGreaterThan(heights[0], 0)
            XCTAssertLessThan(heights[0], heights[1], "\(kind) rose too fast")
            XCTAssertLessThan(heights[1], heights[2], "\(kind) rose too fast")
            XCTAssertEqual(height(age: 100), heights[2], accuracy: 0.001, "\(kind) kept growing")
        }
    }

    /// A toy is painted in its own colour, on the ground beside the castle,
    /// and only once the castle is well under way.
    func testToysArePaintedInTheirOwnColourBesideTheCastle() {
        for kind in BeachItem.Toy.Kind.allCases {
            for flipped in [false, true] {
                let toy = BeachItem.Toy(kind: kind, colour: 3, offset: 60, width: 18, height: 24,
                                        flipped: flipped)
                let castle = BeachItem(kind: .tower, x: 300, width: 60, height: 60, seed: 2,
                                       age: 10, toy: toy)
                let paths = BeachArt.paths(for: [castle], ground: 500)
                for (index, path) in paths.plastic.enumerated() {
                    XCTAssertEqual(path.isEmpty, index != 3, "\(kind) is not in its own colour")
                }
                let box = paths.plastic[3].boundingBox
                XCTAssertEqual(box.maxY, 500, accuracy: 0.01, "the \(kind) does not lie on the sand")
                XCTAssertGreaterThanOrEqual(box.minY, 500 - 24 - 0.01)
                XCTAssertGreaterThanOrEqual(box.minX, 360 - 9 - 0.01)
                XCTAssertLessThanOrEqual(box.maxX, 360 + 9 + 0.01)
                XCTAssertGreaterThan(box.minX, paths.light.boundingBox.maxX,
                                     "the \(kind) is in front of the castle, not beside it")
                XCTAssertFalse(paths.tint.isEmpty)

                let early = BeachItem(kind: .tower, x: 300, width: 60, height: 60, seed: 2,
                                      age: BeachItem.toyDelay / 2, toy: toy)
                let before = BeachArt.paths(for: [early], ground: 500)
                XCTAssertTrue(before.plastic.allSatisfy(\.isEmpty), "the toy was there before the castle")
                XCTAssertFalse(before.light.isEmpty)
            }
        }
    }

    /// The floor is only a floor: a thin strip along the bottom edge, as deep
    /// as the cat asks, and no deeper than a hand's breadth on any screen.
    /// The wave carries its foam at its crest, above the sand, and the water
    /// behind it: the foam leads, the sheet follows.
    func testTheWaveLeadsWithItsFoam() {
        let ground: CGFloat = 164
        for front in [CGFloat(120), 300] {
            let wave = Beach.Wave(front: front, heading: 1, pace: 300)
            let paths = BeachArt.wave(wave, ground: ground, bottom: 170, height: 33)
            let water = paths.water.boundingBox, foam = paths.foam.boundingBox
            XCTAssertEqual(water.maxX, front, accuracy: 0.01, "the water stops at the front")
            XCTAssertLessThan(water.minX, front - 50, "the sheet drags behind the crest")
            XCTAssertEqual(water.maxY, 170, accuracy: 0.01, "the water reaches the bottom edge")
            XCTAssertLessThan(water.minY, ground - 20, "the swell stands over the sand")
            XCTAssertFalse(foam.isNull, "no foam")
            XCTAssertGreaterThan(foam.minX, water.minX + 20, "the foam is not ahead of the sheet")
            XCTAssertLessThanOrEqual(foam.maxX, front + 20, "the foam spills too far ahead")
            XCTAssertLessThan(foam.minY, ground - 25, "the foam does not ride the crest")
        }
    }

    func testTheFloorIsAThinStrip() {
        let strip = BeachArt.floor(width: 800, bottom: 600, depth: 8).boundingBox
        XCTAssertEqual(strip.maxY, 600, accuracy: 0.001)
        XCTAssertLessThanOrEqual(strip.height, 8 + 0.001)
        XCTAssertGreaterThan(strip.height, 8 * 0.6, "the strip lies flat as a ruler")
        XCTAssertGreaterThanOrEqual(strip.width, 800)
        XCTAssertTrue(BeachArt.floor(width: 0, bottom: 600, depth: 8).isEmpty)
        XCTAssertTrue(BeachArt.floor(width: 800, bottom: 600, depth: 0).isEmpty)

        XCTAssertEqual(Beach(petHeight: 900).depth, 14, "a huge cat still gets a strip, not a sea")
        XCTAssertEqual(Beach(petHeight: 3).depth, 5)
        let beach = Beach(petHeight: cat)
        let size = CGSize(width: 1000, height: 600)
        XCTAssertEqual(beach.groundLine(in: size), 600 - beach.depth * 0.55, accuracy: 0.001)
        XCTAssertGreaterThan(beach.crabGround(in: size), beach.groundLine(in: size),
                             "the crabs walk in front of the castles")
        XCTAssertLessThan(beach.crabGround(in: size), 600)
    }

    // MARK: Crabs

    /// A crab is a shell with two raised claws, eyes on stalks and three legs
    /// a side, standing on the sand.
    func testACrabIsDrawnOnTheSandFromItsShellLimbsAndEyes() {
        let crab = Crab(x: 200, heading: 1, age: 5, life: 100, width: 20, pace: 20)
        let paths = BeachArt.crabPaths(for: [crab], ground: 300)
        XCTAssertFalse(paths.shell.isEmpty)
        XCTAssertFalse(paths.limbs.isEmpty)
        XCTAssertFalse(paths.eyes.isEmpty)
        let box = paths.shell.boundingBox.union(paths.limbs.boundingBox).union(paths.eyes.boundingBox)
        XCTAssertEqual(paths.limbs.boundingBox.maxY, 300, accuracy: 0.01, "a foot is on the sand")
        XCTAssertLessThanOrEqual(box.maxY, 300 + 0.01, "a crab dug in")
        XCTAssertGreaterThan(box.height, crab.height * 0.8)
        XCTAssertLessThan(box.height, crab.height * 1.2)
        XCTAssertGreaterThanOrEqual(box.minX, 200 - crab.width * 0.6)
        XCTAssertLessThanOrEqual(box.maxX, 200 + crab.width * 0.6)
        XCTAssertEqual(box.midX, 200, accuracy: 0.5, "a crab is symmetric")
    }

    /// The legs swing with the distance walked, and stand still when the crab
    /// does.
    func testTheLegsSwingWithTheDistanceWalked() {
        let crab = Crab(x: 200, heading: 1, age: 5, life: 100, width: 20, pace: 20)
        var walked = crab
        walked.walk(by: 0.1)
        let at = { (crab: Crab) in self.points(of: BeachArt.crabPaths(for: [crab], ground: 300).limbs).map(\.y) }
        XCTAssertNotEqual(at(crab), at(walked), "the legs did not move")

        var resting = crab
        resting.pause = 1
        var later = resting
        later.walk(by: 0.1)
        XCTAssertEqual(at(resting), at(later), "a crab that stands still keeps its legs still")
    }

    /// A crab comes up out of the sand and sinks back into it: a little more
    /// of it is seen at each step, and a little less on the way down.
    func testACrabRisesOutOfTheSandAndSinksBackIn() {
        func height(age: CGFloat) -> CGFloat {
            let crab = Crab(x: 200, heading: 1, age: age, life: 10, width: 20, pace: 20)
            let paths = BeachArt.crabPaths(for: [crab], ground: 300)
            let box = paths.shell.boundingBox
            return box.isNull ? 0 : box.height
        }
        XCTAssertEqual(height(age: 0), 0, "a crab appears out of nowhere")
        let rising = [0.2, 0.35, Crab.emergeTime].map { height(age: CGFloat($0)) }
        XCTAssertGreaterThan(rising[0], 0)
        XCTAssertLessThan(rising[0], rising[1])
        XCTAssertLessThan(rising[1], rising[2])
        XCTAssertEqual(height(age: 5), rising[2], accuracy: 0.001)
        let sinking = [10.1, 10.25, 10.4].map { height(age: CGFloat($0)) }
        XCTAssertLessThan(sinking[0], rising[2])
        XCTAssertGreaterThan(sinking[0], sinking[1])
        XCTAssertGreaterThan(sinking[1], sinking[2])
        XCTAssertEqual(height(age: 10 + Crab.burrowTime), 0, "a crab is left on the sand")
    }
}

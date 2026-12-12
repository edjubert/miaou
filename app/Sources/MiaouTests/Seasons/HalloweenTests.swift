import XCTest
@testable import Miaou

/// The Halloween night is pure like the snowfall: these tests drive it with a
/// seeded generator, so the rise, the touch and the bats are pinned without a
/// window.
final class HalloweenTests: XCTestCase {
    private let screen = CGSize(width: 1512, height: 982)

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

    private func run(_ night: inout Halloween, seconds: TimeInterval,
                     obstacles: [CGRect] = [], seed: UInt64 = 7) {
        var random = Seeded(state: seed)
        let step: CGFloat = 1 / 30
        for _ in 0..<Int(seconds / Double(step)) {
            night.advance(by: step, size: screen, intensity: .snow,
                          obstacles: obstacles, using: &random)
        }
    }

    /// A tombstone comes up first, then a hand for a zombie, then the body.
    /// A skeleton has no hand: it climbs out behind its stone.
    func testATombstoneAndAHandComeOutBeforeTheBody() {
        let night = Halloween(petHeight: 78)
        let stone = Halloween.Stone(x: 100, tilt: 0.1, age: 0.2)
        XCTAssertGreaterThan(night.stoneOut(stone), 0)
        let fresh = Halloween.Grave(kind: .zombie, x: 100, age: 0.2, facing: 1)
        XCTAssertEqual(night.handOut(fresh), 0, accuracy: 0.001, "the stone comes first")
        XCTAssertEqual(night.bodyOut(fresh), 0, accuracy: 0.001)
        let claw = Halloween.Grave(kind: .zombie, x: 100,
                                   age: Halloween.stoneTime + 0.3, facing: 1)
        XCTAssertEqual(night.stoneOut(Halloween.Stone(x: 100, tilt: 0, age: 0.6)), 1,
                       accuracy: 0.001)
        XCTAssertGreaterThan(night.handOut(claw), 0)
        XCTAssertEqual(night.bodyOut(claw), 0, accuracy: 0.001, "the hand comes before")
        let half = Halloween.Grave(kind: .zombie, x: 100,
                                   age: Halloween.stoneTime + Halloween.handTime + 0.3,
                                   facing: 1)
        XCTAssertGreaterThan(night.bodyOut(half), 0)
        XCTAssertLessThan(night.bodyOut(half), 1)
        let up = Halloween.Grave(kind: .zombie, x: 100, age: Halloween.bodyTime, facing: 1)
        XCTAssertEqual(night.bodyOut(up), 1, accuracy: 0.001)
        let bones = Halloween.Grave(kind: .skeleton, x: 100,
                                    age: Halloween.stoneTime + 0.2, facing: 1)
        XCTAssertEqual(night.handOut(bones), 0, accuracy: 0.001, "no hand for a skeleton")
        XCTAssertGreaterThan(night.bodyOut(bones), 0)
    }

    /// Graves come up on their own clock, and bats cross the screen.
    func testTheNightBringsGravesAndBats() {
        var night = Halloween(petHeight: 78)
        run(&night, seconds: 12)
        XCTAssertFalse(night.graves.isEmpty, "the graves open")
        XCTAssertFalse(night.bats.isEmpty, "the bats come out")
        XCTAssertLessThanOrEqual(night.graves.count, Halloween.busyCap)
        XCTAssertLessThanOrEqual(night.bats.count, Halloween.batCap)
        XCTAssertTrue(night.graves.allSatisfy { $0.age > 0 })
    }

    /// A touch: a zombie bursts in red, a skeleton comes apart in bones, and
    /// the pile fades away on its own.
    func testATouchBurstsAZombieAndLeavesBonesOfASkeleton() {
        for kind in [Halloween.Kind.zombie, .skeleton] {
            let grave = Halloween.Grave(kind: kind, x: 700,
                                        age: Halloween.bodyTime + 0.5, facing: 1)
            var night = Halloween(petHeight: 78, graves: [grave])
            let touch = CGRect(x: grave.x - 8, y: screen.height - 20, width: 16, height: 20)
            run(&night, seconds: 0.2, obstacles: [touch])
            XCTAssertFalse(night.graves.contains { $0.x == grave.x && $0.kind == kind },
                           "the touch took it")
            switch kind {
            case .zombie:
                XCTAssertFalse(night.bursts.isEmpty, "a zombie bursts in red")
            case .skeleton:
                XCTAssertFalse(night.bones.isEmpty, "a skeleton leaves its bones")
            }
            run(&night, seconds: Halloween.bonesLife + 0.3)
            XCTAssertTrue(night.bones.isEmpty, "the bones fade away")
            XCTAssertTrue(night.bursts.isEmpty, "the cloud fades away")
        }
    }

    /// Witches cross the sky, and spiders come down their thread, hang, then
    /// climb back up and go.
    func testWitchesAndSpidersComeAndGo() {
        var night = Halloween(petHeight: 78)
        var random = Seeded(state: 3)
        let step: CGFloat = 1 / 30
        var witch = false
        var hanging = false
        var climbed = false
        for _ in 0..<Int(45 / Double(step)) {
            night.advance(by: step, size: screen, intensity: .snow,
                          obstacles: [], using: &random)
            if !night.witches.isEmpty { witch = true }
            for spider in night.spiders {
                switch spider.state {
                case .hanging: hanging = true
                case .up: climbed = true
                case .down: break
                }
            }
            XCTAssertLessThanOrEqual(night.spiders.count, Halloween.spiderCap)
            XCTAssertTrue(night.spiders.allSatisfy { $0.y <= $0.depth + 0.01 },
                          "a spider never goes past its depth")
        }
        XCTAssertTrue(witch, "a witch crossed the sky")
        XCTAssertTrue(hanging, "a spider stopped on its thread")
        XCTAssertTrue(climbed, "and climbed back up")
    }

    /// The tombstone stays where the grave opened, whatever becomes of what
    /// climbed out of it.
    func testTheTombstoneStaysWhereItOpened() {
        var night = Halloween(petHeight: 78)
        run(&night, seconds: 12)
        guard let stone = night.stones.first else {
            return XCTFail("no tombstone came up")
        }
        let before = night.stones.count
        run(&night, seconds: 0.2)
        XCTAssertEqual(night.stones.count, before, "the ground keeps its stones")
        XCTAssertTrue(night.stones.contains { abs($0.x - stone.x) < 0.001 })
        // A touch takes what climbed out, never the stone.
        let grave = Halloween.Grave(kind: .zombie, x: 700, age: Halloween.bodyTime, facing: 1)
        var touched = Halloween(petHeight: 78, graves: [grave])
        var random = Seeded(state: 1)
        touched.advance(by: 1 / 30, size: screen, intensity: .snow,
                        obstacles: [CGRect(x: 690, y: screen.height - 20,
                                           width: 20, height: 20)],
                        using: &random)
        XCTAssertTrue(touched.graves.isEmpty, "the touch took the zombie")
        XCTAssertTrue(touched.bursts.isEmpty == false || touched.graves.isEmpty)
    }

    /// A stone that the cat walks through is smashed: it goes, and the grave it
    /// opened is untouched.
    func testAStoneIsSmashedWhenTheCatPasses() {
        var night = Halloween(petHeight: 78)
        run(&night, seconds: 12)
        guard let stone = night.stones.first else {
            return XCTFail("no tombstone came up")
        }
        let before = night.stones.count
        let paw = CGRect(x: stone.x - 10, y: screen.height - 30, width: 20, height: 30)
        run(&night, seconds: 0.2, obstacles: [paw])
        XCTAssertFalse(night.stones.contains { abs($0.x - stone.x) < 0.001 },
                       "the stone is gone")
        XCTAssertEqual(night.stones.count, before - 1)
        XCTAssertFalse(night.graves.isEmpty, "the grave it opened is still there")
    }

    /// Pumpkins come up on their own clock and stay on the ground.
    func testTheNightBringsPumpkins() {
        var night = Halloween(petHeight: 78)
        run(&night, seconds: 30)
        XCTAssertFalse(night.pumpkins.isEmpty, "pumpkins come up")
        XCTAssertLessThanOrEqual(night.pumpkins.count, Halloween.pumpkinCap)
        XCTAssertTrue(night.pumpkins.allSatisfy { night.pumpkinOut($0) > 0 })
        night.clear()
        XCTAssertTrue(night.pumpkins.isEmpty)
    }

    /// The cat or the pointer smashes a pumpkin into a splash and a stone into
    /// gravel, each where it stood, and what it did not reach stays. The
    /// wrecks go on their own, and a desktop change takes them with the rest.
    func testASmashedPumpkinSplashesAndASmashedStoneFallsIntoGravel() {
        let pumpkin = Halloween.Pumpkin(x: 700, age: 1, seed: 1)
        let stone = Halloween.Stone(x: 300, tilt: 0.1, age: 1)
        var night = Halloween(petHeight: 78, stones: [stone], pumpkins: [pumpkin])
        run(&night, seconds: 0.1, obstacles: [CGRect(x: 690, y: screen.height - 20, width: 20, height: 20)])
        XCTAssertTrue(night.pumpkins.isEmpty, "the pumpkin is still there")
        XCTAssertEqual(night.stones.count, 1, "the cat was nowhere near the stone")
        XCTAssertEqual(night.wrecks.map(\.kind), [.pumpkin])
        XCTAssertEqual(night.wrecks.first?.x, 700)

        run(&night, seconds: 0.1, obstacles: [CGRect(x: 290, y: screen.height - 20, width: 20, height: 20)])
        XCTAssertTrue(night.stones.isEmpty, "the stone is still there")
        let gravel = night.wrecks.first { $0.kind == .stone }
        XCTAssertEqual(gravel?.x, 300)
        XCTAssertEqual(gravel?.tilt, 0.1, "it does not break the way it leaned")

        let before = night.wrecks.count
        run(&night, seconds: Halloween.splashLife + 0.1)
        XCTAssertEqual(night.wrecks.count, before - 1, "the splash does not go")
        run(&night, seconds: Halloween.gravelLife)
        XCTAssertTrue(night.wrecks.isEmpty, "the gravel stays for ever")
        XCTAssertEqual(Halloween.wreckLife(.pumpkin), Halloween.splashLife)
        XCTAssertEqual(Halloween.wreckProgress(.init(kind: .stone, x: 0, age: Halloween.gravelLife / 2, seed: 0)),
                       0.5, accuracy: 0.001)

        var again = Halloween(petHeight: 78, pumpkins: [pumpkin])
        run(&again, seconds: 0.1, obstacles: [CGRect(x: 690, y: screen.height - 20, width: 20, height: 20)])
        XCTAssertFalse(again.wrecks.isEmpty)
        again.clear()
        XCTAssertTrue(again.wrecks.isEmpty, "a desktop change leaves the wrecks")
    }

    /// A pumpkin the cat does not reach, or that has not come up yet, is not
    /// smashed.
    func testAPumpkinOutOfReachOrNotUpYetIsLeftAlone() {
        let paw = CGRect(x: 690, y: screen.height - 20, width: 20, height: 20)
        var far = Halloween(petHeight: 78, pumpkins: [Halloween.Pumpkin(x: 900, age: 1, seed: 1)])
        run(&far, seconds: 0.1, obstacles: [paw])
        XCTAssertEqual(far.pumpkins.count, 1)
        XCTAssertTrue(far.wrecks.isEmpty)
        var buried = Halloween(petHeight: 78, pumpkins: [Halloween.Pumpkin(x: 700, age: 0, seed: 1)])
        run(&buried, seconds: 0.01, obstacles: [paw])
        XCTAssertEqual(buried.pumpkins.count, 1, "something nobody can see was smashed")
        var high = Halloween(petHeight: 78, pumpkins: [Halloween.Pumpkin(x: 700, age: 1, seed: 1)])
        run(&high, seconds: 0.1, obstacles: [CGRect(x: 690, y: 100, width: 20, height: 20)])
        XCTAssertEqual(high.pumpkins.count, 1, "a pointer high on the screen smashed a pumpkin")
    }

    /// New graves and pumpkins keep their distance from what is already on
    /// the ground, so that no two stones are drawn one over the other.
    func testNewcomersKeepTheirDistance() {
        var night = Halloween(petHeight: 78)
        run(&night, seconds: 120)
        let spots = night.stones.map(\.x) + night.pumpkins.map(\.x)
        XCTAssertGreaterThan(spots.count, 6, "the ground is bare")
        for (index, a) in spots.enumerated() {
            for b in spots[(index + 1)...] {
                XCTAssertGreaterThan(abs(a - b), night.stoneSize.width, "two things stand on one another")
            }
        }
    }

    /// The heap of bones falls the way the skeleton stood.
    func testTheBonesFallTheWayTheSkeletonFaced() {
        for facing in [CGFloat(1), -1] {
            let grave = Halloween.Grave(kind: .skeleton, x: 700, age: Halloween.bodyTime + 0.5,
                                        facing: facing)
            var night = Halloween(petHeight: 78, graves: [grave])
            run(&night, seconds: 0.1,
                obstacles: [CGRect(x: 690, y: screen.height - 20, width: 20, height: 20)])
            XCTAssertEqual(night.bones.first?.facing, facing)
        }
    }

    /// A desktop change takes the whole night with it.
    func testClearingTheNightLeavesNothing() {
        var night = Halloween(petHeight: 78)
        run(&night, seconds: 12)
        night.clear()
        XCTAssertTrue(night.graves.isEmpty)
        XCTAssertTrue(night.bursts.isEmpty)
        XCTAssertTrue(night.bones.isEmpty)
    }
}

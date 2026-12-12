import AppKit
import XCTest
@testable import Miaou

/// The summer beach is pure like the snowfall: these tests drive `Beach` with
/// a seeded generator, so what appears, how many, what falls under the cat and
/// how the crabs walk are pinned without a window or a timer.
final class BeachTests: XCTestCase {
    private let screen = CGSize(width: 1512, height: 982)
    private let wide = CGSize(width: 8000, height: 1200)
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

    /// One 30th of a second, returning the grains the frame threw up.
    @discardableResult
    private func step(_ beach: inout Beach, _ random: inout Seeded, size: CGSize? = nil,
                      intensity: EffectStep = .snow, obstacles: [CGRect] = [],
                      room: Int = Beach.grainCap) -> [Particle] {
        beach.advance(by: 1 / 30, size: size ?? screen, intensity: intensity,
                      obstacles: obstacles, room: room, using: &random)
    }

    /// Runs the beach for `seconds`, and returns every grain it threw.
    @discardableResult
    private func run(_ beach: inout Beach, seconds: TimeInterval, size: CGSize? = nil,
                     intensity: EffectStep = .snow, seed: UInt64 = 42,
                     obstacles: [CGRect] = []) -> [Particle] {
        var random = Seeded(state: seed)
        var grains: [Particle] = []
        for _ in 0..<Int(seconds * 30) {
            grains += step(&beach, &random, size: size, intensity: intensity, obstacles: obstacles)
        }
        return grains
    }

    /// A beach as full as the step leaves it.
    private func fullBeach(petHeight: CGFloat = 60, size: CGSize? = nil,
                           intensity: EffectStep = .snow) -> Beach {
        var beach = Beach(petHeight: petHeight)
        run(&beach, seconds: 20 * 60, size: size, intensity: intensity)
        return beach
    }

    /// The cat's feet on the sand, as narrow as a cat's frame is not: a stripe
    /// inside the item's span, so no neighbour is touched.
    private func stripe(in item: BeachItem, height: CGFloat? = nil) -> CGRect {
        let bottom = height ?? screen.height
        return CGRect(x: item.span.lowerBound + 1, y: bottom - 40, width: 8, height: 40)
    }

    // MARK: Appearance

    /// The beach starts bare, then items rise one at a time, each coming up
    /// before it stands. Nothing falls on the way.
    func testItemsRiseOneByOneOutOfASandThatStartsBare() throws {
        var beach = Beach(petHeight: cat)
        XCTAssertTrue(run(&beach, seconds: 1).isEmpty)
        XCTAssertTrue(beach.items.isEmpty, "the first item comes after a short wait")
        XCTAssertEqual(beach.version, 0)

        var random = Seeded(state: 5)
        var first: BeachItem?
        for _ in 0..<(30 * 20) where first == nil {
            step(&beach, &random)
            first = beach.items.first
        }
        let item = try XCTUnwrap(first)
        XCTAssertEqual(item.progress, 0, accuracy: 0.001, "an item starts at the foot of the beach")
        func progress() -> CGFloat? { beach.items.first { $0.x == item.x }?.progress }
        for _ in 0..<Int(item.kind.buildTime * 15) { step(&beach, &random) }
        let halfway = try XCTUnwrap(progress())
        XCTAssertGreaterThan(halfway, 0)
        XCTAssertLessThan(halfway, 1)
        for _ in 0..<90 { step(&beach, &random) }
        XCTAssertEqual(try XCTUnwrap(progress()), 1, accuracy: 0.001)

        var later = Beach(petHeight: cat)
        let grains = run(&later, seconds: 30)
        XCTAssertGreaterThan(later.items.count, 2)
        XCTAssertLessThanOrEqual(later.items.count, later.limit(for: screen, intensity: .snow))
        XCTAssertGreaterThan(later.version, 0)
        XCTAssertTrue(grains.isEmpty, "nothing is thrown up while nothing falls")
    }

    /// The intensity step sets how fast the beach fills and how full it gets.
    func testTheIntensityStepSetsHowManyItemsRise() {
        var calm = Beach(petHeight: cat), busy = Beach(petHeight: cat)
        run(&calm, seconds: 90, intensity: .flurry)
        run(&busy, seconds: 90, intensity: .blizzard)
        XCTAssertGreaterThan(calm.items.count, 0)
        XCTAssertLessThanOrEqual(calm.items.count, calm.limit(for: screen, intensity: .flurry))
        XCTAssertLessThan(calm.items.count, busy.items.count)
    }

    /// A beach stops at its ceiling, and holds still once it is there.
    func testTheBeachStopsAtItsCeiling() {
        var beach = Beach(petHeight: cat)
        let limit = beach.limit(for: screen, intensity: .snow)
        // One item per two cats of width at the reference step.
        XCTAssertEqual(limit, 12)
        run(&beach, seconds: 20 * 60)
        XCTAssertEqual(beach.items.count, limit)
        let version = beach.version
        run(&beach, seconds: 120)
        XCTAssertEqual(beach.items.count, limit, "the beach holds still once it is full")
        XCTAssertEqual(beach.version, version, "and nothing is redrawn")

        // The ceiling follows the step, the screen and the cat, and never
        // passes the guard against a runaway beach.
        XCTAssertLessThan(beach.limit(for: screen, intensity: .flurry), limit)
        XCTAssertGreaterThan(beach.limit(for: screen, intensity: .storm), limit)
        XCTAssertGreaterThan(beach.limit(for: CGSize(width: 3000, height: 982), intensity: .snow), limit)
        XCTAssertLessThan(Beach(petHeight: 120).limit(for: screen, intensity: .snow), limit)
        XCTAssertGreaterThanOrEqual(beach.limit(for: CGSize(width: 10, height: 10), intensity: .flurry), 1)
        XCTAssertEqual(beach.limit(for: wide, intensity: .blizzard), Beach.itemCap)
        let crowded = fullBeach(size: wide, intensity: .blizzard)
        XCTAssertEqual(crowded.items.count, Beach.itemCap)
        XCTAssertLessThanOrEqual(crowded.crabs.count, Beach.crabCap)
        XCTAssertEqual(crowded.crabLimit(for: wide, intensity: .blizzard), Beach.crabCap)
    }

    /// Items keep their distance, toys included, and stay on the screen.
    func testItemsKeepTheirDistanceAndStayOnScreen() {
        let beach = fullBeach(intensity: .blizzard)
        XCTAssertGreaterThan(beach.items.count, 8)
        let gap = beach.petHeight * Beach.gap
        let spans = beach.items.map(\.span).sorted { $0.lowerBound < $1.lowerBound }
        for span in spans {
            XCTAssertGreaterThanOrEqual(span.lowerBound, 0)
            XCTAssertLessThanOrEqual(span.upperBound, screen.width)
        }
        for (left, right) in zip(spans, spans.dropFirst()) {
            XCTAssertGreaterThanOrEqual(right.lowerBound - left.upperBound, gap - 0.001,
                                        "two items stand too close")
        }
    }

    /// The beach has castles and what comes with them, and the castles are
    /// the most.
    func testTheBeachMixesCastlesAndFurniture() {
        let beach = fullBeach(size: wide, intensity: .blizzard)
        let kinds = Set(beach.items.map(\.kind))
        XCTAssertGreaterThanOrEqual(kinds.filter { !$0.isCastle }.count, 3, "no company: \(kinds)")
        XCTAssertGreaterThanOrEqual(kinds.filter(\.isCastle).count, 3, "one castle repeated")
        XCTAssertGreaterThan(beach.items.filter { $0.kind.isCastle }.count,
                             beach.items.filter { !$0.kind.isCastle }.count / 2)
    }

    /// A screen that gets narrower leaves its far items behind, and the beach
    /// changes, so the view draws it again.
    func testItemsBeyondANarrowerScreenAreLeftBehind() {
        var beach = fullBeach(intensity: .blizzard)
        XCTAssertTrue(beach.items.contains { $0.span.lowerBound >= 400 })
        let version = beach.version
        run(&beach, seconds: 1, size: CGSize(width: 400, height: 300), intensity: .blizzard)
        XCTAssertTrue(beach.items.allSatisfy { $0.span.lowerBound < 400 })
        XCTAssertGreaterThan(beach.version, version)
    }

    /// The view redraws the still things only when they changed: a quiet
    /// beach costs nothing, even while the crabs walk across it.
    func testTheVersionMovesOnlyWhenAStillThingChanges() throws {
        var beach = fullBeach(intensity: .flurry)
        XCTAssertEqual(beach.items.count, beach.limit(for: screen, intensity: .flurry))
        var random = Seeded(state: 8)
        var crab: Crab?
        for _ in 0..<(30 * 600) where crab == nil {
            step(&beach, &random, intensity: .flurry)
            crab = beach.crabs.first { $0.age < $0.life - 12 && $0.pause <= 0 }
        }
        let walker = try XCTUnwrap(crab)
        let quiet = beach.version
        var moved = false
        for _ in 0..<150 {
            step(&beach, &random, intensity: .flurry)
            if let now = beach.crabs.first(where: { $0.width == walker.width }), now.x != walker.x { moved = true }
        }
        XCTAssertTrue(moved, "the crab stood still")
        XCTAssertEqual(beach.version, quiet, "a crab does not redraw the castles")

        let target = beach.items[0]
        step(&beach, &random, intensity: .flurry, obstacles: [stripe(in: target)])
        XCTAssertGreaterThan(beach.version, quiet, "an item fell")
    }

    // MARK: Crabs

    /// A crab comes out of the sand, scuttles sideways at its own pace, stops
    /// now and then, turns back, never leaves the screen, and goes under the
    /// sand again when its time is up.
    func testCrabsScuttleAcrossTheSandThenGoBackUnderIt() throws {
        var beach = Beach(petHeight: cat)
        var random = Seeded(state: 21)
        var first: Crab?
        for _ in 0..<(30 * 60) where first == nil {
            step(&beach, &random)
            first = beach.crabs.first
        }
        let crab = try XCTUnwrap(first, "no crab came out in a minute")
        XCTAssertLessThan(crab.visibility, 0.25, "it comes out of the sand, it does not pop up")
        XCTAssertLessThan(crab.width, cat * 0.4, "a crab is small")

        var last = crab.x, travelled: CGFloat = 0
        var heading = crab.heading
        var paused = false, turned = false, gone = false
        for _ in 0..<(30 * 75) {
            step(&beach, &random)
            guard let now = beach.crabs.first(where: { $0.width == crab.width }) else {
                gone = true
                break
            }
            XCTAssertLessThanOrEqual(abs(now.x - last), crab.pace / 30 + 0.001, "it ran")
            travelled += abs(now.x - last)
            last = now.x
            if now.pause > 0 { paused = true }
            if now.heading != heading { turned = true }
            heading = now.heading
            XCTAssertGreaterThanOrEqual(now.span.lowerBound, 0, "it walked off the left edge")
            XCTAssertLessThanOrEqual(now.span.upperBound, screen.width, "it walked off the right edge")
        }
        XCTAssertTrue(gone, "the crab never went back under the sand")
        XCTAssertGreaterThan(travelled, crab.width * 3, "it never walked")
        XCTAssertTrue(paused, "it never stopped")
        XCTAssertTrue(turned, "it never turned back")
    }

    /// A crab stays out of the sand only so long, and shows less and less of
    /// itself as it goes under.
    func testACrabSinksIntoTheSandWhenItsTimeIsUp() {
        var crab = Crab(x: 100, heading: 1, life: 30, width: 16, pace: 20)
        XCTAssertEqual(crab.visibility, 0, accuracy: 0.001)
        crab.age = Crab.emergeTime
        XCTAssertEqual(crab.visibility, 1, accuracy: 0.001)
        XCTAssertTrue(crab.isWalking)
        crab.age = crab.life + Crab.burrowTime / 2
        XCTAssertGreaterThan(crab.visibility, 0)
        XCTAssertLessThan(crab.visibility, 1)
        XCTAssertFalse(crab.isWalking, "a crab going under does not walk")
        XCTAssertFalse(crab.isGone)
        crab.age = crab.life + Crab.burrowTime
        XCTAssertTrue(crab.isGone)
        // At the edge a crab turns back instead of leaving.
        var edge = Crab(x: 5, heading: -1, life: 30, width: 16, pace: 20)
        edge.turnBack(within: 500, margin: 16)
        XCTAssertEqual(edge.x, 16)
        XCTAssertEqual(edge.heading, 1)
    }

    /// The cat, or the pointer, startles the crab it crosses: it runs off a
    /// few body widths away, then dives, and the sand goes up where it went
    /// under.
    func testTheCatStartlesACrabThatRunsBeforeItDives() throws {
        var beach = Beach(petHeight: cat)
        var random = Seeded(state: 21)
        var first: Crab?
        for _ in 0..<(30 * 60) where first == nil {
            step(&beach, &random)
            first = beach.crabs.first
        }
        let crab = try XCTUnwrap(first)
        // A paw coming down on its left side, inside its span.
        let feet = CGRect(x: crab.x - 12, y: screen.height - 30, width: 8, height: 30)
        step(&beach, &random, obstacles: [feet])
        let running = try XCTUnwrap(beach.crabs.first { $0.width == crab.width }, "the crab is gone")
        XCTAssertTrue(running.isFleeing, "the crab did not run")
        XCTAssertEqual(running.heading, 1, "it ran into the paw")

        var dived = false
        var thrown = 0
        for _ in 0..<(30 * 20) {
            thrown += step(&beach, &random).count
            guard let now = beach.crabs.first(where: { $0.width == crab.width }) else {
                dived = true
                break
            }
            XCTAssertGreaterThan(now.x, crab.x, "it did not run away")
        }
        XCTAssertTrue(dived, "the crab never dove")
        XCTAssertGreaterThanOrEqual(thrown, Beach.grainsPerDive, "it went under without a spray")

        // High above the sand, nothing happens to them.
        var calm = Beach(petHeight: cat)
        var other = Seeded(state: 21)
        for _ in 0..<(30 * 60) where calm.crabs.isEmpty { step(&calm, &other) }
        let count = calm.crabs.count
        let hovering = CGRect(x: 0, y: screen.height - 200, width: screen.width, height: 100)
        step(&calm, &other, obstacles: [hovering])
        XCTAssertEqual(calm.crabs.count, count)
    }

    // MARK: Destruction

    /// The cat knocks down the items it crosses, and only those: the others
    /// stand, and the sand of the fallen one goes up.
    func testTheCatKnocksDownTheItemsItCrosses() throws {
        var beach = fullBeach()
        let standing = beach.items
        // A ball and a parasol do not fall where they stand: they are sent off.
        let target = try XCTUnwrap(standing.first { !$0.kind.isSentOff })
        let version = beach.version
        var random = Seeded(state: 7)
        let grains = step(&beach, &random, obstacles: [stripe(in: target)])

        XCTAssertFalse(beach.items.contains { $0.x == target.x }, "the item is still there")
        for other in standing where other.x != target.x {
            XCTAssertTrue(beach.items.contains { $0.x == other.x }, "an item it never touched fell")
        }
        XCTAssertGreaterThan(beach.version, version)
        // The sand goes up: from the item's own place, in the sand's own tones.
        XCTAssertGreaterThanOrEqual(grains.filter { target.span.contains($0.x) }.count, 6)
        XCTAssertLessThanOrEqual(grains.count, Beach.grainCap)
        let lowest = beach.crabGround(in: screen)
        for grain in grains {
            XCTAssertEqual(grain.kind, .mote)
            XCTAssertLessThan(grain.velocityY, 0, "a grain must start upward")
            XCTAssertTrue((0..<BeachArt.grainVariants).contains(grain.variant))
            XCTAssertLessThanOrEqual(grain.y, lowest + 0.001)
        }
        // The room left in the air bounds what is thrown.
        var crowded = fullBeach()
        var again = Seeded(state: 7)
        let few = step(&crowded, &again, obstacles: [stripe(in: crowded.items[0])], room: 4)
        XCTAssertLessThanOrEqual(few.count, 4)
    }

    /// Everything on the beach goes when the cat sweeps it: castles and
    /// furniture fall where they stand, the balls and parasols are sent off
    /// and follow within the second, and the crabs run before they dive.
    func testFurnitureFallsLikeCastles() {
        var beach = fullBeach(size: wide, intensity: .blizzard)
        XCTAssertFalse(beach.items.isEmpty)
        var random = Seeded(state: 9)
        let sweep = CGRect(x: 0, y: wide.height - 60, width: wide.width, height: 60)
        let grains = step(&beach, &random, size: wide, intensity: .blizzard, obstacles: [sweep])
        XCTAssertEqual(grains.count, Beach.grainCap, "a stampede throws as much as the air can hold")
        XCTAssertTrue(beach.items.allSatisfy(\.isMoving),
                      "something fell, or stayed up: \(beach.items.map(\.kind))")
        XCTAssertFalse(beach.crabs.contains { $0.isWalking && !$0.isFleeing },
                       "a crab is still walking quietly")

        // A few seconds later, the sand is swept clean.
        for _ in 0..<(30 * 3) {
            step(&beach, &random, size: wide, intensity: .blizzard, obstacles: [sweep])
        }
        XCTAssertTrue(beach.items.allSatisfy(\.isMoving), "the cat left \(beach.items.map(\.kind))")
        XCTAssertFalse(beach.crabs.contains { $0.isWalking && !$0.isFleeing })
    }

    /// A beach hut is not one of the things that leave: the cat or the pointer
    /// takes it down where it stands, in a spray of sand, like a castle.
    func testABeachHutIsTakenDownWhereItStands() throws {
        var (beach, hut) = try beachHolding(.hut)
        var random = Seeded(state: 23)
        let grains = step(&beach, &random, size: wide, intensity: .blizzard,
                           obstacles: [stripe(in: hut, height: wide.height)])
        XCTAssertFalse(beach.items.contains { $0.x == hut.x }, "the hut is still there")
        XCTAssertGreaterThanOrEqual(grains.count, Beach.grainsPerItem.lowerBound,
                                    "a hut goes down without a spray")
    }

    /// The pointer does it too, with the stroke box the view hands over.
    func testThePointerKnocksDownAnItemToo() throws {
        var beach = fullBeach()
        let standing = beach.items
        let target = try XCTUnwrap(standing.first { !$0.kind.isSentOff })
        let radius = WeatherField.pointerRadius
        var random = Seeded(state: 9)
        // A pointer high on the screen, or beside the item, leaves it be.
        let high = CGRect(x: target.x - radius, y: 300, width: radius * 2, height: radius * 2)
        let beside = CGRect(x: target.span.upperBound + 2, y: screen.height - 30, width: 1, height: 20)
        let quiet = step(&beach, &random, obstacles: [high, beside])
        XCTAssertEqual(beach.items.map(\.x), standing.map(\.x))
        XCTAssertTrue(quiet.isEmpty)

        let pointer = CGRect(x: target.x - radius, y: screen.height - 20 - radius,
                             width: radius * 2, height: radius * 2)
        let grains = step(&beach, &random, obstacles: [pointer])
        XCTAssertFalse(beach.items.contains { $0.x == target.x })
        XCTAssertFalse(grains.isEmpty)
    }

    /// A cat that hops high above the sand has its feet off the ground, as
    /// above the spring bed: the items stay.
    func testACatHoppingHighLeavesTheItemsAlone() {
        var beach = fullBeach()
        let standing = beach.items.map(\.x)
        let hovering = CGRect(x: 0, y: screen.height - 200, width: screen.width, height: 100)
        var random = Seeded(state: 3)
        let grains = step(&beach, &random, obstacles: [hovering])
        XCTAssertEqual(beach.items.map(\.x), standing)
        XCTAssertTrue(grains.isEmpty)
    }

    /// On a big cat's beach an item can be taller than the reach of a hop:
    /// touching its upper part knocks it down, and passing above does not.
    func testATallItemFallsToATouchOnItsUpperPart() throws {
        var beach = fullBeach(petHeight: 150, intensity: .storm)
        let castles = beach.items.filter { !$0.kind.isSentOff }
        let tallest = try XCTUnwrap(castles.max { $0.height < $1.height })
        XCTAssertGreaterThan(tallest.height, WeatherField.trailReach, "no item taller than a hop")

        var random = Seeded(state: 4)
        let above = CGRect(x: tallest.x - 2, y: screen.height - tallest.height - 20, width: 4, height: 8)
        step(&beach, &random, intensity: .storm, obstacles: [above])
        XCTAssertTrue(beach.items.contains { $0.x == tallest.x }, "it fell to a touch above it")

        let touch = CGRect(x: tallest.x - 2, y: screen.height - tallest.height + 2, width: 4, height: 8)
        step(&beach, &random, intensity: .storm, obstacles: [touch])
        XCTAssertFalse(beach.items.contains { $0.x == tallest.x })
    }

    /// Nothing is raised where the cat stands: an item built under it would
    /// fall before anyone had seen it, and throw sand for nothing. A cat as
    /// wide as the screen leaves no room at all, for an item or for a crab.
    func testNothingRisesUnderTheCat() {
        var crowded = Beach(petHeight: cat)
        let everywhere = CGRect(x: 0, y: screen.height - 50, width: screen.width, height: 50)
        let grains = run(&crowded, seconds: 10 * 60, intensity: .blizzard, obstacles: [everywhere])
        XCTAssertTrue(grains.isEmpty, "something rose under the cat and fell at once")
        XCTAssertTrue(crowded.items.isEmpty)
        XCTAssertTrue(crowded.crabs.isEmpty)

        // Beside the cat the beach is built as usual, and keeps clear of it.
        var beside = Beach(petHeight: cat)
        let feet = CGRect(x: 300, y: screen.height - 50, width: 200, height: 50)
        run(&beside, seconds: 20 * 60, intensity: .blizzard, obstacles: [feet])
        XCTAssertGreaterThan(beside.items.count, 3, "the rest of the beach is built")
        for item in beside.items {
            XCTAssertFalse(item.span.lowerBound <= feet.maxX && feet.minX <= item.span.upperBound,
                           "an item stands where the cat is")
        }
    }

    // MARK: What a touched thing does

    /// A beach that holds at least one item of `kind`, and that item: the
    /// seeds are tried in turn rather than betting on a single draw.
    private func beachHolding(_ kind: BeachItem.Kind, size: CGSize? = nil,
                              matching matches: (BeachItem) -> Bool = { _ in true })
        throws -> (Beach, BeachItem) {
        let screen = size ?? wide
        for seed in UInt64(0)...20 {
            var beach = Beach(petHeight: cat)
            run(&beach, seconds: 180, size: screen, intensity: .blizzard, seed: seed)
            if let item = beach.items.first(where: { $0.kind == kind && matches($0) }) {
                return (beach, item)
            }
        }
        throw XCTSkip("no \(kind) on the beach after twenty seeds")
    }

    /// A ball turns as it rolls and bursts as it comes to a stop, while a
    /// parasol leaves the sand, turns, and is swallowed by the sand it lands
    /// on.
    func testTheMotionsCarryAnItemWhereItIsDrawn() {
        var ball = BeachItem(kind: .ball, x: 300, width: 20, height: 20, seed: 5)
        ball.age = ball.settleTime
        XCTAssertEqual(ball.drawnX, ball.x)
        XCTAssertEqual(ball.drawnSpin, 0)
        XCTAssertEqual(ball.drawnScale, 1)
        XCTAssertEqual(ball.drawnLift, 0)

        ball.start(.roll(heading: 1, distance: 64))
        XCTAssertTrue(ball.isMoving)
        XCTAssertFalse(ball.isGone)
        ball.motionAge = BeachItem.Motion.rollTime / 2
        XCTAssertGreaterThan(ball.drawnX, ball.x, "the ball did not roll")
        XCTAssertLessThanOrEqual(ball.drawnX, ball.x + 64)
        // One turn per turn of its rim: it rolls without slipping.
        XCTAssertEqual(ball.drawnSpin, (ball.drawnX - ball.x) / (ball.width / 2), accuracy: 0.001)
        XCTAssertEqual(ball.drawnScale, 1, accuracy: 0.001, "it burst before stopping")

        ball.motionAge = BeachItem.Motion.rollTime
        XCTAssertTrue(ball.isGone)
        XCTAssertLessThan(ball.drawnScale, 0.01, "it never burst")

        var parasol = BeachItem(kind: .parasol, x: 300, width: 26, height: 60, seed: 2)
        parasol.age = parasol.settleTime
        parasol.start(.lift(heading: -1, distance: 30))
        parasol.motionAge = BeachItem.Motion.liftTime / 2
        XCTAssertGreaterThan(parasol.drawnLift, parasol.height, "the parasol never left the sand")
        XCTAssertLessThan(parasol.drawnX, parasol.x, "it drifted the wrong way")
        XCTAssertNotEqual(parasol.drawnSpin, 0, "it did not turn")
        XCTAssertEqual(parasol.drawnWidth, parasol.width, accuracy: 0.001, "it shrank in the air")
        XCTAssertEqual(parasol.drawnHeight, parasol.height, accuracy: 0.001)

        parasol.motionAge = BeachItem.Motion.liftTime * 0.95
        XCTAssertLessThan(parasol.drawnHeight, parasol.height * 0.5, "the sand did not take it")
        XCTAssertFalse(parasol.isGone)
        parasol.motionAge = BeachItem.Motion.liftTime
        XCTAssertTrue(parasol.isGone)

        // The tricycle drives off at a steady pace, upright and whole.
        var tricycle = BeachItem(kind: .iceCream, x: 400, width: 100, height: 80, seed: 3)
        tricycle.age = tricycle.settleTime
        tricycle.start(.drive(heading: 1, distance: 300, pace: 300))
        XCTAssertEqual(tricycle.motionProgress, 0)
        tricycle.motionAge = 0.5
        XCTAssertEqual(tricycle.drawnX, 550, accuracy: 0.001, "it does not drive at a steady pace")
        XCTAssertEqual(tricycle.drawnSpin, 0, "it turned over")
        XCTAssertEqual(tricycle.drawnLift, 0, "it left the sand")
        XCTAssertEqual(tricycle.drawnScale, 1, accuracy: 0.001, "it shrank on the way out")
        tricycle.motionAge = 1
        XCTAssertTrue(tricycle.isGone)
    }

    /// A ball the cat crosses rolls away from it instead of bursting on the
    /// spot, and the beach forgets it a moment later.
    func testABallRollsAwayThenBursts() throws {
        var (beach, ball) = try beachHolding(.ball)
        var random = Seeded(state: 11)
        step(&beach, &random, size: wide, intensity: .blizzard,
             obstacles: [stripe(in: ball, height: wide.height)])
        XCTAssertTrue(try XCTUnwrap(beach.items.first { $0.kind == .ball && $0.x == ball.x }).isMoving,
                      "the ball burst where it stood")

        step(&beach, &random, size: wide, intensity: .blizzard)
        let rolling = try XCTUnwrap(beach.items.first { $0.kind == .ball && $0.x == ball.x })
        XCTAssertGreaterThan(rolling.drawnX, ball.x, "it did not roll away")
        XCTAssertNotEqual(rolling.drawnSpin, 0, "it slid instead of rolling")

        // It bursts as it stops, and is gone: the frame that takes it away is
        // handed to the view like the ones that move it.
        var version = beach.version
        for _ in 0..<(Int(BeachItem.Motion.rollTime * 30) + 2) {
            step(&beach, &random, size: wide, intensity: .blizzard)
            guard !beach.items.contains(where: { $0.kind == .ball && $0.x == ball.x }) else {
                version = beach.version
                continue
            }
            XCTAssertGreaterThan(beach.version, version, "the beach kept the ball on screen")
            break
        }
        XCTAssertFalse(beach.items.contains { $0.kind == .ball && $0.x == ball.x },
                       "the ball is still there")
    }

    /// A parasol, a deckchair or a surfboard the cat crosses takes off, spins,
    /// and goes under the sand where it lands, in a spray.
    func testWhatTakesOffFliesAwayAndTheSandSwallowsIt() throws {
        for kind in [BeachItem.Kind.parasol, .deckchair, .surfboard] {
            var (beach, item) = try beachHolding(kind)
            var random = Seeded(state: 13)
            step(&beach, &random, size: wide, intensity: .blizzard,
                 obstacles: [stripe(in: item, height: wide.height)])
            XCTAssertTrue(try XCTUnwrap(beach.items.first { $0.kind == kind && $0.x == item.x }).isMoving,
                          "the \(kind) fell where it stood")

            var highest: CGFloat = 0
            for _ in 0..<Int(BeachItem.Motion.liftTime * 30 / 2) {
                step(&beach, &random, size: wide, intensity: .blizzard)
                if let flying = beach.items.first(where: { $0.kind == kind && $0.x == item.x }) {
                    highest = max(highest, flying.drawnLift)
                }
            }
            XCTAssertGreaterThan(highest, item.height, "the \(kind) never left the sand")

            var grains: [Particle] = []
            for _ in 0..<(Int(BeachItem.Motion.liftTime * 30 / 2) + 10) {
                grains += step(&beach, &random, size: wide, intensity: .blizzard)
            }
            XCTAssertFalse(beach.items.contains { $0.kind == kind && $0.x == item.x },
                           "the \(kind) is still there")
            XCTAssertGreaterThanOrEqual(grains.count, Beach.grainsPerLanding,
                                        "the \(kind) went under without a spray")
            XCTAssertTrue(grains.contains { $0.x > item.span.upperBound },
                          "the spray is where the \(kind) stood, not where it landed")
        }
    }

    /// The ice-cream tricycle drives off at a steady pace, handlebars first
    /// whichever side the cat comes from, and is taken away once it is past
    /// the edge of the screen.
    func testTheTricycleDrivesOffTheScreen() throws {
        // Both ways round: a tricycle rolls on, and never backs away from what
        // came down on it.
        for facing in [CGFloat(-1), 1] {
            var (beach, tricycle) = try beachHolding(.iceCream, size: screen,
                                                     matching: { $0.facing == facing })
            var random = Seeded(state: 19)
            // The paw comes down on its left, where a tricycle facing left
            // would have had to back away.
            step(&beach, &random, obstacles: [stripe(in: tricycle)])
            let leaving = try XCTUnwrap(beach.items.first { $0.kind == .iceCream && $0.x == tricycle.x },
                                        "the tricycle was swept away instead of driving off")
            guard case let .drive(heading, _, _)? = leaving.motion else {
                return XCTFail("the tricycle did not drive off")
            }
            XCTAssertEqual(heading, leaving.facing, "it backed out instead of rolling on")
            XCTAssertEqual(leaving.drawnSpin, 0, "the tricycle turned over")
            XCTAssertEqual(leaving.drawnScale, 1, "the tricycle shrank")

            // It rolls until its whole width is past the edge, one steady step
            // at a time.
            let way = leaving.facing
            let perFrame = tricycle.height * Beach.tricyclePace / 30
            var last = leaving.drawnX
            var frames = 0
            while let now = beach.items.first(where: { $0.kind == .iceCream && $0.x == tricycle.x }) {
                let travelled = (now.drawnX - last) * way
                XCTAssertGreaterThanOrEqual(travelled, 0, "the tricycle went backwards")
                XCTAssertLessThanOrEqual(travelled, perFrame + 0.01, "the tricycle jumped")
                last = now.drawnX
                step(&beach, &random)
                frames += 1
                XCTAssertLessThan(frames, 30 * 30, "the tricycle never left")
            }
            XCTAssertTrue(way > 0 ? last > screen.width - perFrame : last < perFrame,
                          "it was taken away before the edge")
        }
    }

    /// One ice-cream tricycle a screen at most, however long the beach runs.
    func testTheBeachParksOneIceCreamTricycleAtMost() throws {
        var (beach, _) = try beachHolding(.iceCream)
        var random = Seeded(state: 17)
        var most = 0
        for _ in 0..<(30 * 300) {
            step(&beach, &random, size: wide, intensity: .blizzard)
            most = max(most, beach.items.filter { $0.kind == .iceCream }.count)
        }
        XCTAssertEqual(most, 1, "the beach parked \(most) tricycles")
    }

    // MARK: The wave

    /// A desktop switch sends a wave in from one edge, at random. It crosses
    /// the beach once, taking with it whatever it passes, and is gone.
    func testAWaveWashesTheBeachFromOneEdgeToTheOther() throws {
        var beach = fullBeach(intensity: .blizzard)
        XCTAssertNil(beach.wave, "a wave comes only when a desktop changes")
        let standing = beach.items.count
        // What was on the sand and the crabs that were out before it came.
        let planted = beach.items.map { ($0.x, $0.seed) }
        let walking = beach.crabs.map(\.width)
        var random = Seeded(state: 31)
        beach.wash(in: screen, using: &random)
        let wave = try XCTUnwrap(beach.wave)
        XCTAssertTrue(wave.front < 0 || wave.front > screen.width,
                      "it starts outside the screen, not on the sand")
        XCTAssertEqual(abs(wave.pace), screen.width / Beach.waveTime, accuracy: 0.001)

        // Halfway across, the items it has passed are gone or on their way,
        // and those still ahead stand.
        var frames = 0
        let half = screen.width / 2
        while let now = beach.wave, wave.heading > 0 ? now.front < half : now.front > half {
            step(&beach, &random, intensity: .blizzard)
            frames += 1
            XCTAssertLessThan(frames, 30 * 10, "the wave never came")
        }
        let swept = planted.filter { wave.heading > 0 ? $0.0 < half : $0.0 > half }
        XCTAssertFalse(swept.isEmpty, "the wave swept nothing")
        for (x, seed) in swept {
            XCTAssertNil(beach.items.first { $0.x == x && $0.seed == seed && !$0.isMoving },
                         "an item the wave had passed is still standing")
        }

        // It leaves once it is past the far edge, and the beach is bare.
        for _ in 0..<(30 * 12) {
            step(&beach, &random, intensity: .blizzard)
        }
        XCTAssertNil(beach.wave, "the wave never left")
        for (x, seed) in planted {
            XCTAssertFalse(beach.items.contains { $0.x == x && $0.seed == seed && !$0.isMoving },
                           "the wave left an item it had passed standing")
        }
        XCTAssertFalse(beach.crabs.contains { walking.contains($0.width) && $0.isWalking && !$0.isFleeing },
                       "a crab the wave had passed walks on")

        // Then the beach fills again, as it did before.
        for _ in 0..<(30 * 60) {
            step(&beach, &random, intensity: .blizzard)
        }
        XCTAssertGreaterThan(beach.items.count, standing / 2, "the beach never came back")
    }

    /// A wave only starts once: a second desktop switch while it is running
    /// does not stack another one.
    func testTheWaveIsOnlySentOnceAtATime() throws {
        var beach = fullBeach()
        var random = Seeded(state: 33)
        beach.wash(in: screen, using: &random)
        let first = try XCTUnwrap(beach.wave)
        beach.wash(in: screen, using: &random)
        XCTAssertEqual(beach.wave, first)
    }

    // MARK: Through the snow field and the view

    /// The grains of a fallen item come back down into the sand and are gone:
    /// none goes through the floor, none stays.
    func testTheSandOfAFallenItemLandsInTheBeach() throws {
        var field = WeatherField(weather: .beach, bedHeight: 20)
        XCTAssertEqual(field.beach.petHeight, cat, accuracy: 0.001, "the bed is a third of the cat")
        var random = Seeded(state: 6)
        for _ in 0..<(30 * 20 * 60) {
            field.advance(by: 1 / 30, size: screen, intensity: .snow, using: &random)
        }
        XCTAssertFalse(field.beach.items.isEmpty)
        XCTAssertTrue(field.particles.isEmpty, "nothing falls on the beach")

        // Something that falls where it stands: what is sent off throws no sand.
        let target = try XCTUnwrap(field.beach.items.first { !$0.kind.isSentOff })
        field.advance(by: 1 / 30, size: screen, intensity: .snow, obstacles: [stripe(in: target)],
                      using: &random)
        XCTAssertGreaterThanOrEqual(field.motes, 6)
        let lowest = field.beach.crabGround(in: screen)
        var airborne = 0
        for _ in 0..<90 {
            field.advance(by: 1 / 30, size: screen, intensity: .snow, using: &random)
            for grain in field.particles {
                XCTAssertLessThanOrEqual(grain.y, lowest + 0.001, "a grain went into the floor")
            }
            airborne = max(airborne, field.motes)
        }
        XCTAssertGreaterThanOrEqual(airborne, 6)
        XCTAssertEqual(field.motes, 0, "the sand lands and is gone")
    }

    /// A desktop switch sends a wave over the view: it is drawn, it crosses,
    /// and it is gone once it has washed the sand.
    func testADesktopSwitchSendsAWaveOverTheBeach() throws {
        let size = CGSize(width: 900, height: 120)
        let view = WeatherView(frame: CGRect(origin: .zero, size: size), intensity: .snow,
                            weather: .beach, bedHeight: 20)
        let water = try XCTUnwrap(layer(of: view, filledWith: BeachArt.seaWater))
        let foam = try XCTUnwrap(layer(of: view, filledWith: BeachArt.foam))
        for _ in 0..<(30 * 60) { view.advance(by: 1 / 30) }
        XCTAssertNil(water.path, "a wave with no desktop change")
        XCTAssertNil(foam.path)

        view.spaceChanged()
        var sawWater = false, sawFoam = false
        for _ in 0..<(30 * 3) {
            view.advance(by: 1 / 30)
            if let path = water.path, !path.boundingBox.isNull {
                sawWater = true
                XCTAssertGreaterThan(path.boundingBox.height, 10, "the wave is a puddle")
            }
            if let path = foam.path, !path.boundingBox.isNull { sawFoam = true }
        }
        XCTAssertTrue(sawWater, "the wave was never drawn")
        XCTAssertTrue(sawFoam, "the foam was never drawn")
        XCTAssertTrue(water.path?.boundingBox.isNull ?? true, "the wave stayed on the sand")
    }

    private func layer(of view: WeatherView, filledWith colour: CGColor) -> CAShapeLayer? {
        view.layer?.sublayers?.compactMap { $0 as? CAShapeLayer }
            .first { $0.fillColor.map { CFEqual($0, colour) } ?? false }
    }

    /// The view hands the beach to Core Animation: a strip, the items in their
    /// tones, the crabs on the front, and the grains a fallen item throws, as
    /// sprites. Another season wipes it all away.
    func testTheViewDrawsTheBeachThenClearsItForAnotherSeason() throws {
        let size = CGSize(width: 900, height: 120)
        // The kinds come at random, and a beach holds a handful of them: one may have no
        // castle in a minute and a half, so a few beaches are tried.
        var view: WeatherView!
        var shell: CAShapeLayer!
        var sawCrab = false
        for _ in 0..<12 {
            view = WeatherView(frame: CGRect(origin: .zero, size: size), intensity: .snow,
                               weather: .beach, bedHeight: 20)
            shell = try XCTUnwrap(layer(of: view, filledWith: BeachArt.crabShell))
            let sand = try XCTUnwrap(layer(of: view, filledWith: BeachArt.lightSand))
            for _ in 0..<(30 * 100) {
                view.advance(by: 1 / 30)
                if let path = shell.path, !path.boundingBox.isNull { sawCrab = true }
            }
            if !(sand.path?.boundingBox.isNull ?? true) { break }
        }
        XCTAssertTrue(sawCrab, "no crab was ever drawn")

        let floor = try XCTUnwrap(layer(of: view, filledWith: BeachArt.floorSand))
        let strip = try XCTUnwrap(floor.path).boundingBox
        XCTAssertGreaterThanOrEqual(strip.width, size.width)
        XCTAssertEqual(strip.maxY, size.height, accuracy: 0.001)
        XCTAssertLessThan(strip.height, 14.001, "the floor must stay a floor")

        let body = try XCTUnwrap(layer(of: view, filledWith: BeachArt.lightSand))
        let castles = try XCTUnwrap(body.path).boundingBox
        XCTAssertFalse(castles.isNull, "no castle after a minute and a half")
        XCTAssertLessThanOrEqual(castles.height, cat + 0.01, "a castle taller than the cat")
        XCTAssertEqual(floor.frame, view.bounds)
        XCTAssertEqual(view.flakeLayerCount, 0, "nothing falls on the beach")

        // The cat crosses the whole beach: everything goes, the grains fly.
        view.obstacles = [CGRect(x: 0, y: size.height - 40, width: size.width, height: 40)]
        view.advance(by: 1 / 30)
        XCTAssertTrue(try XCTUnwrap(body.path).boundingBox.isNull, "the castles are still drawn")
        let grains = (view.layer?.sublayers ?? []).filter { $0.contents != nil && !$0.isHidden }
        XCTAssertGreaterThan(grains.count, 5)
        for grain in grains {
            XCTAssertLessThan(grain.bounds.width, 6, "a grain is a speck")
            XCTAssertGreaterThan(grain.opacity, 0)
        }
        // The crabs run before they dive: they are drawn a moment longer.
        for _ in 0..<(30 * 3) { view.advance(by: 1 / 30) }
        XCTAssertTrue(try XCTUnwrap(shell.path).boundingBox.isNull, "the crabs are still drawn")

        view.weather = .snow
        XCTAssertNil(floor.path, "the strip stays under another season")
        XCTAssertNil(body.path)
        XCTAssertNil(shell.path)
        view.weather = .beach
        view.obstacles = []
        view.advance(by: 1 / 30)
        XCTAssertNotNil(floor.path, "the strip comes back with the season")
    }
}

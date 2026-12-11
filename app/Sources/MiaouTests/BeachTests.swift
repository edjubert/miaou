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
                      intensity: SnowIntensity = .snow, obstacles: [CGRect] = [],
                      room: Int = Beach.grainCap) -> [Snowflake] {
        beach.advance(by: 1 / 30, size: size ?? screen, intensity: intensity,
                      obstacles: obstacles, room: room, using: &random)
    }

    /// Runs the beach for `seconds`, and returns every grain it threw.
    @discardableResult
    private func run(_ beach: inout Beach, seconds: TimeInterval, size: CGSize? = nil,
                     intensity: SnowIntensity = .snow, seed: UInt64 = 42,
                     obstacles: [CGRect] = []) -> [Snowflake] {
        var random = Seeded(state: seed)
        var grains: [Snowflake] = []
        for _ in 0..<Int(seconds * 30) {
            grains += step(&beach, &random, size: size, intensity: intensity, obstacles: obstacles)
        }
        return grains
    }

    /// A beach as full as the step leaves it.
    private func fullBeach(petHeight: CGFloat = 60, size: CGSize? = nil,
                           intensity: SnowIntensity = .snow) -> Beach {
        var beach = Beach(petHeight: petHeight)
        run(&beach, seconds: 20 * 60, size: size, intensity: intensity)
        return beach
    }

    /// The cat's feet on the sand, as narrow as a cat's frame is not: a stripe
    /// inside the item's span, so no neighbour is touched.
    private func stripe(in item: BeachItem) -> CGRect {
        CGRect(x: item.span.lowerBound + 1, y: screen.height - 40, width: 8, height: 40)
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

    /// A beach with a Sandman standing on it, found by trying a few.
    private func beachWithASandman() -> Beach? {
        for seed in 1...40 {
            var beach = Beach(petHeight: cat)
            run(&beach, seconds: 15 * 60, size: wide, intensity: .blizzard, seed: UInt64(seed))
            if beach.items.contains(where: { $0.kind == .sandman }) { return beach }
        }
        return nil
    }

    /// The Sandman scatters a pinch of sand from his outstretched hand every
    /// few seconds, and the beach throws sand on no other occasion.
    func testTheSandmanScattersAPinchOfSand() throws {
        var beach = try XCTUnwrap(beachWithASandman(), "no Sandman on forty beaches")
        let man = try XCTUnwrap(beach.items.first { $0.kind == .sandman })
        var random = Seeded(state: 77)
        var pinches = 0
        let ground = beach.groundLine(in: wide)
        for _ in 0..<(30 * 20) {
            let thrown = step(&beach, &random, size: wide, intensity: .blizzard)
            guard !thrown.isEmpty else { continue }
            pinches += 1
            XCTAssertEqual(thrown.count, Beach.grainsPerSprinkle)
            for grain in thrown {
                XCTAssertEqual(grain.x, man.handX, accuracy: 0.001, "the sand does not leave his hand")
                XCTAssertLessThanOrEqual(grain.y, ground - man.height * BeachItem.handHeight + 0.001)
                XCTAssertGreaterThan(grain.y, ground - man.height * BeachItem.handHeight - 1.001)
                XCTAssertLessThan(grain.velocityY, 0)
            }
        }
        // Every two to four seconds, over twenty.
        XCTAssertGreaterThanOrEqual(pinches, 4)
        XCTAssertLessThanOrEqual(pinches, 10)

        // Nobody scatters sand on a beach without him.
        var empty = Beach(petHeight: cat)
        var other = Seeded(state: 5)
        for _ in 0..<(30 * 20 * 60) {
            let thrown = step(&empty, &other, size: wide, intensity: .blizzard)
            if !thrown.isEmpty {
                XCTAssertTrue(empty.items.contains { $0.kind == .sandman }, "sand from nowhere")
            }
        }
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

    /// The cat, or the pointer, sends the crab it crosses back under the sand,
    /// in a few grains.
    func testTheCatSendsACrabBackUnderTheSand() throws {
        var beach = Beach(petHeight: cat)
        var random = Seeded(state: 21)
        var first: Crab?
        for _ in 0..<(30 * 60) where first == nil {
            step(&beach, &random)
            first = beach.crabs.first
        }
        let crab = try XCTUnwrap(first)
        let feet = CGRect(x: crab.x - 4, y: screen.height - 30, width: 8, height: 30)
        let grains = step(&beach, &random, obstacles: [feet])
        XCTAssertFalse(beach.crabs.contains { $0.width == crab.width }, "the crab is still out")
        XCTAssertGreaterThanOrEqual(grains.count, Beach.grainsPerCrab)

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
    func testTheCatKnocksDownTheItemsItCrosses() {
        var beach = fullBeach()
        let standing = beach.items
        let target = standing[standing.count / 2]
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
            XCTAssertEqual(grain.kind, .puff)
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

    /// Everything on the beach falls the same way, furniture included, and
    /// the crabs go under with it.
    func testFurnitureFallsLikeCastles() {
        var beach = fullBeach(size: wide, intensity: .blizzard)
        XCTAssertFalse(beach.items.isEmpty)
        var random = Seeded(state: 9)
        let sweep = CGRect(x: 0, y: wide.height - 60, width: wide.width, height: 60)
        let grains = step(&beach, &random, size: wide, intensity: .blizzard, obstacles: [sweep])
        XCTAssertTrue(beach.items.isEmpty, "the cat left \(beach.items.map(\.kind))")
        XCTAssertTrue(beach.crabs.isEmpty)
        XCTAssertEqual(grains.count, Beach.grainCap, "a stampede throws as much as the air can hold")
    }

    /// The pointer does it too, with the stroke box the view hands over.
    func testThePointerKnocksDownAnItemToo() {
        var beach = fullBeach()
        let standing = beach.items
        let target = standing[1]
        let radius = SnowField.pointerRadius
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
        let tallest = try XCTUnwrap(beach.items.max { $0.height < $1.height })
        XCTAssertGreaterThan(tallest.height, SnowField.trailReach + 10, "no tall item to test")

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

    // MARK: Through the snow field and the view

    /// The grains of a fallen item come back down into the sand and are gone:
    /// none goes through the floor, none stays.
    func testTheSandOfAFallenItemLandsInTheBeach() {
        var field = SnowField(weather: .beach, bedHeight: 20)
        XCTAssertEqual(field.beach.petHeight, cat, accuracy: 0.001, "the bed is a third of the cat")
        var random = Seeded(state: 6)
        for _ in 0..<(30 * 20 * 60) {
            field.advance(by: 1 / 30, size: screen, intensity: .snow, using: &random)
        }
        XCTAssertFalse(field.beach.items.isEmpty)
        // Nothing falls on the beach. A Sandman, if there is one, scatters a
        // pinch now and then, which is all there can be in the air.
        XCTAssertLessThanOrEqual(field.flakes.count, Beach.grainsPerSprinkle)

        let target = field.beach.items[0]
        field.advance(by: 1 / 30, size: screen, intensity: .snow, obstacles: [stripe(in: target)],
                      using: &random)
        XCTAssertGreaterThanOrEqual(field.puffs, 6)
        let lowest = field.beach.crabGround(in: screen)
        var airborne = 0
        var landed = false
        // A pinch from the Sandman is never two seconds from the last, and a
        // grain stays in the air less than a second: once the fallen item's
        // sand is down, the air clears between two pinches.
        for frame in 0..<240 {
            field.advance(by: 1 / 30, size: screen, intensity: .snow, using: &random)
            for grain in field.flakes {
                XCTAssertLessThanOrEqual(grain.y, lowest + 0.001, "a grain went into the floor")
            }
            airborne = max(airborne, field.puffs)
            if frame > 40, field.puffs == 0 { landed = true }
        }
        XCTAssertGreaterThanOrEqual(airborne, 6)
        XCTAssertTrue(landed, "the sand never landed")
    }

    private func layer(of view: SnowView, filledWith colour: CGColor) -> CAShapeLayer? {
        view.layer?.sublayers?.compactMap { $0 as? CAShapeLayer }
            .first { $0.fillColor.map { CFEqual($0, colour) } ?? false }
    }

    /// The view hands the beach to Core Animation: a strip, the items in their
    /// tones, the crabs on the front, and the grains a fallen item throws, as
    /// sprites. Another season wipes it all away.
    func testTheViewDrawsTheBeachThenClearsItForAnotherSeason() throws {
        let size = CGSize(width: 900, height: 120)
        let view = SnowView(frame: CGRect(origin: .zero, size: size), intensity: .snow,
                            weather: .beach, bedHeight: 20)
        let shell = try XCTUnwrap(layer(of: view, filledWith: BeachArt.crabShell))
        var sawCrab = false
        for _ in 0..<(30 * 100) {
            view.advance(by: 1 / 30)
            if let path = shell.path, !path.boundingBox.isNull { sawCrab = true }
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
        XCTAssertLessThanOrEqual(view.flakeLayerCount, Beach.grainsPerSprinkle,
                                 "nothing falls on the beach but a Sandman's pinch")

        // The cat crosses the whole beach: everything goes, the grains fly.
        view.obstacles = [CGRect(x: 0, y: size.height - 40, width: size.width, height: 40)]
        view.advance(by: 1 / 30)
        XCTAssertTrue(try XCTUnwrap(body.path).boundingBox.isNull, "the castles are still drawn")
        XCTAssertTrue(try XCTUnwrap(shell.path).boundingBox.isNull, "the crabs are still drawn")
        let grains = (view.layer?.sublayers ?? []).filter { $0.contents != nil && !$0.isHidden }
        XCTAssertGreaterThan(grains.count, 5)
        for grain in grains {
            XCTAssertLessThan(grain.bounds.width, 6, "a grain is a speck")
            XCTAssertGreaterThan(grain.opacity, 0)
        }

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

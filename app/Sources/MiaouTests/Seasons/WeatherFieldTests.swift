import AppKit
import XCTest
@testable import Miaou

/// The snowfall is pure: these tests drive `WeatherField` with a seeded
/// generator, so density, bounds, accumulation and melt are pinned without
/// a window or a timer.
final class SnowTests: XCTestCase {
    private let screen = CGSize(width: 1512, height: 982)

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

    private func run(_ field: inout WeatherField, seconds: TimeInterval,
                     size: CGSize, intensity: EffectStep, seed: UInt64 = 42,
                     obstacles: [CGRect] = []) {
        var random = Seeded(state: seed)
        let step: CGFloat = 1 / 30
        for _ in 0..<Int(seconds / Double(step)) {
            field.advance(by: step, size: size, intensity: intensity,
                          obstacles: obstacles, using: &random)
        }
    }

    func testStoredIntensityFallsBackToTheReferenceSnowfall() {
        XCTAssertEqual(EffectStep.stored(nil), .snow)
        XCTAssertEqual(EffectStep.stored(0), .snow)
        XCTAssertEqual(EffectStep.stored(9), .snow)
        XCTAssertEqual(EffectStep.stored("2"), .snow)
        XCTAssertEqual(EffectStep.stored(1), .flurry)
        XCTAssertEqual(EffectStep.stored(5), .blizzard)
        XCTAssertEqual(EffectStep.default, .snow)
    }

    /// Rain falls harder and thinner than snow, splashing without a bank.
    func testRainRunsDownAndNeverPilesUp() {
        var field = WeatherField(weather: .rain)
        run(&field, seconds: 20, size: screen, intensity: .snow)
        XCTAssertFalse(field.particles.isEmpty)
        XCTAssertTrue(field.drift.allSatisfy { $0 == 0 }, "rain never settles")
        XCTAssertGreaterThan(field.motes, 0, "a drop that reaches the edge splashes")
        XCTAssertFalse(field.rainRipples.isEmpty, "falling drops make ripples at the edge")
        // A drop is a streak: much thinner than a particle, and faster.
        let radius = field.particles.map(\.radius).max() ?? 0
        XCTAssertLessThanOrEqual(radius, 1.5)
        // The two softest steps stay gentle, the three above scale up.
        XCTAssertLessThan(WeatherField.rainDensity(for: .flurry), 2)
        XCTAssertEqual(WeatherField.rainDensity(for: .snow), 3.4)
        XCTAssertEqual(WeatherField.rainDensity(for: .blizzard),
                       WeatherField.rainDensity(for: .snow))
        // Thinner particles, so the same screen asks for more of them.
        XCTAssertGreaterThan(WeatherField.targetParticles(size: screen, intensity: .snow,
                                                    weather: .rain),
                             WeatherField.targetParticles(size: screen, intensity: .snow))
    }

    /// Touching the ground throws a few droplets that die out: the rain's
    /// little ploc. Nothing joins the bank.
    func testASplashThrowsShortLivedDroplets() {
        var field = WeatherField(weather: .rain)
        var random = Seeded(state: 3)
        field.splash(at: CGPoint(x: 400, y: screen.height), using: &random)
        XCTAssertEqual(field.motes, WeatherField.splashDrops)
        XCTAssertEqual(field.rainRipples.map(\.center), [CGPoint(x: 400, y: screen.height - 3)])
        for _ in 0..<40 {
            field.advance(by: 1 / 60, size: screen, intensity: .snow, using: &random)
        }
        XCTAssertEqual(field.motes, 0, "the splash dies out")
        XCTAssertTrue(field.rainRipples.isEmpty, "the ripple fades out")
        XCTAssertTrue(field.drift.allSatisfy { $0 == 0 }, "a splash leaves nothing")
    }

    func testRainLimitsTheJumpAfterALateFrame() {
        var rain = WeatherField(weather: .rain)
        run(&rain, seconds: 2, size: screen, intensity: .storm)
        var late = rain
        var regularRandom = Seeded(state: 3)
        var lateRandom = regularRandom

        rain.advance(by: 1 / 30, size: screen, intensity: .storm, using: &regularRandom)
        late.advance(by: 0.1, size: screen, intensity: .storm, using: &lateRandom)

        XCTAssertEqual(late.particles.map { CGPoint(x: $0.x, y: $0.y) },
                       rain.particles.map { CGPoint(x: $0.x, y: $0.y) })
    }

    /// Autumn leaves come in five colours, from gold to red, and each one that
    /// reaches the ground lays a row of its own colour on the columns it
    /// covers: the heap accumulates leaves instead of being repainted.
    func testTheAutumnLeavesAreManyColoursAndPileInRows() {
        var field = WeatherField(weather: .leaves)
        run(&field, seconds: 20, size: screen, intensity: .snow)
        let colours = Set(field.particles.filter { $0.kind == .falling }
            .map { abs($0.variant) / 2 })
        XCTAssertGreaterThan(colours.count, 1, "the fall is not all one colour")
        XCTAssertTrue(colours.allSatisfy { (0..<WeatherField.leafColours).contains($0) },
                      "every leaf takes a colour of the palette")
        XCTAssertTrue(field.drift.contains { $0 > 0 }, "the leaves pile up")
        let laid = field.rows.flatMap { $0 }
        XCTAssertFalse(laid.isEmpty, "the bed is laid in rows")
        XCTAssertTrue(laid.allSatisfy { (0..<WeatherField.leafColours).contains($0.tint) })
        XCTAssertGreaterThan(Set(laid.map(\.tint)).count, 1, "the bed is not one tone")
        XCTAssertTrue(laid.allSatisfy { $0.height > 0 && $0.height <= WeatherField.leafCell },
                      "a leaf adds one leaf, and the oldest are eaten away")
        XCTAssertTrue(laid.allSatisfy { (0..<2).contains($0.shape) },
                      "a leaf keeps one of the two shapes of the fall")
        XCTAssertEqual(Set(laid.map(\.shape)).count, 2, "both shapes lie in the bed")
        XCTAssertTrue(field.rows.contains { Set($0.map(\.tint)).count > 1 },
                      "a column stacks rows of different colours")
        for (column, columnRows) in field.rows.enumerated() {
            let total = columnRows.reduce(0) { $0 + $1.height }
            XCTAssertLessThanOrEqual(total, field.ceiling(forColumn: column) + 0.01,
                                     "column \(column) stays under its ceiling")
        }
    }

    /// A leaf is bigger than a petal and falls faster, though it still drifts.
    func testTheLeavesAreBiggerAndFasterThanThePetals() {
        var leaves = WeatherField(weather: .leaves)
        run(&leaves, seconds: 6, size: screen, intensity: .snow)
        var petals = WeatherField(weather: .petals)
        run(&petals, seconds: 6, size: screen, intensity: .snow)
        let falling = { (field: WeatherField) in field.particles.filter { $0.kind == .falling } }
        XCTAssertFalse(falling(leaves).isEmpty)
        XCTAssertFalse(falling(petals).isEmpty)
        let leafRadius = falling(leaves).map(\.radius).reduce(0, +)
            / CGFloat(falling(leaves).count)
        let petalRadius = falling(petals).map(\.radius).reduce(0, +)
            / CGFloat(falling(petals).count)
        XCTAssertGreaterThan(leafRadius, petalRadius, "a leaf is bigger than a petal")
        let leafSpeed = falling(leaves).map(\.fallSpeed).reduce(0, +)
            / CGFloat(falling(leaves).count)
        let petalSpeed = falling(petals).map(\.fallSpeed).reduce(0, +)
            / CGFloat(falling(petals).count)
        XCTAssertGreaterThan(leafSpeed, petalSpeed, "a leaf falls faster than a petal")
    }

    /// The two softest steps only have leaves: rain comes with the third step
    /// and above, like the reference snowfall.
    func testTheLeavesRainOnlyFromTheThirdStep() {
        for step in EffectStep.allCases {
            var field = WeatherField(weather: .leaves)
            run(&field, seconds: 8, size: screen, intensity: step)
            let drops = field.particles.count { $0.kind == .drop }
            if step.rawValue >= EffectStep.snow.rawValue {
                XCTAssertGreaterThan(drops, 0, "step \(step.rawValue) rains")
            } else {
                XCTAssertEqual(drops, 0, "step \(step.rawValue) keeps only leaves")
            }
        }
    }

    /// The leaf bed is its rows, and the cat ploughs it like the snow: what it
    /// crosses goes, rows and drift alike, and the two stay in step.
    func testTheCatPloughsTheLeafBed() {
        var field = WeatherField(weather: .leaves)
        run(&field, seconds: 40, size: screen, intensity: .snow)
        let fullest = field.drift.indices.max { field.drift[$0] < field.drift[$1] } ?? 0
        XCTAssertGreaterThan(field.drift[fullest], 0.5, "the leaves pile up")
        let centre = (CGFloat(fullest) + 0.5) * WeatherField.columnWidth
        let trail = CGRect(x: centre - 40, y: screen.height - 20, width: 80, height: 20)
        run(&field, seconds: 0.4, size: screen, intensity: .snow, obstacles: [trail])
        XCTAssertEqual(field.drift[fullest], 0, accuracy: 0.01, "the cat clears the bed")
        XCTAssertTrue(field.rows[fullest].isEmpty, "and its rows with it")
        for column in field.drift.indices {
            let stacked = field.rows[column].reduce(0) { $0 + $1.height }
            XCTAssertEqual(field.drift[column], stacked, accuracy: 0.01,
                           "rows and drift stay in step")
        }
    }

    /// What the cat sweeps off the bed flies up in the colours of the leaves
    /// it lifted, while a splash only throws water.
    func testASweptLeafKeepsItsColourAndASplashStaysWater() {
        var field = WeatherField(weather: .leaves)
        var random = Seeded(state: 5)
        field.splash(at: CGPoint(x: 100, y: screen.height), using: &random)
        XCTAssertEqual(field.particles.filter { $0.water }.count, WeatherField.splashDrops,
                       "a splash throws water")
        // What the cat lifts dies out in a second, so watch the motes as they
        // are thrown instead of the state left at the end of the run.
        var swept = WeatherField(weather: .leaves)
        var walker = Seeded(state: 9)
        let trail = CGRect(x: 200, y: screen.height - 26, width: 160, height: 26)
        var lifted = Set<Int>()
        let step: CGFloat = 1 / 30
        for _ in 0..<Int(30 / Double(step)) {
            swept.advance(by: step, size: screen, intensity: .snow,
                          obstacles: [trail], using: &walker)
            for mote in swept.particles where mote.kind == .mote && !mote.water {
                lifted.insert(abs(mote.variant))
            }
        }
        XCTAssertFalse(lifted.isEmpty, "the sweep lifts leaves out of the bed")
        XCTAssertTrue(lifted.allSatisfy { $0 < WeatherView.leafVariants },
                      "a lifted leaf keeps a colour of the palette")
    }

    /// Autumn rains on its leaves: a drop plops where it meets the bed, throws
    /// a few droplets and is gone, without joining the bank.
    func testAnAutumnDropPloPsOnWhatItHits() {
        var field = WeatherField(weather: .leaves)
        var random = Seeded(state: 11)
        var plopped = false
        let step: CGFloat = 1 / 30
        for _ in 0..<Int(20 / Double(step)) {
            field.advance(by: step, size: screen, intensity: .snow, using: &random)
            if field.motes > 0 { plopped = true }
        }
        XCTAssertTrue(plopped, "a drop that reaches the ground plops")
        XCTAssertTrue(field.particles.allSatisfy { $0.kind != .drop || $0.y < screen.height },
                      "no drop survives the ground")
    }

    /// The spring bed owes nothing to the snow: the grass grows on its own
    /// clock, and each petal that lands plants a flower where it fell.
    func testPetalsGrowGrassAndPlantFlowers() {
        var field = WeatherField(weather: .petals, bedHeight: 59)
        run(&field, seconds: 20, size: screen, intensity: .snow)
        XCTAssertFalse(field.particles.isEmpty)
        XCTAssertGreaterThan(field.grass, 1.5, "the grass grows without a petal")
        XCTAssertFalse(field.blooms.isEmpty, "the petals plant flowers")
        XCTAssertTrue(field.drift.allSatisfy { $0 == 0 }, "spring keeps no snow bank")
        XCTAssertEqual(field.motes, 0, "petals throw nothing up")
        // The cat mows a gap, and the grass grows back behind it.
        var mowed = WeatherField(weather: .petals, bedHeight: 59)
        run(&mowed, seconds: 40, size: screen, intensity: .snow)
        let before = mowed.grassLeft(at: 400)
        var mowRandom = Seeded(state: 7)
        mowed.advance(by: 1 / 30, size: screen, intensity: .snow,
                      obstacles: [CGRect(x: 380, y: screen.height - 20, width: 40, height: 20)],
                      using: &mowRandom)
        XCTAssertLessThan(mowed.grassLeft(at: 400), before, "the cat cuts the grass")
        var regrowRandom = Seeded(state: 9)
        for _ in 0..<60 {
            mowed.advance(by: 1 / 30, size: screen, intensity: .snow, using: &regrowRandom)
        }
        // The patch heals on the same clock the grass first grew on: slowly.
        let soon = mowed.grassLeft(at: 400)
        XCTAssertGreaterThan(soon, 0, "the grass grows back")
        mowed.advance(by: 0.05, size: screen, intensity: .snow, using: &regrowRandom)
        XCTAssertLessThan(soon, 0.2, "and it takes its time")
        for _ in 0..<(30 * 200) {
            mowed.advance(by: 1 / 30, size: screen, intensity: .snow, using: &regrowRandom)
        }
        XCTAssertGreaterThan(mowed.grassLeft(at: 400), 0.4, "half way after three minutes")
        // The grass stops at the bed height the season asks for.
        run(&field, seconds: 200, size: screen, intensity: .snow)
        XCTAssertLessThanOrEqual(field.grass, 59)
        XCTAssertGreaterThan(field.grass, 25)
    }

    func testLargerRosePetalsTumbleLikeSpringPetalsAndVanishAtTheGround() {
        var spring = WeatherField(weather: .petals)
        var roses = WeatherField(weather: .rosePetals)
        run(&spring, seconds: 20, size: screen, intensity: .snow)
        run(&roses, seconds: 20, size: screen, intensity: .snow)

        XCTAssertFalse(spring.blooms.isEmpty, "some petals reach the ground")
        XCTAssertFalse(roses.particles.isEmpty)
        XCTAssertEqual(roses.particles.map { CGPoint(x: $0.x, y: $0.y) },
                       spring.particles.map { CGPoint(x: $0.x, y: $0.y) })
        XCTAssertEqual(roses.particles.map(\.tumble), spring.particles.map(\.tumble))
        for (rose, petal) in zip(roses.particles, spring.particles) {
            XCTAssertEqual(rose.radius, petal.radius * 1.5, accuracy: 0.001)
        }
        XCTAssertTrue(roses.particles.allSatisfy { $0.kind == .falling && $0.y < screen.height })
        XCTAssertTrue(roses.drift.isEmpty)
        XCTAssertTrue(roses.blooms.isEmpty)
        XCTAssertEqual(roses.grass, 0)
    }

    /// A head on its own floats: its stem is its own thin line, from the
    /// ground up to where the head sits, and it follows the grass under it.
    func testTheStemReachesTheGroundAndStopsAtItsHead() {
        let bloom = WeatherField.Bloom(x: 120, variant: 0, age: 2)
        let tall: CGFloat = 40
        let bottom: CGFloat = 900
        let path = WeatherView.stemPath(blooms: [bloom], tall: tall, bottom: bottom)
        XCTAssertEqual(path.boundingBox.maxY, bottom, accuracy: 0.01,
                       "the stem reaches the ground")
        let head = bottom - WeatherView.stemHeight(bloom: bloom, tall: tall)
        XCTAssertEqual(path.boundingBox.minY, head, accuracy: 0.01,
                       "and stops on its head")
        // Over a mown patch the stem shrinks with the lawn.
        let clipped = WeatherView.stemPath(blooms: [bloom], tall: tall, bottom: bottom,
                                        left: { _ in 0.5 })
        XCTAssertGreaterThan(clipped.boundingBox.minY, head, "a cut stem is shorter")
    }

    func testEachStepIsASupersetOfTheOneBelow() {
        for (step, profile) in EffectStep.allCases.map({ ($0.rawValue, $0.profile) }) {
            guard step > 1, let below = EffectStep(rawValue: step - 1)?.profile else { continue }
            XCTAssertGreaterThan(profile.density, below.density)
            XCTAssertGreaterThanOrEqual(profile.fallSpeed, below.fallSpeed)
            XCTAssertGreaterThanOrEqual(profile.sway, below.sway)
            XCTAssertGreaterThanOrEqual(profile.wind, below.wind)
        }
        // Wind only once the snow reads as a storm.
        XCTAssertEqual(EffectStep.snow.profile.wind, 0)
        XCTAssertGreaterThan(EffectStep.storm.profile.wind, 0)
    }

    func testTargetFlakesFollowTheScreenAndTheStep() {
        let flurry = WeatherField.targetParticles(size: screen, intensity: .flurry)
        let snow = WeatherField.targetParticles(size: screen, intensity: .snow)
        let blizzard = WeatherField.targetParticles(size: screen, intensity: .blizzard)
        XCTAssertLessThan(flurry, snow)
        XCTAssertLessThan(snow, blizzard)
        XCTAssertGreaterThanOrEqual(flurry, 8)
        XCTAssertLessThanOrEqual(blizzard, WeatherField.particleCap)
        // A huge screen still stops at the cap, and a tiny one keeps a few
        // particles so the effect never disappears.
        // A huge screen saturates at the cap instead of asking for thousands.
        let huge = CGSize(width: 8000, height: 4000)
        XCTAssertEqual(WeatherField.targetParticles(size: huge, intensity: .blizzard),
                       WeatherField.particleCap)
        XCTAssertEqual(WeatherField.targetParticles(size: screen, intensity: .blizzard),
                       WeatherField.particleCap)
        XCTAssertGreaterThanOrEqual(WeatherField.targetParticles(size: CGSize(width: 40, height: 30),
                                                           intensity: .flurry), 8)
    }

    func testFlakesFillTheScreenAndStayInsideIt() {
        var field = WeatherField()
        run(&field, seconds: 8, size: screen, intensity: .snow)
        XCTAssertGreaterThan(field.particles.count, 10)
        XCTAssertLessThanOrEqual(field.particles.count,
                                 WeatherField.targetParticles(size: screen, intensity: .snow))
        for particle in field.particles {
            XCTAssertGreaterThanOrEqual(particle.x, -12)
            XCTAssertLessThanOrEqual(particle.x, screen.width + 12)
            XCTAssertGreaterThanOrEqual(particle.y, -12)
            XCTAssertLessThanOrEqual(particle.y, screen.height + 24)
            XCTAssertGreaterThanOrEqual(particle.radius, 1.4)
            XCTAssertLessThanOrEqual(particle.radius, 3.4)
        }
    }

    /// Flakes reach the floor, build a bank, and the bank never grows past
    /// the depth that would hide the Dock.
    func testFlakesLandAndPileUpWithoutOverflowing() {
        var field = WeatherField()
        run(&field, seconds: 40, size: screen, intensity: .blizzard)
        XCTAssertGreaterThan(field.drift.max() ?? 0, 1)
        XCTAssertLessThanOrEqual(field.drift.max() ?? 0, WeatherField.deepestDrift)
        XCTAssertEqual(field.drift.count, Int(ceil(screen.width / WeatherField.columnWidth)))
        XCTAssertTrue(field.drift.allSatisfy { $0 >= 0 && $0 <= WeatherField.deepestDrift })
    }

    func testTheBankMeltsSlowlyAndStopsAtADusting() {
        var field = WeatherField(drift: [CGFloat](repeating: 10, count: 20))
        field.melt(by: 10)
        XCTAssertEqual(field.drift.max() ?? 0, 10 - WeatherField.meltRate * 10, accuracy: 0.001)
        // A dusting stays: the melt never digs under the floor.
        var dusting = WeatherField(drift: [CGFloat](repeating: 0.5, count: 20))
        dusting.melt(by: 600)
        XCTAssertEqual(dusting.drift.max() ?? 0, 0.5, accuracy: 0.001)
    }

    func testTheBankFollowsTheScreenSize() {
        var field = WeatherField()
        run(&field, seconds: 12, size: screen, intensity: .snow)
        let wide = field.drift.count
        run(&field, seconds: 1, size: CGSize(width: 400, height: 300), intensity: .snow)
        XCTAssertEqual(field.drift.count, Int(ceil(400 / WeatherField.columnWidth)))
        XCTAssertLessThan(field.drift.count, wide, "the bank narrows with the screen")
        run(&field, seconds: 1, size: screen, intensity: .snow)
        XCTAssertEqual(field.drift.count, wide, "and widens back")
    }

    func testAnEmptyOrZeroSizedScreenIsHarmless() {
        var field = WeatherField()
        var random = Seeded(state: 3)
        for _ in 0..<10 {
            field.advance(by: 1 / 30, size: .zero, intensity: .blizzard, using: &random)
        }
        XCTAssertTrue(field.particles.isEmpty)
        XCTAssertTrue(field.drift.isEmpty)
        // Negative or huge elapsed times are clamped, not propagated.
        field.advance(by: -5, size: screen, intensity: .blizzard, using: &random)
        field.advance(by: 500, size: screen, intensity: .blizzard, using: &random)
        XCTAssertFalse(field.particles.isEmpty)
    }

    /// The bank covers the columns that hold snow, not the whole screen: a
    /// full-width path drew a hairline across it as soon as one particle landed.
    func testTheBankPathOnlyCoversTheColumnsThatHoldSnow() throws {
        let width = WeatherField.columnWidth
        let single = try XCTUnwrap(WeatherView.bankPath(heights: [0, 0, 2, 0, 0],
                                                     columnWidth: width, bottom: 500))
        XCTAssertEqual(single.boundingBox.width, width, accuracy: 0.001)
        XCTAssertEqual(single.boundingBox.maxY, 500, accuracy: 0.001)
        XCTAssertEqual(single.boundingBox.minY, 498, accuracy: 0.001)
        XCTAssertNil(WeatherView.bankPath(heights: [0, 0, 0, 0], columnWidth: width, bottom: 500))
        XCTAssertNil(WeatherView.bankPath(heights: [], columnWidth: width, bottom: 500))
        let full = try XCTUnwrap(WeatherView.bankPath(heights: [1, 2, 3, 1],
                                                   columnWidth: width, bottom: 500))
        XCTAssertEqual(full.boundingBox.width, 4 * width, accuracy: 0.001)
    }

    /// The cat ploughs the bank it walks through: the snow under its body
    /// is gone, the slope starts at its flanks, and the rest of the bank
    /// keeps its snow.
    func testTheCatClearsTheTrailItWalksThrough() {
        let size = CGSize(width: 1200, height: 700)
        var field = WeatherField()
        run(&field, seconds: 60, size: size, intensity: .blizzard)
        let before = field.drift
        XCTAssertGreaterThan(before.max() ?? 0, 1)
        let body = CGRect(x: 500, y: 620, width: 140, height: 80)
        var random = Seeded(state: 11)
        field.advance(by: 1 / 30, size: size, intensity: .blizzard,
                      obstacles: [body], using: &random)
        let width = WeatherField.columnWidth
        for column in before.indices {
            let x = (CGFloat(column) + 0.5) * width
            if x > body.minX, x < body.maxX {
                XCTAssertEqual(field.drift[column], 0, accuracy: 0.001,
                               "snow left under the cat at x=\(x)")
            }
        }
        // Far from the cat the bank keeps its snow, minus one frame of melt.
        let far = Int(1100 / width)
        XCTAssertGreaterThan(field.drift[far], before[far] * 0.9)
        // The slope: right against the flank the bank is mostly cleared.
        let flank = Int((body.maxX + 2) / width)
        XCTAssertLessThan(field.drift[flank], before[flank] * 0.5)
    }

    /// A cat that hops high above the bank does not plough it.
    func testAHoppingCatLeavesTheBankAlone() {
        let size = CGSize(width: 600, height: 400)
        var field = WeatherField()
        run(&field, seconds: 40, size: size, intensity: .blizzard)
        let before = field.drift
        var random = Seeded(state: 3)
        let hovering = CGRect(x: 200, y: 100, width: 140, height: 80)
        field.advance(by: 1 / 30, size: size, intensity: .blizzard,
                      obstacles: [hovering], using: &random)
        let column = Int(250 / WeatherField.columnWidth)
        XCTAssertGreaterThan(field.drift[column], before[column] * 0.9)
    }

    /// A screen point maps into the display it hits, and nowhere else.
    func testThePointerMapsIntoItsDisplayOnly() {
        let builtIn = CGRect(x: 378, y: -1117, width: 1728, height: 1117)
        XCTAssertEqual(WeatherGeometry.viewPoint(CGPoint(x: 478, y: -10), displayFrame: builtIn),
                       CGPoint(x: 100, y: 10))
        XCTAssertEqual(WeatherGeometry.viewPoint(CGPoint(x: 378, y: -1117), displayFrame: builtIn),
                       CGPoint(x: 0, y: 1117), "the bottom left corner is the bottom of the view")
        XCTAssertNil(WeatherGeometry.viewPoint(CGPoint(x: 100, y: 500), displayFrame: builtIn))
    }

    /// The pointer wipes the bank only where it crosses it: a box near the
    /// bottom clears its columns, the same box high on the screen does not
    /// touch the snow.
    func testThePointerWipesTheBankItCrosses() {
        let size = CGSize(width: 800, height: 600)
        var field = WeatherField()
        run(&field, seconds: 40, size: size, intensity: .blizzard)
        let before = field.drift
        XCTAssertGreaterThan(before.max() ?? 0, 1)
        let radius = WeatherField.pointerRadius
        let onTheBank = CGRect(x: 300 - radius, y: size.height - 20 - radius,
                               width: radius * 2, height: radius * 2)
        var random = Seeded(state: 21)
        field.advance(by: 1 / 30, size: size, intensity: .blizzard,
                      obstacles: [onTheBank], using: &random)
        let width = WeatherField.columnWidth
        for column in before.indices {
            let x = (CGFloat(column) + 0.5) * width
            if x > 300 - radius, x < 300 + radius {
                XCTAssertEqual(field.drift[column], 0, accuracy: 0.001,
                               "the pointer left snow at x=\(x)")
            }
        }
        // The same box high above the bank leaves it alone.
        var high = WeatherField()
        run(&high, seconds: 40, size: size, intensity: .blizzard)
        let untouched = high.drift
        let inTheAir = CGRect(x: 300 - radius, y: 200, width: radius * 2, height: radius * 2)
        high.advance(by: 1 / 30, size: size, intensity: .blizzard,
                     obstacles: [inTheAir], using: &random)
        let column = Int(300 / width)
        XCTAssertGreaterThan(high.drift[column], untouched[column] * 0.9)
    }

    /// Sweeping the bank throws the snow it removes in the air instead of
    /// deleting it, and the bank under the sweep still empties.
    func testASweepThrowsTheSnowInTheAir() throws {
        let size = CGSize(width: 800, height: 600)
        var field = WeatherField()
        run(&field, seconds: 40, size: size, intensity: .blizzard)
        let before = field.drift
        var random = Seeded(state: 5)
        let sweep = CGRect(x: 300, y: 560, width: 60, height: 40)
        field.advance(by: 1 / 30, size: size, intensity: .blizzard,
                      obstacles: [sweep], using: &random)
        XCTAssertGreaterThan(field.motes, 0, "no snow thrown in the air")
        XCTAssertLessThanOrEqual(field.motes, WeatherField.moteCap)
        let mote = try XCTUnwrap(field.particles.first { $0.kind == .mote })
        XCTAssertLessThan(mote.velocityY, 0, "a mote must start upward")
        XCTAssertGreaterThan(mote.life, 0)
        let width = WeatherField.columnWidth
        for column in before.indices {
            let x = (CGFloat(column) + 0.5) * width
            guard x > sweep.minX, x < sweep.maxX else { continue }
            XCTAssertLessThan(field.drift[column], before[column], "the sweep left snow at x=\(x)")
        }
    }

    /// Puffs live their short life, come back down and vanish without
    /// settling into the bank.
    func testPuffsFallBackAndVanish() {
        let size = CGSize(width: 800, height: 600)
        var field = WeatherField()
        run(&field, seconds: 40, size: size, intensity: .blizzard)
        var random = Seeded(state: 6)
        let sweep = CGRect(x: 300, y: 560, width: 60, height: 40)
        field.advance(by: 1 / 30, size: size, intensity: .blizzard,
                      obstacles: [sweep], using: &random)
        XCTAssertGreaterThan(field.motes, 0)
        // A mote thrown at 70 to 190 points per second is back on the ground
        // or out of life well before this.
        run(&field, seconds: 2, size: size, intensity: .flurry, seed: 7)
        XCTAssertEqual(field.motes, 0, "motes never disappear")
    }

    /// A bank at its maximum keeps a relief: every column has its own depth,
    /// so the top never flattens into a bar.
    func testAFullBankKeepsItsRelief() {
        let size = CGSize(width: 1200, height: 700)
        var field = WeatherField()
        run(&field, seconds: 240, size: size, intensity: .blizzard)
        let heights = field.drift
        XCTAssertGreaterThan(heights.max() ?? 0, WeatherField.deepestDrift * 0.6)
        for column in heights.indices {
            XCTAssertLessThanOrEqual(heights[column],
                                     field.ceiling(forColumn: column) + 0.001,
                                     "column \(column) passed its ceiling")
        }
        XCTAssertGreaterThan((heights.max() ?? 0) - (heights.min() ?? 0), 1.5,
                             "a saturated bank should not be flat")
        // The ceiling itself varies from column to column.
        let ceilings = (0..<40).map { field.ceiling(forColumn: $0) }
        XCTAssertGreaterThan((ceilings.max() ?? 0) - (ceilings.min() ?? 0), 1,
                             "the ceiling is the same everywhere")
    }

    /// A desktop switch sinks the bank in a fraction of a second, with no
    /// spray, and shakes the snow still in the air.
    func testChangingDesktopSinksTheBankAndShakesTheAir() {
        let size = CGSize(width: 1200, height: 700)
        var field = WeatherField()
        run(&field, seconds: 60, size: size, intensity: .blizzard)
        let before = field.drift.max() ?? 0
        XCTAssertGreaterThan(before, 1)
        let air = field.particles.filter { $0.kind == .falling }
        XCTAssertGreaterThan(air.count, 10)
        var random = Seeded(state: 13)
        field.dropBank()
        field.shake(using: &random)
        XCTAssertTrue(field.isCollapsing, "the bank must sink, not blink out")
        XCTAssertEqual(field.motes, 0, "a desktop switch must not spray snow")
        let shaken = field.particles.filter { $0.kind == .falling }
        XCTAssertEqual(shaken.count, air.count, "the particles must survive the shake")
        for particle in shaken {
            XCTAssertGreaterThan(abs(particle.shakeX), 0, "a particle was left out of the swirl")
            XCTAssertGreaterThan(particle.shakeY, 0, "the swirl must lift the particles")
        }

        var easing = Seeded(state: 3)
        field.advance(by: WeatherField.collapseDuration / 2, size: size,
                      intensity: .flurry, using: &easing)
        let halfway = field.drift.max() ?? 0
        XCTAssertGreaterThan(halfway, 0.1, "the bank vanished at once")
        XCTAssertLessThan(halfway, before, "the bank did not move")

        run(&field, seconds: 1, size: size, intensity: .flurry)
        XCTAssertFalse(field.isCollapsing)
        XCTAssertLessThan(field.drift.max() ?? 0, 1.5, "the old bank is still there")
    }

    /// The swirl dies out: after a second the particles fall normally again and
    /// the bank starts filling from scratch.
    func testTheSnowGlobeSettlesBack() {
        let size = CGSize(width: 800, height: 600)
        var field = WeatherField()
        run(&field, seconds: 40, size: size, intensity: .blizzard)
        var random = Seeded(state: 17)
        field.dropBank()
        field.shake(using: &random)
        run(&field, seconds: 3, size: size, intensity: .blizzard)
        XCTAssertTrue(field.particles.filter { $0.kind == .falling }
            .allSatisfy { abs($0.shakeX) < 1 && $0.shakeY < 1 },
                      "the swirl never settles")
        XCTAssertGreaterThan(field.drift.max() ?? 0, 0.2, "the bank never comes back")
    }

    func testSnowSettingsReadTheDefaultsWithAReferenceFallback() {
        let defaults = UserDefaults(suiteName: "miaou-test-snow")!
        for key in ["snowEnabled", "snowIntensity", "snowScreens"] {
            defaults.removeObject(forKey: key)
        }
        XCTAssertFalse(SnowSettings.enabled(defaults))
        XCTAssertEqual(SnowSettings.intensity(defaults), .snow)
        XCTAssertEqual(SnowSettings.screens(defaults), .primary)
        defaults.set(true, forKey: "snowEnabled")
        defaults.set(5, forKey: "snowIntensity")
        defaults.set("all", forKey: "snowScreens")
        XCTAssertTrue(SnowSettings.enabled(defaults))
        XCTAssertEqual(SnowSettings.intensity(defaults), .blizzard)
        XCTAssertEqual(SnowSettings.screens(defaults), .all)
        defaults.set("bogus", forKey: "snowScreens")
        defaults.set(42, forKey: "snowIntensity")
        XCTAssertEqual(SnowSettings.screens(defaults), .primary)
        XCTAssertEqual(SnowSettings.intensity(defaults), .snow)
        for key in ["snowEnabled", "snowIntensity", "snowScreens"] {
            defaults.removeObject(forKey: key)
        }
    }

    /// The view hands the field to Core Animation: one sprite per particle,
    /// and a shape layer for the bank. Nothing is CPU-rasterized per frame,
    /// which is what keeps a full screen of snow cheap.
    func testTheViewAttachesASpritePerFlakeAndABank() throws {
        let size = CGSize(width: 600, height: 400)
        let view = WeatherView(frame: CGRect(origin: .zero, size: size), intensity: .blizzard)
        for _ in 0..<450 {
            view.advance(by: 1 / 30)
        }
        XCTAssertGreaterThan(view.flakeLayerCount, 10)
        let sublayers = try XCTUnwrap(view.layer?.sublayers)
        let sprites = sublayers.filter { $0.contents != nil }
        XCTAssertEqual(sprites.count, view.flakeLayerCount)
        for sprite in sprites where !sprite.isHidden {
            XCTAssertGreaterThan(sprite.frame.width, 0)
            XCTAssertGreaterThanOrEqual(sprite.frame.minX, -30)
            XCTAssertLessThanOrEqual(sprite.frame.maxX, size.width + 30)
            XCTAssertGreaterThan(sprite.opacity, 0)
        }
        let bank = try XCTUnwrap(sublayers.compactMap { $0 as? CAShapeLayer }.first)
        XCTAssertNotNil(bank.path, "no bank along the bottom edge")
        XCTAssertEqual(bank.frame, view.bounds)
    }

    func testRainViewDrawsRoundSplashDropletsAndClearsTheRippleOnSeasonChange() throws {
        let size = CGSize(width: 600, height: 400)
        let view = WeatherView(frame: CGRect(origin: .zero, size: size), intensity: .light,
                               weather: .rain)
        view.pointerTouch = CGPoint(x: 300, y: size.height)
        view.advance(by: 1 / 60)

        let layers = try XCTUnwrap(view.layer?.sublayers)
        let sprites = layers.filter { $0.contents != nil && !$0.isHidden }
        XCTAssertEqual(sprites.filter { $0.bounds.width == $0.bounds.height }.count,
                       WeatherField.splashDrops)
        XCTAssertEqual(sprites.filter { $0.bounds.width > $0.bounds.height }.count, 1)

        view.weather = .snow
        XCTAssertTrue(sprites.allSatisfy { $0.superlayer == nil })
    }
}

import AppKit
import XCTest
@testable import Miaou

/// The snowfall is pure: these tests drive `SnowField` with a seeded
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

    private func run(_ field: inout SnowField, seconds: TimeInterval,
                     size: CGSize, intensity: SnowIntensity, seed: UInt64 = 42,
                     scene: SnowScene = .empty) {
        var random = Seeded(state: seed)
        let step: CGFloat = 1 / 30
        for _ in 0..<Int(seconds / Double(step)) {
            field.advance(by: step, size: size, intensity: intensity, scene: scene,
                          using: &random)
        }
    }

    func testStoredIntensityFallsBackToTheReferenceSnowfall() {
        XCTAssertEqual(SnowIntensity.stored(nil), .snow)
        XCTAssertEqual(SnowIntensity.stored(0), .snow)
        XCTAssertEqual(SnowIntensity.stored(9), .snow)
        XCTAssertEqual(SnowIntensity.stored("2"), .snow)
        XCTAssertEqual(SnowIntensity.stored(1), .flurry)
        XCTAssertEqual(SnowIntensity.stored(5), .blizzard)
        XCTAssertEqual(SnowIntensity.default, .snow)
    }

    func testEachStepIsASupersetOfTheOneBelow() {
        for (step, profile) in SnowIntensity.allCases.map({ ($0.rawValue, $0.profile) }) {
            guard step > 1, let below = SnowIntensity(rawValue: step - 1)?.profile else { continue }
            XCTAssertGreaterThan(profile.density, below.density)
            XCTAssertGreaterThanOrEqual(profile.fallSpeed, below.fallSpeed)
            XCTAssertGreaterThanOrEqual(profile.sway, below.sway)
            XCTAssertGreaterThanOrEqual(profile.wind, below.wind)
        }
        // Wind only once the snow reads as a storm.
        XCTAssertEqual(SnowIntensity.snow.profile.wind, 0)
        XCTAssertGreaterThan(SnowIntensity.storm.profile.wind, 0)
    }

    func testTargetFlakesFollowTheScreenAndTheStep() {
        let flurry = SnowField.targetFlakes(size: screen, intensity: .flurry)
        let snow = SnowField.targetFlakes(size: screen, intensity: .snow)
        let blizzard = SnowField.targetFlakes(size: screen, intensity: .blizzard)
        XCTAssertLessThan(flurry, snow)
        XCTAssertLessThan(snow, blizzard)
        XCTAssertGreaterThanOrEqual(flurry, 8)
        XCTAssertLessThanOrEqual(blizzard, SnowField.flakeCap)
        // A huge screen still stops at the cap, and a tiny one keeps a few
        // flakes so the effect never disappears.
        // A huge screen saturates at the cap instead of asking for thousands.
        let huge = CGSize(width: 8000, height: 4000)
        XCTAssertEqual(SnowField.targetFlakes(size: huge, intensity: .blizzard),
                       SnowField.flakeCap)
        XCTAssertEqual(SnowField.targetFlakes(size: screen, intensity: .blizzard),
                       SnowField.flakeCap)
        XCTAssertGreaterThanOrEqual(SnowField.targetFlakes(size: CGSize(width: 40, height: 30),
                                                           intensity: .flurry), 8)
    }

    func testFlakesFillTheScreenAndStayInsideIt() {
        var field = SnowField()
        run(&field, seconds: 8, size: screen, intensity: .snow)
        XCTAssertGreaterThan(field.flakes.count, 10)
        XCTAssertLessThanOrEqual(field.flakes.count,
                                 SnowField.targetFlakes(size: screen, intensity: .snow))
        for flake in field.flakes {
            XCTAssertGreaterThanOrEqual(flake.x, -12)
            XCTAssertLessThanOrEqual(flake.x, screen.width + 12)
            XCTAssertGreaterThanOrEqual(flake.y, -12)
            XCTAssertLessThanOrEqual(flake.y, screen.height + 24)
            XCTAssertGreaterThanOrEqual(flake.radius, 1.4)
            XCTAssertLessThanOrEqual(flake.radius, 3.4)
        }
    }

    /// Flakes reach the floor, build a bank, and the bank never grows past
    /// the depth that would hide the Dock.
    func testFlakesLandAndPileUpWithoutOverflowing() {
        var field = SnowField()
        run(&field, seconds: 40, size: screen, intensity: .blizzard)
        XCTAssertGreaterThan(field.drift.max() ?? 0, 1)
        XCTAssertLessThanOrEqual(field.drift.max() ?? 0, SnowField.deepestDrift)
        XCTAssertEqual(field.drift.count, Int(ceil(screen.width / SnowField.columnWidth)))
        XCTAssertTrue(field.drift.allSatisfy { $0 >= 0 && $0 <= SnowField.deepestDrift })
    }

    func testTheBankMeltsSlowlyAndStopsAtADusting() {
        var field = SnowField(drift: [CGFloat](repeating: 10, count: 20))
        field.melt(by: 10)
        XCTAssertEqual(field.drift.max() ?? 0, 10 - SnowField.meltRate * 10, accuracy: 0.001)
        // A dusting stays: the melt never digs under the floor.
        var dusting = SnowField(drift: [CGFloat](repeating: 0.5, count: 20))
        dusting.melt(by: 600)
        XCTAssertEqual(dusting.drift.max() ?? 0, 0.5, accuracy: 0.001)
    }

    func testTheBankFollowsTheScreenSize() {
        var field = SnowField()
        run(&field, seconds: 12, size: screen, intensity: .snow)
        let wide = field.drift.count
        run(&field, seconds: 1, size: CGSize(width: 400, height: 300), intensity: .snow)
        XCTAssertEqual(field.drift.count, Int(ceil(400 / SnowField.columnWidth)))
        XCTAssertLessThan(field.drift.count, wide, "the bank narrows with the screen")
        run(&field, seconds: 1, size: screen, intensity: .snow)
        XCTAssertEqual(field.drift.count, wide, "and widens back")
    }

    func testAnEmptyOrZeroSizedScreenIsHarmless() {
        var field = SnowField()
        var random = Seeded(state: 3)
        for _ in 0..<10 {
            field.advance(by: 1 / 30, size: .zero, intensity: .blizzard, using: &random)
        }
        XCTAssertTrue(field.flakes.isEmpty)
        XCTAssertTrue(field.drift.isEmpty)
        // Negative or huge elapsed times are clamped, not propagated.
        field.advance(by: -5, size: screen, intensity: .blizzard, using: &random)
        field.advance(by: 500, size: screen, intensity: .blizzard, using: &random)
        XCTAssertFalse(field.flakes.isEmpty)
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
        defaults.set("both", forKey: "snowScreens")
        XCTAssertTrue(SnowSettings.enabled(defaults))
        XCTAssertEqual(SnowSettings.intensity(defaults), .blizzard)
        XCTAssertEqual(SnowSettings.screens(defaults), .both)
        defaults.set("bogus", forKey: "snowScreens")
        defaults.set(42, forKey: "snowIntensity")
        XCTAssertEqual(SnowSettings.screens(defaults), .primary)
        XCTAssertEqual(SnowSettings.intensity(defaults), .snow)
        for key in ["snowEnabled", "snowIntensity", "snowScreens"] {
            defaults.removeObject(forKey: key)
        }
    }

    /// The view hands the field to Core Animation: one sprite per flake and
    /// one shape layer per ledge. Nothing is CPU-rasterized per frame, which
    /// is what keeps a full screen of snow cheap.
    func testTheViewAttachesASpritePerFlakeAndABankPerLedge() throws {
        let size = CGSize(width: 600, height: 400)
        let view = SnowView(frame: CGRect(origin: .zero, size: size), pixelScale: 1,
                            intensity: .blizzard)
        let ledge = CGRect(x: 40, y: 120, width: 300, height: 0)
        view.scene = SnowScene(surfaces: [SnowSurfaceFrame(id: 9, rect: ledge, maxHeight: 10)])
        for _ in 0..<450 {
            view.advance(by: 1 / 30)
        }
        XCTAssertGreaterThan(view.flakeLayerCount, 10)
        XCTAssertEqual(view.bankLayerCount, 2, "the floor and the window ledge")
        let sublayers = try XCTUnwrap(view.layer?.sublayers)
        let sprites = sublayers.filter { $0.contents != nil }
        XCTAssertEqual(sprites.count, view.flakeLayerCount)
        for sprite in sprites where !sprite.isHidden {
            XCTAssertGreaterThan(sprite.frame.width, 0)
            XCTAssertGreaterThanOrEqual(sprite.frame.minX, -30)
            XCTAssertLessThanOrEqual(sprite.frame.maxX, size.width + 30)
            XCTAssertGreaterThan(sprite.opacity, 0)
        }
        let banks = sublayers.compactMap { $0 as? CAShapeLayer }
        XCTAssertEqual(banks.count, 2)
        for bank in banks {
            XCTAssertNotNil(bank.path, "a ledge without its bank")
            XCTAssertGreaterThan(bank.frame.width, 0)
        }
        // Bank layers stay behind the flakes.
        let bankIndices = sublayers.enumerated().filter { $0.element is CAShapeLayer }.map(\.offset)
        let spriteIndices = sublayers.enumerated().filter { $0.element.contents != nil }.map(\.offset)
        XCTAssertLessThan(bankIndices.max() ?? 0, spriteIndices.min() ?? 0)
    }

    /// A flake settles on the first ledge it crosses, and the ledge carries
    /// its snow when the window moves.
    func testFlakesPileUpOnALedgeAndFollowIt() throws {
        let size = CGSize(width: 800, height: 600)
        let ledge = CGRect(x: -20, y: 200, width: 840, height: 0)
        let scene = SnowScene(surfaces: [SnowSurfaceFrame(id: 9, rect: ledge, maxHeight: 10)])
        var field = SnowField()
        run(&field, seconds: 30, size: size, intensity: .blizzard, scene: scene)
        let window = try XCTUnwrap(field.surfaces.first { $0.id == 9 })
        XCTAssertGreaterThan(window.heights.max() ?? 0, 0.5)
        XCTAssertLessThanOrEqual(window.heights.max() ?? 0, 10)
        XCTAssertEqual(field.drift.max() ?? 0, 0, accuracy: 0.001,
                       "nothing should reach the floor through a full-width ledge")

        let before = window.heights
        let moved = SnowScene(surfaces: [SnowSurfaceFrame(
            id: 9, rect: ledge.offsetBy(dx: 60, dy: 40), maxHeight: 10)])
        var random = Seeded(state: 5)
        field.advance(by: 1 / 30, size: size, intensity: .flurry, scene: moved, using: &random)
        let carried = try XCTUnwrap(field.surfaces.first { $0.id == 9 })
        XCTAssertEqual(carried.rect.minY, 240)
        XCTAssertEqual(carried.heights.count, before.count)
        XCTAssertGreaterThan(carried.heights.max() ?? 0, 0.4, "the bank left with its window")
    }

    /// The cat walks through the bank: it clears a trail the width of its
    /// body, with a slope on each side.
    func testTheCatClearsTheTrailItWalksThrough() throws {
        let size = CGSize(width: 800, height: 600)
        var field = SnowField()
        run(&field, seconds: 40, size: size, intensity: .blizzard)
        let before = field.drift
        XCTAssertGreaterThan(before.max() ?? 0, 1)
        let body = CGRect(x: 300, y: 520, width: 100, height: 80)
        var random = Seeded(state: 11)
        field.advance(by: 1 / 30, size: size, intensity: .blizzard,
                      scene: SnowScene(obstacles: [body]), using: &random)
        let width = SnowField.columnWidth
        for column in before.indices {
            let x = (CGFloat(column) + 0.5) * width
            if x > body.minX, x < body.maxX {
                XCTAssertEqual(field.drift[column], 0, accuracy: 0.001, "column under the cat")
            }
        }
        // Far from the cat the bank keeps its snow, minus one frame of melt.
        let far = Int(700 / width)
        XCTAssertGreaterThan(field.drift[far], before[far] * 0.9)
    }

    /// The Dock is a ledge along the bottom, but only when it shows.
    func testTheDockBecomesALedgeOnlyWhenItShows() {
        let screen = CGRect(x: 0, y: 0, width: 1500, height: 900)
        let docked = CGRect(x: 0, y: 70, width: 1500, height: 700)
        XCTAssertEqual(SnowGeometry.dockTop(displayFrame: screen, visibleFrame: docked),
                       900 - 70)
        XCTAssertNil(SnowGeometry.dockTop(displayFrame: screen, visibleFrame: screen),
                     "a hidden Dock leaves no ledge")
        let sideDock = CGRect(x: 80, y: 0, width: 1420, height: 900)
        XCTAssertNil(SnowGeometry.dockTop(displayFrame: screen, visibleFrame: sideDock))
    }

    /// Window bounds come from Core Graphics, whose origin is the top-left of
    /// the main display, while each snow panel spans one display in view
    /// coordinates.
    func testWindowRectsAreConvertedToTheirDisplay() {
        let mainHeight: CGFloat = 1000
        // A display below the main one: its top is 400 points down in Core
        // Graphics coordinates, since the main display is 1000 tall.
        let secondary = CGRect(x: 1500, y: -200, width: 1200, height: 800)
        let window = CGRect(x: 1700, y: 500, width: 400, height: 300)
        XCTAssertEqual(SnowGeometry.viewRect(window, displayFrame: secondary,
                                             mainHeight: mainHeight),
                       CGRect(x: 200, y: 100, width: 400, height: 300))
        let primary = CGRect(x: 0, y: 0, width: 1500, height: 1000)
        let lower = CGRect(x: 100, y: 600, width: 300, height: 200)
        XCTAssertEqual(SnowGeometry.viewRect(lower, displayFrame: primary,
                                             mainHeight: mainHeight),
                       lower)
    }
}

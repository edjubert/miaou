import AppKit
import XCTest
@testable import Miaou

/// The snow counters: who cleared what, and how much fell. The field stays
/// pure, so these tests drive it with a seeded generator like the snow
/// tests do, and read the counters it accumulated.
final class SnowStatsTests: XCTestCase {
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
                     size: CGSize, intensity: EffectStep, seed: UInt64 = 42) {
        var random = Seeded(state: seed)
        let step: CGFloat = 1 / 30
        for _ in 0..<Int(seconds / Double(step)) {
            field.advance(by: step, size: size, intensity: intensity, using: &random)
        }
    }

    /// A bank to clear: snow piles up first, so there is something to count.
    private func snowyField(size: CGSize = CGSize(width: 800, height: 600)) -> WeatherField {
        var field = WeatherField()
        run(&field, seconds: 40, size: size, intensity: .blizzard)
        XCTAssertGreaterThan(field.drift.max() ?? 0, 1, "the bank must exist first")
        return field
    }

    /// The cat's footprint credits the cat, and nobody else.
    func testTheCatCreditsItsOwnCounter() {
        let size = CGSize(width: 800, height: 600)
        var field = snowyField(size: size)
        let before = field.collectStats()
        var random = Seeded(state: 11)
        let body = CGRect(x: 300, y: size.height - 40, width: 140, height: 40)
        field.advance(by: 1 / 30, size: size, intensity: .blizzard,
                      obstacles: [body], using: &random)
        let delta = field.collectStats()
        XCTAssertGreaterThan(delta.cat, 0, "the cat cleared snow")
        XCTAssertEqual(delta.pointer, 0, "the pointer did not move")
        XCTAssertGreaterThan(before.fallen, 0, "the first run counted the fallen snow")
    }

    /// The cleaned counters read a width of bank: ten columns fully crossed
    /// count their full width, and the ramp columns at the flanks count the
    /// share of their snow the sweep took.
    func testTheCatCountsTheWidthItCrosses() {
        let size = CGSize(width: 600, height: 400)
        var field = WeatherField(drift: [CGFloat](repeating: 10, count: 100))
        _ = field.collectStats()
        var random = Seeded(state: 3)
        let column = WeatherField.columnWidth
        // A footprint over columns 10 to 19, reaching the bottom edge.
        let body = CGRect(x: 10 * column, y: size.height - 30,
                          width: 10 * column, height: 30)
        field.advance(by: 1 / 30, size: size, intensity: .flurry,
                      obstacles: [body], using: &random)
        let delta = field.collectStats()
        // Ten full columns, then two ramp columns at 70% and two at 10%.
        let expected = 10 * column + 2 * column * 0.7 + 2 * column * 0.1
        XCTAssertEqual(delta.cat, expected, accuracy: 0.001)
        XCTAssertEqual(delta.pointer, 0)
    }

    /// The pointer's stroke credits the pointer, and not the cat.
    func testThePointerCreditsItsOwnCounter() {
        let size = CGSize(width: 800, height: 600)
        var field = snowyField(size: size)
        _ = field.collectStats()
        var random = Seeded(state: 21)
        let radius = WeatherField.pointerRadius
        let stroke = CGRect(x: 300 - radius, y: size.height - 20 - radius,
                            width: radius * 2, height: radius * 2)
        field.advance(by: 1 / 30, size: size, intensity: .blizzard,
                      pointerObstacles: [stroke], using: &random)
        let delta = field.collectStats()
        XCTAssertGreaterThan(delta.pointer, 0, "the pointer wiped the bank")
        XCTAssertEqual(delta.cat, 0, "the cat stayed away")
    }

    /// The slow thaw credits the automatic counter, weighted by the share
    /// of each column's snow it took, down to the dusting.
    func testTheMeltCreditsTheAutomaticCounter() {
        var field = WeatherField(drift: [CGFloat](repeating: 10, count: 20))
        field.melt(by: 10)
        let delta = field.collectStats()
        // Each column lost 0.8 of its 10 points: 8% of its width.
        let expected = 20 * WeatherField.columnWidth * 0.08
        XCTAssertEqual(delta.automatic, expected, accuracy: 0.001)
        XCTAssertEqual(delta.cat, 0)
        XCTAssertEqual(delta.pointer, 0)
        // A dusting stays: nothing below the floor is counted as cleared.
        var dusting = WeatherField(drift: [CGFloat](repeating: 0.5, count: 20))
        dusting.melt(by: 600)
        XCTAssertEqual(dusting.collectStats().automatic, 0, accuracy: 0.001)
    }

    /// A desktop switch sinks the bank: the collapse counts as automatic
    /// clearing, not as the cat's work.
    func testTheCollapsingBankCreditsTheAutomaticCounter() {
        let size = CGSize(width: 800, height: 600)
        var field = snowyField(size: size)
        _ = field.collectStats()
        field.dropBank()
        var random = Seeded(state: 13)
        field.advance(by: WeatherField.collapseDuration, size: size,
                      intensity: .flurry, using: &random)
        let delta = field.collectStats()
        XCTAssertGreaterThan(delta.automatic, 0, "the sinking bank was cleared")
        XCTAssertEqual(delta.cat, 0)
        XCTAssertEqual(delta.pointer, 0)
    }

    /// Snow that lands counts as fallen, averaged over the screen's
    /// columns the way a forecast reads centimeters per square meter,
    /// not summed over every column.
    func testTheFallenSnowIsCounted() {
        var field = WeatherField()
        run(&field, seconds: 20, size: screen, intensity: .snow)
        let delta = field.collectStats()
        XCTAssertGreaterThan(delta.fallen, 0, "flakes landed and were counted")
        // Everything that landed was counted, and only the melt and the
        // sweeps took some back off the bank: the average covers what
        // stands on average, and stays far below the sum over columns.
        let columns = max(1, CGFloat(field.drift.count))
        let standing = field.drift.reduce(0, +)
        XCTAssertGreaterThanOrEqual(delta.fallen, standing / columns)
        XCTAssertLessThan(delta.fallen, standing)
    }

    /// Collecting hands the counters over and zeroes them, so a view can
    /// persist them without counting twice.
    func testCollectStatsZeroesTheCounters() {
        var field = WeatherField()
        run(&field, seconds: 10, size: screen, intensity: .snow)
        let first = field.collectStats()
        XCTAssertFalse(first.isEmpty)
        let second = field.collectStats()
        XCTAssertTrue(second.isEmpty, "collected counters do not come back")
    }

    /// Only snow is counted: the leaf bed the cat ploughs owes nothing to
    /// the snow counters.
    func testTheLeafBedKeepsTheSnowCountersAtZero() {
        let size = CGSize(width: 800, height: 600)
        var field = WeatherField(weather: .leaves)
        run(&field, seconds: 40, size: size, intensity: .snow)
        var random = Seeded(state: 5)
        let trail = CGRect(x: 200, y: size.height - 26, width: 160, height: 26)
        field.advance(by: 1 / 30, size: size, intensity: .snow,
                      obstacles: [trail], using: &random)
        XCTAssertTrue(field.collectStats().isEmpty, "leaves are not snow")
    }

    /// The scale comes from the screen's physical width: crossing a screen
    /// counts its real width in meters. Unknown or absurd physical sizes
    /// fall back to one millimeter per point.
    func testTheScaleFollowsThePhysicalScreen() {
        // A 1512-point-wide laptop panel, 340 mm wide in real life.
        let scale = SnowStats.scale(physicalWidthMM: 340, frameWidthPoints: 1512)
        XCTAssertEqual(1512 * scale, 0.34, accuracy: 0.0001,
                       "crossing the screen counts its physical width")
        XCTAssertEqual(SnowStats.scale(physicalWidthMM: 0, frameWidthPoints: 1512),
                       SnowStats.fallbackMetersPerPoint)
        XCTAssertEqual(SnowStats.scale(physicalWidthMM: 340, frameWidthPoints: 0),
                       SnowStats.fallbackMetersPerPoint)
        XCTAssertEqual(SnowStats.scale(physicalWidthMM: 100_000, frameWidthPoints: 1512),
                       SnowStats.fallbackMetersPerPoint)
        XCTAssertEqual(SnowStats.fallbackMetersPerPoint, 0.001, accuracy: 0.0000001)
    }

    /// The store accumulates deltas converted at each screen's scale,
    /// persists them to its file, and resets.
    func testTheStoreAccumulatesAndPersists() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("miaou-snow-stats-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        let store = SnowStatsStore(fileURL: url)
        let scale = 0.001
        store.add(SnowStats.Delta(cat: 150, pointer: 30, automatic: 12, fallen: 400),
                  scale: scale)
        store.add(SnowStats.Delta(cat: 50, fallen: 100), scale: scale)
        store.add(.init(), scale: scale)
        XCTAssertEqual(store.totals.catMeters, 0.2, accuracy: 0.0001)
        XCTAssertEqual(store.totals.pointerMeters, 0.03, accuracy: 0.0001)
        XCTAssertEqual(store.totals.autoMeters, 0.012, accuracy: 0.0001)
        // The fallen counter keeps centimeters: points times scale times 100.
        XCTAssertEqual(store.totals.fallenCm, 50, accuracy: 0.001)
        // A fresh store reads the persisted file back.
        XCTAssertEqual(SnowStatsStore(fileURL: url).totals, store.totals)
        store.reset()
        XCTAssertEqual(store.totals, SnowStatsStore.Totals())
        XCTAssertEqual(SnowStatsStore(fileURL: url).totals, SnowStatsStore.Totals())
    }
}

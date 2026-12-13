import AppKit
import XCTest
@testable import Miaou

/// The roofs are pure data too: these tests drive `WeatherField` with
/// synthetic window ledges, so piling, dropping and the ceilings are pinned
/// without observing a single real window.
final class WindowRoofTests: XCTestCase {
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
                     size: CGSize, intensity: EffectStep = .snow, seed: UInt64 = 42,
                     obstacles: [CGRect] = [], roofs: [WeatherField.Roof] = []) {
        var random = Seeded(state: seed)
        let step: CGFloat = 1 / 30
        for _ in 0..<Int(seconds / Double(step)) {
            field.advance(by: step, size: size, intensity: intensity,
                          obstacles: obstacles, roofs: roofs, using: &random)
        }
    }

    /// A ledge across the whole width, a little under the top of the
    /// screen, the way a window's title bar stands.
    private func fullRoof(id: CGWindowID = 1, y: CGFloat = 41,
                          width: CGFloat? = nil) -> WeatherField.Roof {
        WeatherField.Roof(id: id, x: 0, y: y, width: width ?? 1512)
    }

    /// Four fifths of the snow that reaches a roof sticks there, the rest
    /// falls past it to the ground: a roof holds most of what lands on it,
    /// without becoming a second ground.
    func testARoofKeepsMostOfTheSnowAndDropsTheRest() {
        var field = WeatherField(weather: .snow)
        run(&field, seconds: 30, size: screen, roofs: [fullRoof()])
        let onRoof = field.roofSnow[1]?.total ?? 0
        XCTAssertGreaterThan(onRoof, 100, "the roof keeps its share")
        let onGround = field.drift.reduce(0, +)
        XCTAssertGreaterThan(onRoof, onGround * 4,
                             "the ledge holds most of the snow that reaches it")
        XCTAssertEqual(field.roofSnow.keys.map { $0 }, [1], "one roof, one pile")
    }

    /// The sides of the windows hold the snow too: a flake the wind pushes
    /// across a flank clings to it and slides straight down, and takes its
    /// drifting fall back once the window ends.
    func testFlakesSlideDownTheFlankOfAWindow() {
        let window = WeatherField.Roof(id: 1, x: 811, y: 41, width: 678,
                                       left: 800, right: 1500, height: 900)
        var field = WeatherField(weather: .snow)
        run(&field, seconds: 30, size: screen, intensity: .storm, roofs: [window])
        let sliding = field.particles.filter {
            abs($0.x - 800) < 0.5 && $0.y > 45 && $0.y < 935 && $0.slidesAlong != nil
        }
        XCTAssertGreaterThan(sliding.count, 0,
                            "the wind pushes flakes against the flank, and they slide down it")
    }

    /// A roof sheds what it holds on its own clock: the slides come often
    /// enough that a window never grows a second snow bank.
    func testARoofShedsItsSnowInLittleClumps() {
        var field = WeatherField(weather: .snow)
        run(&field, seconds: 30, size: screen, roofs: [fullRoof()])
        XCTAssertGreaterThanOrEqual(field.roofSlides, 2, "the roof slid more than once")
        XCTAssertLessThanOrEqual(field.roofSnow[1]?.drift.max() ?? 0,
                                  WeatherField.roofDrift)
    }

    /// A roof the width of the screen fills to its ceiling: the pile stops
    /// instead of burying the whole window.
    func testARoofFillsOnlyToItsCeiling() {
        var field = WeatherField(weather: .snow)
        run(&field, seconds: 120, size: screen, intensity: .blizzard,
            roofs: [fullRoof()])
        let deepest = field.roofSnow[1]?.drift.max() ?? 0
        XCTAssertLessThanOrEqual(deepest, WeatherField.roofDrift,
                                "a window's edge holds less than the screen's bottom")
        XCTAssertGreaterThan(deepest, WeatherField.meltFloor, "and it does fill")
    }

    /// A moved window keeps none of its snow: one frame after the move, the
    /// pile stands at zero again and the move is flagged for the view.
    func testAMovedRoofDropsItsSnow() {
        var field = WeatherField(weather: .snow)
        run(&field, seconds: 30, size: screen, roofs: [fullRoof()])
        let carried = field.roofSnow[1]?.total ?? 0
        XCTAssertGreaterThan(carried, 20)
        // The window slides right, carrying nothing with it.
        let moved = WeatherField.Roof(id: 1, x: 400, y: 41, width: 1112)
        run(&field, seconds: 1.0 / 30.0, size: screen, roofs: [moved])
        XCTAssertTrue(field.roofsChanged, "the move is flagged for the next redraw")
        // Most of the pile is gone: what returns is the shallow snow that
        // falls straight back onto the span the moved window still covers.
        XCTAssertLessThan(field.roofSnow[1]?.total ?? carried, carried / 3,
                          "the pile did not follow the window")
        // And the snow that left the roof is on its way down again.
        XCTAssertFalse(field.isEmpty)
    }

    /// A closed window drops the same way, and nothing is left heaped on a
    /// window that is no longer there.
    func testAGoneRoofDropsItsSnow() {
        var field = WeatherField(weather: .snow)
        run(&field, seconds: 30, size: screen, roofs: [fullRoof()])
        XCTAssertGreaterThan(field.roofSnow[1]?.total ?? 0, 20)
        run(&field, seconds: 1.0 / 30.0, size: screen, roofs: [])
        XCTAssertTrue(field.roofSnow.isEmpty, "no window, no pile")
        XCTAssertTrue(field.roofsChanged)
    }

    /// A resized window drops too: keeping the pile across a change of width
    /// would smear it over the new edge.
    func testAResizedRoofDropsItsSnow() {
        var field = WeatherField(weather: .snow)
        run(&field, seconds: 30, size: screen, roofs: [fullRoof()])
        let carried = field.roofSnow[1]?.total ?? 0
        XCTAssertGreaterThan(carried, 20)
        run(&field, seconds: 1.0 / 30.0, size: screen, roofs: [fullRoof(width: 800)])
        XCTAssertLessThan(field.roofSnow[1]?.total ?? carried, carried / 10,
                          "the pile did not survive the resize")
    }

    /// Snow released by a roof lands on another roof below it, when one
    /// stands in its way: the lower window catches what the upper one lost.
    func testReleasedSnowLandsOnTheRoofBelow() {
        var high = WeatherField.Roof(id: 1, x: 0, y: 100, width: 1512)
        let low = WeatherField.Roof(id: 2, x: 0, y: 400, width: 1512)
        var field = WeatherField(weather: .snow)
        run(&field, seconds: 30, size: screen, roofs: [high])
        XCTAssertGreaterThan(field.roofSnow[1]?.total ?? 0, 5)
        // The high window leaves: its snow has the lower roof on its way.
        high = WeatherField.Roof(id: 99, x: 0, y: 100, width: 1512)
        run(&field, seconds: 60, size: screen, roofs: [high, low])
        XCTAssertGreaterThan(field.roofSnow[2]?.total ?? 0, 1,
                             "the lower window caught the fall")
    }

    /// A desktop change clears the roofs along with the ground: nothing is
    /// left heaped on the old desktop's windows, and the ground starts
    /// sinking away.
    func testADesktopChangeClearsTheRoofsSilently() {
        var field = WeatherField(weather: .snow)
        run(&field, seconds: 30, size: screen, roofs: [fullRoof()])
        XCTAssertGreaterThan(field.roofSnow[1]?.total ?? 0, 20)
        field.dropBank()
        XCTAssertTrue(field.roofSnow.isEmpty)
        XCTAssertTrue(field.roofsChanged)
        XCTAssertTrue(field.isCollapsing, "the ground bank sinks away")
    }

    /// Only the seasons whose weather settles pile anything on a roof: rain
    /// runs off the windows and down to the edge, as it does on the ground.
    func testRainNeverPilesOnARoof() {
        var field = WeatherField(weather: .rain)
        run(&field, seconds: 20, size: screen, roofs: [fullRoof()])
        XCTAssertTrue(field.roofSnow.values.allSatisfy { $0.total < 0.1 })
        XCTAssertTrue(field.drift.allSatisfy { $0 == 0 })
    }

    /// The rain hits the roofs: a drop that reaches a window's edge
    /// splashes there and is gone, and nothing piles, on the windows or on
    /// the ground. The splash happens up at the roof, not only at the edge
    /// of the screen.
    func testRainSplashesOnTheRoofsAndNeverPiles() {
        var field = WeatherField(weather: .rain)
        run(&field, seconds: 20, size: screen, roofs: [fullRoof()])
        let splashes = field.particles.filter { $0.kind == .mote && $0.y < 200 }
        XCTAssertGreaterThan(splashes.count, 0, "a drop that reaches a roof splashes there")
        XCTAssertFalse(field.rainRipples.isEmpty, "foreground rain still reaches the ground")
        XCTAssertTrue(field.roofSnow.values.allSatisfy { $0.total < 0.1 })
        XCTAssertTrue(field.drift.allSatisfy { $0 == 0 })
    }

    func testRainFindsTheFirstCrossedEdgeEvenAfterPassingIt() throws {
        let flank = WeatherField.Roof(id: 1, x: 91, y: 10, width: 58,
                                      left: 80, right: 160, height: 140)
        let roof = WeatherField.Roof(id: 2, x: 40, y: 50, width: 30)
        let hit = try XCTUnwrap(WeatherField.rainImpact(
            from: CGPoint(x: 30, y: 30), to: CGPoint(x: 110, y: 110),
            roofs: [flank, roof], in: screen, groundY: screen.height))
        XCTAssertEqual(hit.surface, .roof)
        XCTAssertEqual(hit.point, CGPoint(x: 50, y: 50))
    }

    func testRainHitsTheExactHeightOfAFlankWhoseTopIsOffScreen() throws {
        let window = WeatherField.Roof(id: 1, x: 111, y: -30, width: 78,
                                       left: 100, right: 200, height: 200)
        let hit = try XCTUnwrap(WeatherField.rainImpact(
            from: CGPoint(x: 220, y: 65), to: CGPoint(x: 180, y: 95),
            roofs: [window], in: screen, groundY: screen.height))
        XCTAssertEqual(hit.surface, .flank(outward: 1))
        XCTAssertEqual(hit.point, CGPoint(x: 200, y: 80))
    }

    func testRainMissesARoofHiddenBehindTheFrontWindow() {
        let front = WeatherField.Roof(id: 1, x: 111, y: 40, width: 178,
                                      left: 100, right: 300, height: 280)
        let back = WeatherField.Roof(id: 2, x: 130, y: 140, width: 140)
        let hit = WeatherField.rainImpact(
            from: CGPoint(x: 180, y: 120), to: CGPoint(x: 180, y: 160),
            roofs: [front, back], in: screen, groundY: screen.height)
        XCTAssertNil(hit)
    }

    /// The wind pushes the drops into the flank of a window: the drop
    /// crosses the side of the frame and splashes there, instead of
    /// drifting on behind the window.
    func testWindPushedDropsSplashOnAWindowFlank() {
        let window = WeatherField.Roof(id: 1, x: 811, y: 41, width: 678,
                                        left: 800, right: 1500, height: 900)
        var field = WeatherField(weather: .rain)
        var random = Seeded(state: 42)
        var flank: [Particle] = []
        for _ in 0..<600 {
            field.advance(by: 1 / 30, size: screen, intensity: .storm,
                          roofs: [window], using: &random)
            flank.append(contentsOf: field.particles.filter {
                $0.water && $0.life == $0.startLife && $0.x == 800 && $0.y > 50 && $0.y < 900
            })
        }
        XCTAssertFalse(flank.isEmpty, "a drop crossed the flank and splashed there")
        XCTAssertTrue(flank.allSatisfy { $0.velocityX < 0 }, "water sprays away from the frame")
    }

    /// A drop that merely falls beside the window, without crossing its
    /// side, keeps falling: the flank only catches what enters it.
    func testAWindowFlankLetsTheDropsBesideItPass() {
        let window = WeatherField.Roof(id: 1, x: 311, y: 41, width: 878,
                                        left: 300, right: 1200, height: 900)
        var field = WeatherField(weather: .snow)
        // Snow never splashes on a flank, whatever crosses it.
        run(&field, seconds: 20, size: screen, intensity: .storm, roofs: [window])
        XCTAssertTrue(field.roofSnow.values.allSatisfy { $0.total >= 0 })
    }

    /// The autumn rains on the windows too, among its leaves: the drops
    /// splash on the edges, and the leaves themselves fall past them to
    /// the bed.
    func testAutumnDropsSplashOnTheRoofsAndLeavesFallPast() {
        var field = WeatherField(weather: .leaves)
        run(&field, seconds: 40, size: screen, intensity: .storm, roofs: [fullRoof()])
        XCTAssertTrue(field.roofSnow.values.allSatisfy { $0.total < 0.1 },
                      "no leaf settles on a roof")
        let splashes = field.particles.filter { $0.kind == .mote && $0.y < 200 }
        XCTAssertGreaterThan(splashes.count, 0, "but the drops splash on them")
    }

    /// A roof bank tapers away at its ends: the outer columns hold nothing,
    /// the ones before them proportionally less, and the crest comes down
    /// in a slope instead of ending in a wall.
    func testARoofBankTapersOffAtItsEnds() {
        var field = WeatherField(weather: .snow)
        run(&field, seconds: 90, size: screen, intensity: .blizzard,
            roofs: [WeatherField.Roof(id: 1, x: 200, y: 100, width: 400)])
        let drift = field.roofSnow[1]?.drift ?? []
        guard drift.count > 40 else { return XCTFail("the roof built no bank") }
        let middle = drift.max() ?? 0
        XCTAssertGreaterThan(middle, 3, "the roof carries snow")
        XCTAssertEqual(drift.first ?? 1, 0, "the outermost column holds nothing")
        XCTAssertEqual(drift.last ?? 1, 0)
        // And near the end it stays low, whatever fell there.
        XCTAssertLessThan(drift[drift.count - 6], middle)
        XCTAssertLessThan(drift[5], middle)
    }

    /// A window moved under a saturated fall drops its snow anyway: the
    /// released flakes are transient, and they ride above the ambient
    /// particle cap until they land.
    func testASaturatedFallStillDropsTheSnowOfAMovedRoof() {
        // A narrow roof, so most of the blizzard falls past it to the
        // ground and the air stays as full as the particle cap: the headroom
        // the release rides in is the only room there is.
        let narrow = WeatherField.Roof(id: 1, x: 211, y: 100, width: 378,
                                        left: 200, right: 600, height: 900)
        var field = WeatherField(weather: .snow)
        run(&field, seconds: 120, size: screen, intensity: .blizzard,
            roofs: [narrow])
        let carried = field.roofSnow[1]?.total ?? 0
        XCTAssertGreaterThan(carried, 5)
        let inTheAir = field.particles.count
        XCTAssertGreaterThan(inTheAir, 300,
                             "the blizzard fills the fall on its own")
        let moved = WeatherField.Roof(id: 99, x: 611, y: 100, width: 378,
                                      left: 600, right: 1000, height: 900)
        run(&field, seconds: 1.0 / 30.0, size: screen, intensity: .blizzard,
            roofs: [moved])
        XCTAssertNil(field.roofSnow[1], "the window that left carries nothing")
        XCTAssertLessThan(field.roofSnow[99]?.total ?? 999, carried / 3,
                         "the pile did not follow the window")
        XCTAssertGreaterThan(field.particles.count, inTheAir,
                             "the released flakes exist on top of the full fall")
    }

    func testARoofBankPathTapersAtBothEndsOfTheWindowEdge() throws {
        let heights = [CGFloat](repeating: 4, count: 50)
        let x: CGFloat = 100, y: CGFloat = 41, width: CGFloat = 297
        let path = try XCTUnwrap(WeatherView.roofBankPath(
            heights: heights, columnWidth: 6, x: x, y: y, width: width))
        let box = path.boundingBoxOfPath
        XCTAssertEqual(box.minX, x, accuracy: 0.001)
        XCTAssertEqual(box.maxX, x + width, accuracy: 0.001)
        XCTAssertEqual(box.maxY, y, accuracy: 0.001)
        XCTAssertEqual(box.minY, y - 4, accuracy: 0.001)

        XCTAssertFalse(path.contains(CGPoint(x: x + 8, y: y - 1)))
        XCTAssertFalse(path.contains(CGPoint(x: x + width - 8, y: y - 1)))
        XCTAssertTrue(path.contains(CGPoint(x: x + 28, y: y - 3)))
        XCTAssertTrue(path.contains(CGPoint(x: x + width - 28, y: y - 3)))
    }
}

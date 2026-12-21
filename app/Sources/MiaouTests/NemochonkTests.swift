import XCTest
@testable import Miaou

/// The nemochonk is a glyph like the other two: a reference pose, a periodic
/// cycle of transitions, and a crop that holds every pose. These tests pin
/// the wag, the blink and the clownfish tones.
final class NemochonkTests: XCTestCase {
    private let eyes: [(col: Int, row: Int)] = [(14, 6), (16, 6)]

    private func key(_ cell: (col: Int, row: Int)) -> Int { cell.col * 32 + cell.row }

    /// Applying the transitions in order, then looping back to the first,
    /// must return to state 1: the cycle is exact.
    func testTheCycleIsPeriodic() {
        XCTAssertEqual(Nemochonk.frames.count, Nemochonk.transitions.count + 1)
        var current = Set(Nemochonk.frames[Nemochonk.frames.count - 1].map(key))
        let first = Nemochonk.transitions[0]
        current.subtract(first.remove.map(key))
        current.formUnion(first.add.map(key))
        XCTAssertEqual(current, Set(Nemochonk.frames[1].map(key)),
                       "the first transition closes the cycle")
    }

    /// The fish rests with its eyes closed, on a blink frame inside the cycle.
    func testTheRestFrameIsABlink() {
        let rest = BarPet.nemochonk.restFrame
        XCTAssertGreaterThan(rest, 0)
        XCTAssertLessThan(rest, Nemochonk.frames.count - 1)
        let cells = Set(Nemochonk.frames[rest].map(key))
        for eye in eyes {
            XCTAssertFalse(cells.contains(key(eye)), "the resting fish has its eyes closed")
        }
        XCTAssertFalse(Nemochonk.frames[rest].isEmpty)
    }

    /// The walk cycle keeps only the frames holding both eyes.
    func testTheWalkCycleKeepsOnlyAwakeFrames() {
        let walking = BarPet.nemochonk.walkingFrames
        XCTAssertFalse(walking.isEmpty)
        for frame in walking {
            let cells = Set(Nemochonk.frames[frame].map(key))
            for eye in eyes {
                XCTAssertTrue(cells.contains(key(eye)), "frame \(frame) walks with an eye shut")
            }
        }
        let asleep = Set(0..<Nemochonk.frames.count).subtracting(walking)
        XCTAssertEqual(asleep, [0, 6, 7], "only the departure pose and the two blinks rest")
    }

    /// The tail fan takes three poses over the cycle: up, level and down.
    func testTheTailWagsThroughThreePoses() {
        var tailPoses: [Set<Int>] = []
        for frame in Nemochonk.frames {
            let tail = Set(frame.filter { $0.col <= 3 }.map(key))
            if !tailPoses.contains(tail) { tailPoses.append(tail) }
        }
        XCTAssertEqual(tailPoses.count, 3, "up, level and down")
        let tops = tailPoses.map { pose in pose.map { $0 % 32 }.min()! }
        XCTAssertEqual(Set(tops).count, 3, "each pose sits at its own height")
        // Every pose stays attached to the body's rear edge.
        for pose in tailPoses {
            XCTAssertTrue(pose.contains(key((3, 6))), "the fan stays on the body")
        }
    }

    /// The head keeps the brand ramp, row by row like the cats.
    func testTheHeadKeepsTheBrandRamp() {
        let palette = Nemochonk.palette(colored: true, zombie: false)
        XCTAssertEqual(palette.count, 8, "five ramp tones and three clownfish tones")
        for cell in Nemochonk.headCells {
            XCTAssertEqual(Nemochonk.tone(for: cell), min(4, cell.row * 5 / Nemochonk.gridH),
                           "head cell \(cell.col),\(cell.row)")
        }
    }

    /// The body is orange, the bands white with black caps, the fins edged
    /// in black and the tail margin black.
    func testTheBodyWearsTheClownfishTones() {
        XCTAssertEqual(Nemochonk.tone(for: (11, 4)), Nemochonk.orangeTone, "the filled back")
        XCTAssertEqual(Nemochonk.tone(for: (2, 6)), Nemochonk.orangeTone, "the tail fan")
        for col in [6, 9] {
            XCTAssertEqual(Nemochonk.tone(for: (col, 6)), Nemochonk.whiteTone, "band \(col)")
            XCTAssertEqual(Nemochonk.tone(for: (col, 3)), Nemochonk.blackTone, "cap \(col)")
            XCTAssertEqual(Nemochonk.tone(for: (col, 9)), Nemochonk.blackTone, "cap \(col)")
        }
        XCTAssertEqual(Nemochonk.tone(for: (6, 1)), Nemochonk.blackTone, "the rear dorsal edge")
        XCTAssertEqual(Nemochonk.tone(for: (10, 1)), Nemochonk.blackTone, "the dark front dorsal")
        XCTAssertEqual(Nemochonk.tone(for: (6, 10)), Nemochonk.orangeTone, "the anal fin")
        XCTAssertEqual(Nemochonk.tone(for: (5, 10)), Nemochonk.blackTone, "the anal fin cap")
        XCTAssertEqual(Nemochonk.tone(for: (0, 6)), Nemochonk.blackTone, "the tail margin")
        // In grayscale the clownfish tones desaturate but stay distinct.
        let gray = Nemochonk.palette(colored: false, zombie: false)
        XCTAssertEqual(gray.count, 8)
        XCTAssertNotEqual(gray[Nemochonk.orangeTone], gray[Nemochonk.whiteTone])
    }

    /// Every dot of every pose stays inside the bar crop.
    func testEveryPoseStaysInsideTheBarCrop() {
        let size = CGSize(width: 260, height: 100)
        for frame in 0..<Nemochonk.frames.count {
            for dot in Nemochonk.dotRects(frame: frame, size: size) {
                XCTAssertTrue(CGRect(origin: .zero, size: size).contains(dot.rect),
                              "frame \(frame) dot out of bounds: \(dot.rect)")
                XCTAssertTrue((0..<Nemochonk.palette(colored: true, zombie: false).count)
                    .contains(dot.tone))
            }
        }
    }

    /// The body is solid and the head encloses its interior, so the glass
    /// backdrop fills the head like it does for the cats.
    func testTheSilhouetteEnclosesTheHead() {
        let cells = Set(Nemochonk.cells.map(key))
        let silhouette = Set(Nemochonk.silhouette(Nemochonk.cells).map(key))
        for cell in [(13, 4), (17, 4), (15, 6)] {
            XCTAssertFalse(cells.contains(key(cell)), "the head is hollow at \(cell)")
            XCTAssertTrue(silhouette.contains(key(cell)),
                          "the interior at \(cell.0),\(cell.1) must be enclosed")
        }
        XCTAssertFalse(silhouette.contains(key((17, 10))), "below the fish stays empty")
    }
}

import AppKit
import XCTest
@testable import Miaou

/// The Santa hat hangs on the pet's own dot lattice: these tests pin the
/// cells, the taller crop that gives it room and the palette, so the hat
/// cannot drift off the head or shrink the cat.
final class SantaHatTests: XCTestCase {
    private func key(_ c: (col: Int, row: Int)) -> Int {
        c.col * 32 + c.row
    }

    private func crownRow<P: PetGlyph>(_ pet: P.Type, frame: Int) -> Int {
        P.frames[frame].filter { P.crownColumns.contains($0.col) }.map(\.row).min()!
    }

    func testHatShapeRestsOnTheCrown() {
        let dots = SantaHat.dots(crownRow: 1, crownCol: 17)
        // Six rows, from the brim on the head to the pompom.
        XCTAssertEqual(dots.count, 29)
        XCTAssertEqual(Set(dots.map { "\($0.col),\($0.row)" }).count, dots.count,
                       "no cell carries two tones")
        let byRow = Dictionary(grouping: dots, by: \.row)
        // White brim across the head, then a cone that narrows and leans
        // left, and the pompom on its tip.
        XCTAssertEqual(byRow[3]?.map(\.col), Array(13...21))
        XCTAssertEqual(byRow[3]?.map(\.tone), Array(repeating: .trim, count: 9))
        XCTAssertEqual(byRow[2]?.map(\.col), Array(14...20))
        XCTAssertEqual(byRow[1]?.map(\.col), Array(15...19))
        XCTAssertEqual(byRow[0]?.map(\.col), [15, 16, 17, 18])
        XCTAssertEqual(byRow[-1]?.map(\.col), [15, 16, 17])
        XCTAssertEqual(byRow[-2]?.map(\.col), [15])
        XCTAssertEqual(byRow[-2]?.map(\.tone), [.trim])
        XCTAssertEqual(Set(byRow[-1]?.map(\.tone) ?? []), [.felt])
    }

    /// Every pose of both pets, hat on: the hat hangs from the crown, so
    /// its brim sits two rows down the head and its top three rows above,
    /// and it spreads at most one cell past the ear line.
    func testHatHangsFromTheCrown() {
        func check<P: PetGlyph>(_ pet: P.Type) {
            for index in P.frames.indices {
                let crown = crownRow(pet, frame: index)
                let middle = (P.crownColumns.lowerBound + P.crownColumns.upperBound) / 2
                let dots = SantaHat.dots(crownRow: crown, crownCol: middle)
                XCTAssertEqual(dots.map(\.row).max(), crown + SantaHat.brim,
                               "frame \(index) brim must sit on the head")
                XCTAssertEqual(dots.map(\.row).min(), crown - SantaHat.rise,
                               "frame \(index) top must stay above the head")
                let head = P.crownColumns.lowerBound - 1...P.crownColumns.upperBound + 1
                for dot in dots {
                    XCTAssertTrue(head.contains(dot.col),
                                  "frame \(index) hat dot \(dot.col),\(dot.row) leaves the head")
                }
            }
        }
        check(Chaton.self)
        check(Chonk.self)
    }

    /// The chaton lowers its head for frames 11-20 (eyes closed): the hat
    /// follows it instead of floating one row above.
    func testHatFollowsANoddingHead() {
        XCTAssertEqual(BarPet.chaton.decorationDots(for: Chaton.frames[0], decoration: .santaHat).map(\.row).max(), 3)
        XCTAssertEqual(BarPet.chaton.decorationDots(for: Chaton.frames[14], decoration: .santaHat).map(\.row).max(), 4)
        XCTAssertEqual(BarPet.chaton.decorationDots(for: Chaton.frames[26], decoration: .santaHat).map(\.row).max(), 3)
        // The chonk wakes up: its ears rise, and the hat rises with them.
        XCTAssertEqual(BarPet.chonk.decorationDots(for: Chonk.frames[0], decoration: .santaHat).map(\.row).max(), 3)
        XCTAssertEqual(BarPet.chonk.decorationDots(for: Chonk.frames[16], decoration: .santaHat).map(\.row).max(), 2)
    }

    /// The taller crop keeps the width and the bottom of the bar crop, so
    /// the cat still stands on the same line, only with more headroom.
    func testHatWindowOnlyAddsHeadroom() {
        for pet in BarPet.allCases {
            XCTAssertEqual(pet.hatWindow.width, pet.barWindow.width)
            XCTAssertEqual(pet.hatWindow.maxY, pet.barWindow.maxY)
            XCTAssertEqual(pet.hatWindow.minY, pet.barWindow.minY - CGFloat(SantaHat.rise),
                           accuracy: 0.001)
        }
    }

    /// Dots keep their size with the hat on: the crop grows, the grid
    /// pitch does not.
    func testHatKeepsTheDotSizeOfTheBarCrop() {
        for pet in BarPet.allCases {
            for size in DesktopPetSize.allCases {
                let plain = size.dimensions(for: pet)
                let hatted = size.dimensions(for: pet, decoration: .santaHat)
                XCTAssertGreaterThan(hatted.height, plain.height)
                XCTAssertEqual(hatted.width, plain.width)
                let plainPitch = pet.dotMetrics(size: plain).cell
                let hatPitch = pet.dotMetrics(size: hatted).cell
                XCTAssertEqual(hatPitch, plainPitch, accuracy: 0.001,
                               "\(pet) \(size) shrinks with the hat")
            }
        }
    }

    /// Every hat dot lands inside the pet's view for every frame, on the
    /// same snapped grid as the pet dots.
    func testHatDotsStayInsideTheView() {
        for pet in BarPet.allCases {
            for size in DesktopPetSize.allCases {
                let dimensions = size.dimensions(for: pet, decoration: .santaHat)
                for scale in [CGFloat(0), 1, 2] {
                    for frame in [0, pet.restFrame, pet.frameCount - 1] {
                        let dots = pet.decorationDots(for: frameCells(pet, frame: frame),
                                              decoration: .santaHat)
                        let rects = pet.cellRects(dots.map { (col: $0.col, row: $0.row) },
                                                  size: dimensions, scale: scale,
                                                  window: pet.hatWindow)
                        XCTAssertEqual(rects.count, dots.count)
                        for rect in rects {
                            XCTAssertTrue(CGRect(origin: .zero, size: dimensions).contains(rect),
                                          "\(pet) \(size) scale \(scale) dot out of bounds: \(rect)")
                        }
                    }
                }
            }
        }
    }

    /// Red felt and snow white in color, a gray hat on a gray cat.
    func testHatPaletteFollowsTheColorMode() {
        let felt = SantaHat.color(.felt, colored: true)
            .usingColorSpace(.deviceRGB)!
        XCTAssertGreaterThan(felt.redComponent, felt.greenComponent * 2)
        XCTAssertGreaterThan(felt.redComponent, felt.blueComponent * 2)
        let grayFelt = SantaHat.color(.felt, colored: false).usingColorSpace(.deviceRGB)!
        XCTAssertEqual(grayFelt.redComponent, grayFelt.greenComponent, accuracy: 0.001)
        XCTAssertEqual(grayFelt.greenComponent, grayFelt.blueComponent, accuracy: 0.001)
        for colored in [true, false] {
            let trim = SantaHat.color(.trim, colored: colored).usingColorSpace(.deviceRGB)!
            XCTAssertGreaterThan(trim.redComponent, 0.9, "the trim must stay pale")
        }
    }

    private func frameCells(_ pet: BarPet, frame: Int) -> [(col: Int, row: Int)] {
        switch pet {
        case .chaton: return Chaton.frames[min(max(frame, 0), Chaton.frames.count - 1)]
        case .chonk: return Chonk.frames[min(max(frame, 0), Chonk.frames.count - 1)]
        }
    }
}

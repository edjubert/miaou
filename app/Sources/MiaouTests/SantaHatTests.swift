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
        XCTAssertEqual(dots.count, 15)
        let byRow = Dictionary(grouping: dots, by: \.row)
        // White brim over the ears, red cone, then a tip leaning right.
        XCTAssertEqual(byRow[0]?.map(\.col), Array(14...20))
        XCTAssertEqual(byRow[0]?.map(\.tone), Array(repeating: .trim, count: 7))
        XCTAssertEqual(byRow[-1]?.map(\.col), Array(15...19))
        XCTAssertEqual(byRow[-1]?.map(\.tone), Array(repeating: .felt, count: 5))
        XCTAssertEqual(byRow[-2]?.map(\.col), [18, 19, 20])
        XCTAssertEqual(byRow[-2]?.map(\.tone), [.felt, .felt, .trim])
    }

    /// Every pose of both pets, hat on: no dot of the hat replaces a dot
    /// of the pet, and the brim always sits on the row above the head.
    func testHatNeverHidesThePetAndFollowsTheCrown() {
        func check<P: PetGlyph>(_ pet: P.Type) {
            for (index, frame) in P.frames.enumerated() {
                let cells = Set(frame.map(key))
                let crown = crownRow(pet, frame: index)
                let middle = (P.crownColumns.lowerBound + P.crownColumns.upperBound) / 2
                let dots = SantaHat.dots(crownRow: crown, crownCol: middle)
                for dot in dots {
                    XCTAssertFalse(cells.contains(key((dot.col, dot.row))),
                                   "frame \(index) hat dot \(dot.col),\(dot.row)")
                }
                XCTAssertEqual(dots.map(\.row).max(), crown - 1,
                               "frame \(index) brim must rest on the head")
            }
        }
        check(Chaton.self)
        check(Chonk.self)
    }

    /// The chaton lowers its head for frames 11-20 (eyes closed): the hat
    /// follows it instead of floating one row above.
    func testHatFollowsANoddingHead() {
        XCTAssertEqual(BarPet.chaton.hatDots(for: Chaton.frames[0]).map(\.row).max(), 0)
        XCTAssertEqual(BarPet.chaton.hatDots(for: Chaton.frames[14]).map(\.row).max(), 1)
        XCTAssertEqual(BarPet.chaton.hatDots(for: Chaton.frames[26]).map(\.row).max(), 0)
        // The chonk wakes up: its ears rise, and the hat rises with them.
        XCTAssertEqual(BarPet.chonk.hatDots(for: Chonk.frames[0]).map(\.row).max(), 0)
        XCTAssertEqual(BarPet.chonk.hatDots(for: Chonk.frames[16]).map(\.row).max(), -1)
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
                let hatted = size.dimensions(for: pet, hat: true)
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
                let dimensions = size.dimensions(for: pet, hat: true)
                for scale in [CGFloat(0), 1, 2] {
                    for frame in [0, pet.restFrame, pet.frameCount - 1] {
                        let dots = pet.hatDots(for: frameCells(pet, frame: frame))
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

    /// The hat hangs a few device pixels lower than the pet lattice and
    /// its dots are bolder, without ever growing into one solid block.
    func testHatSitsLowerAndBolderThanThePetLattice() {
        for pet in BarPet.allCases {
            for size in DesktopPetSize.allCases {
                let dimensions = size.dimensions(for: pet, hat: true)
                let dots = pet.hatDots(for: frameCells(pet, frame: 0))
                let cells = dots.map { (col: $0.col, row: $0.row) }
                for scale in [CGFloat(0), 1, 2] {
                    let unit = max(scale, 1)
                    let metrics = pet.dotMetrics(size: dimensions, scale: scale,
                                                 window: pet.hatWindow)
                    let lattice = pet.cellRects(cells, size: dimensions, scale: scale,
                                                window: pet.hatWindow)
                    let hat = SantaHat.rects(lattice, cell: metrics.cell, scale: scale)
                    XCTAssertEqual(hat.count, lattice.count)
                    for (before, after) in zip(lattice, hat) {
                        XCTAssertEqual(after.midX, before.midX, accuracy: 0.001,
                                       "dots grow around their centre")
                        XCTAssertEqual(after.midY - before.midY, SantaHat.drop / unit,
                                       accuracy: 0.001, "the hat sits lower")
                        // Three pixels bolder, capped by one pixel of gap.
                        let boldest = min(before.width + SantaHat.growth / unit,
                                          metrics.cell - 1 / unit)
                        XCTAssertEqual(after.width, boldest, accuracy: 0.001,
                                       "\(pet) \(size) scale \(scale) hat weight")
                        XCTAssertLessThanOrEqual(after.width, metrics.cell - 1 / unit + 0.001,
                                                 "hat dots never merge at \(pet) \(size)")
                    }
                }
            }
        }
        // At the default size of the chaton the three pixels land whole:
        // the dot pitch has just enough slack for them.
        let dimensions = DesktopPetSize.medium.dimensions(for: .chaton, hat: true)
        let dots = BarPet.chaton.hatDots(for: frameCells(.chaton, frame: 0))
        let cells = dots.map { (col: $0.col, row: $0.row) }
        let metrics = BarPet.chaton.dotMetrics(size: dimensions, scale: 2,
                                               window: BarPet.chaton.hatWindow)
        let lattice = BarPet.chaton.cellRects(cells, size: dimensions, scale: 2,
                                              window: BarPet.chaton.hatWindow)
        let hat = SantaHat.rects(lattice, cell: metrics.cell, scale: 2)
        XCTAssertEqual(hat[0].width - lattice[0].width, SantaHat.growth / 2, accuracy: 0.001,
                       "the hat is not three pixels bolder at size M")
    }

    private func frameCells(_ pet: BarPet, frame: Int) -> [(col: Int, row: Int)] {
        switch pet {
        case .chaton: return Chaton.frames[min(max(frame, 0), Chaton.frames.count - 1)]
        case .chonk: return Chonk.frames[min(max(frame, 0), Chonk.frames.count - 1)]
        }
    }
}

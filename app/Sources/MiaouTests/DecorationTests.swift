import XCTest
@testable import Miaou

/// Decorations hang on the pet's grid: above the crown for a hat or a hood,
/// under the paws for a ski. These tests pin the crop each one needs and make
/// sure nothing lands outside it.
final class DecorationTests: XCTestCase {
    private func frameCells(_ pet: BarPet, frame: Int) -> [(col: Int, row: Int)] {
        switch pet {
        case .chaton: return Chaton.frames[min(max(frame, 0), Chaton.frames.count - 1)]
        case .chonk: return Chonk.frames[min(max(frame, 0), Chonk.frames.count - 1)]
        }
    }

    private func frames(_ pet: BarPet) -> [[(col: Int, row: Int)]] {
        switch pet {
        case .chaton: return Chaton.frames
        case .chonk: return Chonk.frames
        }
    }

    private func silhouette(_ pet: BarPet, frame: Int) -> [(col: Int, row: Int)] {
        switch pet {
        case .chaton: return Chaton.silhouettes[min(max(frame, 0), Chaton.frames.count - 1)]
        case .chonk: return Chonk.silhouettes[min(max(frame, 0), Chonk.frames.count - 1)]
        }
    }

    func testTheHatOnlyGrowsTheCropUpward() {
        for pet in BarPet.allCases {
            let window = pet.window(for: .santaHat)
            XCTAssertEqual(window.maxY, pet.barWindow.maxY, "the hat leaves the paws alone")
            XCTAssertEqual(window.minY, pet.barWindow.minY - CGFloat(PetDecoration.santaHat.rise))
            XCTAssertEqual(pet.window(for: .none), pet.barWindow)
        }
    }

    /// The gear sits on the head, on the body and under the paws, so the
    /// crop only grows downward, and ends on the skis.
    func testTheSkiGearGrowsTheCropDownwardOnly() {
        for pet in BarPet.allCases {
            let window = pet.window(for: .skiGear)
            XCTAssertEqual(window.minY, pet.barWindow.minY)
            XCTAssertEqual(window.minX, pet.barWindow.minX)
            XCTAssertEqual(window.maxX, pet.barWindow.maxX)
            XCTAssertEqual(window.maxY - pet.barWindow.maxY, 1.5,
                           "two ski rows replace the half-cell bottom margin")
        }
        XCTAssertEqual(PetDecoration.skiGear.rise, 0)
        XCTAssertEqual(PetDecoration.skiGear.drop, 2)
    }

    /// Every dot of a decoration stays inside the crop the pet asks for, so
    /// nothing is ever clipped by the panel.
    func testTheSkiGearDotsStayInsideTheCrop() {
        for pet in BarPet.allCases {
            for frame in 0..<frames(pet).count {
                let cells = frameCells(pet, frame: frame)
                let window = pet.window(for: .skiGear)
                let width: CGFloat = 280
                let size = CGSize(width: width, height: width * window.height / window.width)
                let dots = pet.decorationDots(for: cells, decoration: .skiGear)
                XCTAssertFalse(dots.isEmpty)
                let rects = pet.cellRects(dots.map { (col: $0.col, row: $0.row) },
                                          size: size, window: window)
                for rect in rects {
                    XCTAssertGreaterThanOrEqual(rect.minX, 0)
                    XCTAssertLessThanOrEqual(rect.maxX, size.width)
                    XCTAssertGreaterThanOrEqual(rect.minY, 0)
                    XCTAssertLessThanOrEqual(rect.maxY, size.height)
                }
            }
        }
    }

    /// The goggles are pale glass framed by a blue rim that closes all the
    /// way round, on the row of the eyes.
    func testTheGogglesAreRimmedAllTheWayRound() {
        let cells = frameCells(.chaton, frame: 0)
        let anchor = BarPet.chaton.decorationAnchor(for: cells)
        let dots = BarPet.chaton.decorationDots(for: cells, decoration: .skiGear)
        let eye = anchor.headRow + SkiGear.goggleDrop
        let col = anchor.headCol
        func tone(_ col: Int, _ row: Int) -> DecorationTone? {
            dots.first { $0.col == col && $0.row == row }?.tone
        }
        for c in (col - 3)...(col + 3) {
            XCTAssertEqual(tone(c, eye - 1), .accent, "rim above the glass")
            XCTAssertEqual(tone(c, eye + 1), .accent, "rim below the glass")
        }
        for c in (col - 2)...(col + 2) {
            XCTAssertEqual(tone(c, eye), .light, "pale glass")
        }
        XCTAssertEqual(tone(col - 3, eye), .accent)
        XCTAssertEqual(tone(col + 3, eye), .accent)
    }

    /// The jumper is one white patch on the chest, solid, with a red
    /// snowflake on it.
    func testTheJumperIsAPatchOnTheChest() {
        for pet in BarPet.allCases {
            let cells = frameCells(pet, frame: 0)
            let anchor = pet.decorationAnchor(for: cells)
            let body = Set(silhouette(pet, frame: 0).map { $0.col * 32 + $0.row })
            let dots = pet.decorationDots(for: cells, decoration: .skiGear)
            let waist = anchor.feetRow - 2
            let top = waist - SkiGear.jumperRows + 1
            // Goggles and ski tips are pale too, but they stay on the head
            // and under the paws.
            let knit = dots.filter {
                $0.tone != .accent && $0.col < anchor.headCol - 4 && $0.row < anchor.feetRow
            }
            XCTAssertEqual(Set(knit.map(\.row)), Set(top...waist), "the patch holds its rows")
            XCTAssertTrue(knit.allSatisfy { body.contains($0.col * 32 + $0.row) },
                          "the knit follows the body")
            let columns = Set(knit.map(\.col)).sorted()
            XCTAssertGreaterThanOrEqual(columns.count, 3)
            XCTAssertLessThanOrEqual(columns.count, SkiGear.jumperWidth)
            XCTAssertEqual(columns.last! - columns.first! + 1, columns.count, "no hole in it")
            XCTAssertEqual(knit.count, columns.count * SkiGear.jumperRows, "a solid patch")
            XCTAssertEqual(knit.filter { $0.tone == .motif }.count, 5, "one snowflake")
            XCTAssertTrue(knit.contains { $0.tone == .light })
        }
    }

    /// The widest run on the reference pose's bottom row sets the stance.
    func testTheStanceComesFromTheRestPose() {
        for pet in BarPet.allCases {
            let standing = pet == .chonk ? 7...22 : 9...20
            for frame in 0..<frames(pet).count {
                let anchor = pet.decorationAnchor(for: frameCells(pet, frame: frame))
                XCTAssertEqual(anchor.feetLeft, standing.lowerBound)
                XCTAssertEqual(anchor.feetRight, standing.upperBound)
            }
        }
    }

    /// The ski clears the chonk's tail throughout its swing.
    func testTheChonkSkiClearsTheTail() {
        let pet = BarPet.chonk
        var groundTailColumns = Set<Int>()
        for frame in 0..<frames(pet).count {
            let cells = frameCells(pet, frame: frame)
            let anchor = pet.decorationAnchor(for: cells)
            let tail = cells.filter { $0.col < 7 }
            groundTailColumns.formUnion(tail.filter { $0.row == anchor.feetRow }.map(\.col))
            let ski = pet.decorationDots(for: cells, decoration: .skiGear)
                .filter { $0.row >= anchor.feetRow }
            XCTAssertTrue(Set(tail.map(\.col)).isDisjoint(with: ski.map(\.col)), "frame \(frame)")
        }
        XCTAssertEqual(groundTailColumns, [2, 3, 4])
    }

    /// Both rows span the paws in every pose, flush with them, and the pale
    /// ends are as thick as the band.
    func testTheSkisSitUnderThePaws() {
        for pet in BarPet.allCases {
            for frame in 0..<frames(pet).count {
                let cells = frameCells(pet, frame: frame)
                let anchor = pet.decorationAnchor(for: cells)
                let ski = pet.decorationDots(for: cells, decoration: .skiGear)
                    .filter { $0.row >= anchor.feetRow }
                let upper = anchor.feetRow + 1
                let lower = anchor.feetRow + 2
                let columns = Array(anchor.feetLeft...anchor.feetRight)
                XCTAssertEqual(Set(ski.map(\.row)), [upper, lower])
                for row in [upper, lower] {
                    let dots = ski.filter { $0.row == row }.sorted { $0.col < $1.col }
                    XCTAssertEqual(dots.map(\.col), columns)
                    let tips = dots.filter { $0.tone == .light }.map(\.col)
                    XCTAssertEqual(tips, [anchor.feetLeft, anchor.feetRight])
                    XCTAssertFalse(dots.contains { $0.tone == .motif })
                }
            }
        }
    }
}

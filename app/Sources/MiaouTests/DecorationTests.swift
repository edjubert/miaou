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
            XCTAssertEqual(window.maxX, pet.barWindow.maxX)
            XCTAssertGreaterThan(window.maxY, pet.barWindow.maxY, "the skis need a row")
        }
        XCTAssertEqual(PetDecoration.skiGear.rise, 0)
        XCTAssertEqual(PetDecoration.skiGear.drop, 1)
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

    /// The skis are as wide as the rest pose's stance, whatever the pose does
    /// with its tail.
    func testTheStanceComesFromTheRestPose() {
        for pet in BarPet.allCases {
            let rest = frames(pet)[0]
            let restFeet = rest.map(\.row).max() ?? 0
            let standing = rest.filter { $0.row == restFeet }.map(\.col)
            for frame in 0..<frames(pet).count {
                let anchor = pet.decorationAnchor(for: frameCells(pet, frame: frame))
                XCTAssertEqual(anchor.feetLeft, standing.min())
                XCTAssertEqual(anchor.feetRight, standing.max())
            }
        }
    }

    /// The chonk drags its tail on the ground line in some poses: the skis
    /// must not stretch or shrink with it.
    func testATailOnTheGroundDoesNotMoveTheSkis() {
        let pet = BarPet.chonk
        let rest = frames(pet)[0]
        let restFeet = rest.map(\.row).max() ?? 0
        let standing = rest.filter { $0.row == restFeet }.map(\.col)
        var shorter = false
        for frame in 0..<frames(pet).count {
            let cells = frameCells(pet, frame: frame)
            let anchor = pet.decorationAnchor(for: cells)
            let plank = pet.decorationDots(for: cells, decoration: .skiGear)
                .filter { $0.row == anchor.feetRow + 1 }
                .map(\.col)
            XCTAssertEqual(plank.min(), standing.min(), "the plank keeps its columns")
            XCTAssertEqual(plank.max(), standing.max(), "the plank keeps its columns")
            shorter = shorter || cells.filter { $0.row == anchor.feetRow }.count < standing.count
        }
        XCTAssertTrue(shorter, "some pose lifts the tail off the ground")
    }

    /// One ski plank as wide as the stance, with a pale tip curled up at
    /// both ends.
    func testTheSkisSitUnderThePaws() {
        for pet in BarPet.allCases {
            let cells = frameCells(pet, frame: 0)
            let anchor = pet.decorationAnchor(for: cells)
            let dots = pet.decorationDots(for: cells, decoration: .skiGear)
            let plank = anchor.feetRow + 1
            let ski = dots.filter { $0.row == plank }
            XCTAssertEqual(ski.map(\.col).min(), anchor.feetLeft)
            XCTAssertEqual(ski.map(\.col).max(), anchor.feetRight)
            XCTAssertTrue(ski.allSatisfy { $0.tone == .accent })
            let tips = dots.filter { $0.row == anchor.feetRow && $0.tone == .light }
            XCTAssertEqual(Set(tips.map(\.col)), [anchor.feetLeft - 1, anchor.feetRight + 1])
            XCTAssertEqual(dots.map(\.row).max(), plank, "nothing lower than the skis")
        }
    }
}

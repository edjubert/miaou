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

    func testTheHatOnlyGrowsTheCropUpward() {
        for pet in BarPet.allCases {
            let window = pet.window(for: .santaHat)
            XCTAssertEqual(window.maxY, pet.barWindow.maxY, "the hat leaves the paws alone")
            XCTAssertEqual(window.minY, pet.barWindow.minY - CGFloat(PetDecoration.santaHat.rise))
            XCTAssertEqual(pet.window(for: .none), pet.barWindow)
        }
    }

    /// The gear lives above the crown: the pet stands on the screen's bottom
    /// edge, so anything under the paws would never be visible.
    func testTheSkiGearGrowsTheCropUpwardOnly() {
        for pet in BarPet.allCases {
            let window = pet.window(for: .skiGear)
            XCTAssertEqual(window.minY, pet.barWindow.minY - CGFloat(PetDecoration.skiGear.rise))
            XCTAssertEqual(window.maxY, pet.barWindow.maxY)
        }
        XCTAssertEqual(PetDecoration.skiGear.rise, 4)
        XCTAssertEqual(PetDecoration.skiGear.drop, 0)
    }

    func testTheSkiGearDotsSitAroundThePet() {
        for pet in BarPet.allCases {
            let cells = frameCells(pet, frame: 0)
            let anchor = pet.decorationAnchor(for: cells)
            let dots = pet.decorationDots(for: cells, decoration: .skiGear)
            XCTAssertFalse(dots.isEmpty)
            // Skis reach the top of the crop, nothing goes under the paws.
            XCTAssertEqual(dots.map(\.row).min(), anchor.headRow - PetDecoration.skiGear.rise)
            // The lowest dot is the goggle band on the eyes.
            XCTAssertEqual(dots.map(\.row).max(), anchor.headRow + SkiGear.goggleDrop)
            XCTAssertTrue(dots.contains { $0.tone == .light })
            XCTAssertTrue(dots.contains { $0.tone == .accent })
            let window = pet.window(for: .skiGear)
            for dot in dots {
                let rects = pet.cellRects([(col: dot.col, row: dot.row)],
                                          size: CGSize(width: 280, height: 280),
                                          scale: 0, window: window)
                XCTAssertEqual(rects.count, 1)
            }
        }
    }

    /// Two skis stand on the shoulder, leaning back over the cat, two
    /// columns apart, each ending on a pale tip.
    func testTwoSkisLeanOverTheShoulder() {
        let cells = frameCells(.chaton, frame: 0)
        let anchor = BarPet.chaton.decorationAnchor(for: cells)
        let dots = BarPet.chaton.decorationDots(for: cells, decoration: .skiGear)
        let tips = dots.filter { $0.tone == .light && $0.row < anchor.headRow }
        XCTAssertEqual(tips.count, 2, "one pale tip per ski")
        XCTAssertEqual(tips.map(\.row).max(), anchor.headRow - PetDecoration.skiGear.rise)
        let skiColumns = Set(dots.filter { $0.row <= anchor.headRow }.map(\.col))
        XCTAssertGreaterThan(skiColumns.count, 2, "the skis lean, they are not one column")
    }
}

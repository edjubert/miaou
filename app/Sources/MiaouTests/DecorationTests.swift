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

    /// A ski sits under the paws, so the crop grows downward too, and the cat
    /// stands one row higher on screen instead of sinking into the ski.
    func testTheSkiGearGrowsTheCropOnBothSides() {
        for pet in BarPet.allCases {
            let window = pet.window(for: .skiGear)
            XCTAssertEqual(window.minY, pet.barWindow.minY - CGFloat(PetDecoration.skiGear.rise))
            XCTAssertEqual(window.maxY, pet.barWindow.maxY + CGFloat(PetDecoration.skiGear.drop))
        }
        XCTAssertEqual(PetDecoration.skiGear.rise, 1)
        XCTAssertEqual(PetDecoration.skiGear.drop, 1)
    }

    func testTheSkiGearDotsSitAroundThePet() {
        for pet in BarPet.allCases {
            let cells = frameCells(pet, frame: 0)
            let anchor = pet.decorationAnchor(for: cells)
            let dots = pet.decorationDots(for: cells, decoration: .skiGear)
            XCTAssertFalse(dots.isEmpty)
            // The hood reaches one row above the head, the ski one row under
            // the paws, and nothing goes past either.
            XCTAssertEqual(dots.map(\.row).min(), anchor.headRow - 1)
            XCTAssertEqual(dots.map(\.row).max(), anchor.feetRow + 1)
            // The goggle band is pale, the rest of the gear is the accent.
            XCTAssertTrue(dots.contains { $0.tone == .light })
            XCTAssertTrue(dots.contains { $0.tone == .accent })
            // Every dot stays inside the crop the size helper reserves.
            let window = pet.window(for: .skiGear)
            for dot in dots {
                let rects = pet.cellRects([(col: dot.col, row: dot.row)], size: CGSize(width: 280, height: 280),
                                          scale: 0, window: window)
                XCTAssertEqual(rects.count, 1)
            }
        }
    }

    /// The ski spans the whole footprint, so it reads as one plank under the
    /// cat rather than a dot or two.
    func testTheSkiIsWiderThanTheCatAndTheHoodWiderThanTheHead() {
        let cells = frameCells(.chaton, frame: 0)
        let anchor = BarPet.chaton.decorationAnchor(for: cells)
        let dots = BarPet.chaton.decorationDots(for: cells, decoration: .skiGear)
        let ski = dots.filter { $0.row == anchor.feetRow + 1 }
        XCTAssertGreaterThan(ski.count, 12)
        // The hood narrows towards the crown, so the widest row sits one
        // cell under it.
        let hood = dots.filter { $0.row == anchor.headRow + 1 }
        XCTAssertGreaterThan(hood.count, 6)
        XCTAssertEqual(hood.map(\.col).min(), anchor.headCol - 4)
        XCTAssertEqual(hood.map(\.col).max(), anchor.headCol + 4)
        // Goggles sit on the eye row, pale, with the strap on both sides.
        let goggles = dots.filter { $0.row == anchor.headRow + SkiGear.goggleDrop }
        XCTAssertTrue(goggles.contains { $0.tone == .light })
        XCTAssertEqual(goggles.filter { $0.tone == .accent }.map(\.col).sorted(),
                       [anchor.headCol - 4, anchor.headCol + 4])
    }
}

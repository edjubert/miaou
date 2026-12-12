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

    /// The umbrella hangs above the crown, so the crop grows upward and the
    /// paws stay put.
    func testTheUmbrellaGrowsTheCropUpwardOnly() {
        for pet in BarPet.allCases {
            let window = pet.window(for: .umbrella)
            XCTAssertEqual(window.minY, pet.barWindow.minY - CGFloat(Umbrella.rise))
            XCTAssertEqual(window.maxY, pet.barWindow.maxY)
            XCTAssertEqual(window.width, pet.barWindow.width)
            for frame in 0..<frames(pet).count {
                let cells = frameCells(pet, frame: frame)
                let dots = pet.decorationDots(for: cells, decoration: .umbrella)
                XCTAssertFalse(dots.isEmpty)
                let width: CGFloat = 280
                let size = CGSize(width: width, height: width * window.height / window.width)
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

    /// The gear sits on the head, on the body and under the paws, so the
    /// crop grows downward, ends on the skis, and widens for their tips.
    func testTheSkiGearGrowsTheCropAroundTheSkis() {
        for pet in BarPet.allCases {
            let window = pet.window(for: .skiGear)
            XCTAssertEqual(window.minY, pet.barWindow.minY)
            XCTAssertEqual(window.minX, pet.barWindow.minX - 1, "one column for the tip")
            XCTAssertEqual(window.maxX, pet.barWindow.maxX + 1, "one column for the tip")
            XCTAssertEqual(window.maxY - pet.barWindow.maxY, 0.5,
                           "one ski row replaces the half-cell bottom margin")
        }
        XCTAssertEqual(PetDecoration.skiGear.rise, 0)
        XCTAssertEqual(PetDecoration.skiGear.drop, 1)
        XCTAssertEqual(PetDecoration.skiGear.reach, 1)
        XCTAssertEqual(PetDecoration.santaHat.reach, 0)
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

    /// The sunglasses are a single black band over the eyes: the frame, the two
    /// lenses and the bridge in one tone, with the nose left bare underneath.
    /// They ask for no room beyond the cat's own crop.
    func testTheSunglassesAreOneBlackBandOverTheEyes() {
        let cells = frameCells(.chaton, frame: 0)
        let anchor = BarPet.chaton.decorationAnchor(for: cells)
        let dots = BarPet.chaton.decorationDots(for: cells, decoration: .sunglasses)
        let eye = anchor.headRow + Sunglasses.eyeDrop
        func at(_ col: Int, _ row: Int) -> DecorationTone? {
            dots.first { $0.col == col && $0.row == row }?.tone
        }
        XCTAssertEqual(at(anchor.headCol - 3, eye - 1), .accent, "the frame over the lenses")
        XCTAssertEqual(at(anchor.headCol, eye - 1), .accent, "all the way across")
        XCTAssertEqual(at(anchor.headCol - 3, eye), .accent, "the left lens")
        XCTAssertEqual(at(anchor.headCol, eye), .accent, "the bridge over the nose")
        XCTAssertEqual(at(anchor.headCol + 3, eye), .accent, "the right lens")
        XCTAssertEqual(at(anchor.headCol - 3, eye + 1), .accent, "the rim under the left lens")
        XCTAssertNil(at(anchor.headCol, eye + 1), "the nose stays bare")
        XCTAssertEqual(Set(dots.map(\.tone)), [.accent], "black all the way through")
        XCTAssertEqual(PetDecoration.sunglasses.rise, 0)
        XCTAssertEqual(PetDecoration.sunglasses.drop, 0)
        XCTAssertEqual(PetDecoration.sunglasses.reach, 0)
        XCTAssertEqual(BarPet.chaton.window(for: .sunglasses), BarPet.chaton.barWindow)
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

    /// The jumper covers the whole torso: every cell of the silhouette
    /// between the tail and the head, down to the two rows the paws need,
    /// except the cat's own dots where the knit runs along the face.
    func testTheJumperCoversTheWholeBody() {
        for pet in BarPet.allCases {
            for frame in 0..<frames(pet).count {
                let cells = frameCells(pet, frame: frame)
                let anchor = pet.decorationAnchor(for: cells)
                let body = Set(silhouette(pet, frame: frame).map { $0.col * 32 + $0.row })
                let waist = anchor.feetRow - SkiGear.barePaws
                let knit = pet.decorationDots(for: cells, decoration: .skiGear).filter {
                    pet.bodyColumns.contains($0.col) && $0.row <= waist && $0.tone != .accent
                }
                let faceTop = anchor.headRow + SkiGear.goggleDrop - 1
                let marked = Set(cells.map { $0.col * 32 + $0.row })
                let expected = body.filter { cell in
                    let col = cell / 32, row = cell % 32
                    guard row <= waist, pet.bodyColumns.contains(col) else { return false }
                    let alongFace = anchor.wrapsFace && col == anchor.bodyRight && row >= faceTop
                    return !(alongFace && marked.contains(cell))
                }
                XCTAssertEqual(Set(knit.map { $0.col * 32 + $0.row }), expected,
                               "the knit holds the whole body, frame \(frame)")
                XCTAssertEqual(knit.count, expected.count, "one dot per cell")
                XCTAssertEqual(knit.filter { $0.tone == .motif }.count, 5,
                               "one snowflake, frame \(frame)")
                XCTAssertTrue(knit.contains { $0.tone == .light })
            }
        }
    }

    /// The knit runs along the face on the chonk: it keeps the cat's own
    /// dots from the top of the goggles down, and covers the rest of the
    /// column as usual.
    func testTheJumperKeepsTheFaceEdgeDots() {
        let pet = BarPet.chonk
        let cells = frameCells(pet, frame: Chonk.frames.count - 1)
        let anchor = pet.decorationAnchor(for: cells)
        let dots = pet.decorationDots(for: cells, decoration: .skiGear)
        let edge = anchor.bodyRight
        let eye = anchor.headRow + SkiGear.goggleDrop
        func knit(_ col: Int, _ row: Int) -> DecorationDot? {
            dots.first { $0.col == col && $0.row == row && $0.tone != .accent }
        }
        for row in (eye - 1)...(anchor.feetRow - SkiGear.barePaws) {
            let own = cells.contains { $0.col == edge && $0.row == row }
            XCTAssertEqual(knit(edge, row) == nil, own,
                           "the pull is white only between the cat's dots, row \(row)")
        }
        XCTAssertNotNil(knit(edge, eye - 2), "the knit still covers the back above the face")
        XCTAssertFalse(BarPet.chaton.wrapsFace, "the chaton's pull stops short of its face")
    }

    /// The torso stops before the head and past the tail, so the jumper
    /// never lands on either.
    func testTheBodyColumnsSitBetweenTailAndHead() {
        XCTAssertEqual(BarPet.chaton.bodyColumns, 9...12)
        XCTAssertEqual(BarPet.chonk.bodyColumns, 7...15)
        // Highest column the tail reaches, over every tail pose of the
        // animation the glyph is transcribed from.
        let tailEnd: [BarPet: Int] = [.chaton: 8, .chonk: 6]
        for pet in BarPet.allCases {
            XCTAssertEqual(pet.bodyColumns.upperBound, pet.crownColumns.lowerBound - 1,
                           "the pull stops short of the face's columns")
            XCTAssertGreaterThan(pet.bodyColumns.lowerBound, tailEnd[pet]!,
                                 "the tail stays bare")
        }
        XCTAssertTrue(BarPet.chonk.wrapsFace)
        XCTAssertFalse(BarPet.chaton.wrapsFace)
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

    /// The ski's left tip stops one column past the paws, which still
    /// leaves the chonk's tail alone at the ground.
    func testTheChonkSkiClearsTheTail() {
        let pet = BarPet.chonk
        var groundTailColumns = Set<Int>()
        for frame in 0..<frames(pet).count {
            let cells = frameCells(pet, frame: frame)
            let anchor = pet.decorationAnchor(for: cells)
            let tail = cells.filter {
                $0.col < pet.bodyColumns.lowerBound && $0.row == anchor.feetRow
            }
            groundTailColumns.formUnion(tail.map(\.col))
            let ski = pet.decorationDots(for: cells, decoration: .skiGear)
                .filter { $0.row >= anchor.feetRow }
            XCTAssertTrue(Set(tail.map(\.col)).isDisjoint(with: ski.map(\.col)), "frame \(frame)")
            XCTAssertGreaterThan(ski.map(\.col).min()!, tail.map(\.col).max() ?? -1,
                                 "the tip stays right of the tail, frame \(frame)")
        }
        XCTAssertEqual(groundTailColumns, [2, 3, 4])
    }

    /// One row of ski under the paws, spanning the paws and sticking out on
    /// each side, with a pale tip raised one row at both ends.
    func testTheSkisSitUnderThePaws() {
        for pet in BarPet.allCases {
            for frame in 0..<frames(pet).count {
                let cells = frameCells(pet, frame: frame)
                let anchor = pet.decorationAnchor(for: cells)
                let ski = pet.decorationDots(for: cells, decoration: .skiGear)
                    .filter { $0.row >= anchor.feetRow }
                let first = anchor.feetLeft - SkiGear.skiOverhang
                let last = anchor.feetRight + SkiGear.skiOverhang
                let blade = ski.filter { $0.row == anchor.feetRow + SkiGear.drop }
                XCTAssertEqual(blade.sorted { $0.col < $1.col }.map(\.col),
                               Array((first + 1)...(last - 1)),
                               "the blade stops one column inside the tips, frame \(frame)")
                XCTAssertFalse(blade.contains { $0.tone != .accent }, "the blade is blue")
                let tips = ski.filter { $0.row == anchor.feetRow }
                XCTAssertEqual(tips.sorted { $0.col < $1.col }.map(\.col), [first, last],
                               "one raised tip per end, frame \(frame)")
                XCTAssertTrue(tips.allSatisfy { $0.tone == .light }, "the tips are pale")
                XCTAssertFalse(ski.contains { $0.tone == .motif })
            }
        }
    }
}

import AppKit
import XCTest
@testable import Miaou

/// How the Halloween night is drawn from the bare state of the model: where
/// each creature stands and how big it is, how it moves, which way it faces.
/// What the creatures do, and when, is the model's own business and is tested
/// in `HalloweenTests`.
final class HalloweenArtTests: XCTestCase {
    /// A medium chonk, 88 points high: a creature is half of it, 44.
    private let pet: CGFloat = 88
    private var unit: CGFloat { Halloween(petHeight: pet).height }
    private let size = CGSize(width: 600, height: 400)

    private func night(graves: [Halloween.Grave] = [], stones: [Halloween.Stone] = [],
                       pumpkins: [Halloween.Pumpkin] = [], bats: [Halloween.Bat] = [],
                       witches: [Halloween.Witch] = [], spiders: [Halloween.Spider] = [],
                       bursts: [Halloween.Burst] = [], bones: [Halloween.Bones] = [],
                       wrecks: [Halloween.Wreck] = []) -> Halloween {
        Halloween(petHeight: pet, graves: graves, stones: stones, pumpkins: pumpkins, bats: bats,
                  witches: witches, spiders: spiders, bursts: bursts, bones: bones, wrecks: wrecks)
    }

    private func grave(_ kind: Halloween.Kind, age: CGFloat, facing: CGFloat = 1) -> Halloween.Grave {
        Halloween.Grave(kind: kind, x: 300, age: age, facing: facing)
    }

    private func paths(_ night: Halloween) -> [CGPath] {
        HalloweenArt.paths(for: night, in: size)
    }

    private func drawn(_ ink: HalloweenArt.Ink, _ night: Halloween) -> CGRect {
        paths(night)[ink.rawValue].boundingBox
    }

    private func everything(_ night: Halloween) -> CGRect {
        paths(night).map(\.boundingBox).reduce(.null) { $0.union($1) }
    }

    // MARK: The palette

    /// Every ink has its look, and an outline is a line right under the ink
    /// it is the outline of, so it is painted first.
    func testEveryInkHasALookAndOutlinesAreUnderTheirInk() {
        for ink in HalloweenArt.Ink.allCases {
            guard let outline = ink.outline else { continue }
            XCTAssertEqual(outline.rawValue, ink.rawValue - 1, "\(outline) is not right under \(ink)")
            guard case .line = outline.look, case .line = ink.look else {
                return XCTFail("\(outline) and \(ink) are not both lines")
            }
        }
    }

    /// A pale creature is outlined dark and a dark one is edged in a lighter
    /// violet, so that each shows over a white window and over a black one.
    func testPaleShapesAreEdgedDarkAndDarkShapesAreEdgedLight() {
        func brightness(_ colour: CGColor) -> CGFloat {
            let c = colour.components ?? [0, 0, 0]
            return (c[0] + c[1] + c[2]) / 3
        }
        for ink in [HalloweenArt.Ink.bone, .skin, .stone, .shirt, .pumpkin] {
            guard case let .fill(fill, edge?, _) = ink.look else { return XCTFail("\(ink) has no edge") }
            XCTAssertLessThan(brightness(edge), brightness(fill) - 0.3, "\(ink) is not outlined dark")
        }
        for ink in [HalloweenArt.Ink.batBody, .batWing, .witchHat, .spider] {
            guard case let .fill(fill, edge?, _) = ink.look else { return XCTFail("\(ink) has no edge") }
            XCTAssertGreaterThan(brightness(edge), brightness(fill) + 0.25, "\(ink) is not edged light")
        }
    }

    func testAnEmptyNightOrAnEmptyScreenDrawsNothing() {
        XCTAssertTrue(paths(night()).allSatisfy(\.isEmpty))
        let busy = night(graves: [grave(.zombie, age: 3)], bats: [Halloween.Bat(x: 5, y: 5, speed: 1, flap: 0, phase: 0)])
        let flat = HalloweenArt.paths(for: busy, in: CGSize(width: 0, height: 400))
        XCTAssertEqual(flat.count, HalloweenArt.Ink.allCases.count)
        XCTAssertTrue(flat.allSatisfy(\.isEmpty))
    }

    // MARK: The ground

    /// A tombstone is a grey slab as big as the model says, standing on the
    /// ground, its three letters cut in the face of it and inside it. It
    /// rises out of the ground, and a leaning one turns about its base.
    func testATombstoneRisesAsASlabWithItsLettersCut() {
        let stone = Halloween(petHeight: pet).stoneSize
        let up = night(stones: [Halloween.Stone(x: 300, tilt: 0, age: 1)])
        let slab = drawn(.stone, up)
        XCTAssertEqual(slab.width, stone.width, accuracy: 1)
        XCTAssertEqual(slab.height, stone.height * 1.04, accuracy: 1)
        XCTAssertEqual(slab.midX, 300, accuracy: 0.5)
        XCTAssertEqual(slab.maxY, size.height + stone.height * 0.04, accuracy: 0.5, "it does not stand on the ground")
        let letters = drawn(.carving, up)
        XCTAssertFalse(letters.isNull, "no letters")
        XCTAssertTrue(slab.contains(letters), "the letters are not on the stone")
        XCTAssertGreaterThan(drawn(.carving, up).width, stone.width * 0.4, "RIP is a few strokes, not a dot")

        let rising = night(stones: [Halloween.Stone(x: 300, tilt: 0, age: Halloween.stoneTime / 2)])
        XCTAssertGreaterThan(drawn(.stone, rising).minY, slab.minY + stone.height * 0.3, "it is up already")
        let leaning = night(stones: [Halloween.Stone(x: 300, tilt: 0.2, age: 1)])
        XCTAssertGreaterThan(drawn(.stone, leaning).width, slab.width + 3, "it stands straight")
        XCTAssertEqual(drawn(.stone, leaning).maxY, slab.maxY + 0, accuracy: stone.width, "it does not turn about its base")
    }

    /// A pumpkin sits on the ground, grows out of it, has a face cut in it
    /// that shines, and three faces are in turn.
    func testAPumpkinGrowsOutOfTheGroundWithAFaceThatShines() {
        let whole = night(pumpkins: [Halloween.Pumpkin(x: 300, age: 2, seed: 0)])
        let body = drawn(.pumpkin, whole).union(drawn(.pumpkinDark, whole))
        XCTAssertGreaterThan(body.width, unit * 0.55)
        XCTAssertLessThan(body.width, unit)
        XCTAssertEqual(body.maxY, size.height, accuracy: 4, "it does not sit on the ground")
        let face = drawn(.glow, whole)
        XCTAssertTrue(body.insetBy(dx: -1, dy: -1).contains(face), "the face is not on the pumpkin")
        XCTAssertGreaterThan(face.height, unit * 0.15)
        let faces = (0..<3).map { drawn(.glow, night(pumpkins: [Halloween.Pumpkin(x: 300, age: 2, seed: $0)])) }
        XCTAssertEqual(Set(faces.map(\.height)).count, 3, "the faces are not three")
        let small = night(pumpkins: [Halloween.Pumpkin(x: 300, age: Halloween.pumpkinTime / 2, seed: 0)])
        XCTAssertLessThan(drawn(.pumpkin, small).width, body.width * 0.7, "it does not grow")
    }

    // MARK: What climbs out

    /// A hand comes first, half a creature high at most; a skeleton has none.
    func testAHandComesBeforeTheZombieAndASkeletonHasNone() {
        let claw = night(graves: [grave(.zombie, age: Halloween.stoneTime + 0.45)])
        let hand = drawn(.skin, claw)
        XCTAssertFalse(hand.isNull, "no hand")
        XCTAssertTrue(drawn(.shirt, claw).isNull, "the body is out before the hand")
        // What shows over the ground, the rest being under the edge of the screen.
        XCTAssertLessThan(size.height - hand.minY, unit * 0.5)
        XCTAssertGreaterThan(size.height - hand.minY, unit * 0.1, "the hand is not out of the ground")
        let bones = night(graves: [grave(.skeleton, age: Halloween.stoneTime + 0.45)])
        XCTAssertTrue(drawn(.skin, bones).isNull, "a skeleton has no hand")
        XCTAssertFalse(drawn(.boneLine, bones).isNull)
    }

    /// The zombie climbs out with the feet under the ground, and once up
    /// stands on it, a creature high, with its hair at the top.
    func testAZombieStandsOnTheGroundAndClimbsOutOfIt() {
        let up = night(graves: [grave(.zombie, age: Halloween.bodyTime)])
        XCTAssertEqual(drawn(.shoe, up).maxY, size.height, accuracy: 2, "it does not stand on the ground")
        XCTAssertEqual(drawn(.hair, up).minY, size.height - unit * 1.1, accuracy: unit * 0.06)
        XCTAssertFalse(drawn(.shirt, up).isNull)
        XCTAssertLessThan(everything(up).width, unit * 1.6)
        let climbing = night(graves: [grave(.zombie, age: Halloween.stoneTime + Halloween.handTime + 0.5)])
        XCTAssertGreaterThan(drawn(.shoe, climbing).maxY, size.height + unit * 0.2, "its feet are out already")
        XCTAssertLessThan(drawn(.hair, climbing).minY, size.height - unit * 0.3, "it is not out at all")
        // It climbs with its arms up, and lowers them once it is up.
        XCTAssertLessThan(drawn(.skin, climbing).minY, drawn(.hair, climbing).minY + unit * 0.5)
    }

    /// A zombie faces the way it shuffles: the picture is the same in a
    /// mirror, and the legs swing once it walks.
    func testAZombieFacesTheWayItShufflesAndWalks() {
        let right = night(graves: [grave(.zombie, age: Halloween.bodyTime + 0.3, facing: 1)])
        let left = night(graves: [grave(.zombie, age: Halloween.bodyTime + 0.3, facing: -1)])
        for ink in [HalloweenArt.Ink.skin, .shirt, .pants, .hair] {
            let (a, b) = (drawn(ink, right), drawn(ink, left))
            XCTAssertEqual(a.minX, 600 - b.maxX, accuracy: 0.01, "\(ink)")
            XCTAssertEqual(a.maxX, 600 - b.minX, accuracy: 0.01, "\(ink)")
            XCTAssertEqual(a.minY, b.minY, accuracy: 0.01, "\(ink)")
        }
        XCTAssertGreaterThan(drawn(.skin, right).maxX, 300 + unit * 0.3, "its arms are not out in front of it")
        let early = drawn(.shoe, night(graves: [grave(.zombie, age: Halloween.bodyTime + 0.1)]))
        let later = drawn(.shoe, night(graves: [grave(.zombie, age: Halloween.bodyTime + 0.4)]))
        XCTAssertNotEqual(early, later, "the legs do not swing")
    }

    /// A skeleton is bones: it stands on the ground, a creature high, its
    /// jaw chattering and a hand waving.
    func testASkeletonStandsOnTheGroundAndChatters() {
        let up = night(graves: [grave(.skeleton, age: Halloween.bodyTime)])
        let bones = drawn(.boneLine, up).union(drawn(.bone, up))
        XCTAssertEqual(bones.maxY, size.height, accuracy: 2.5)
        XCTAssertEqual(bones.height, unit * 0.95, accuracy: unit * 0.08)
        XCTAssertFalse(drawn(.eyeGlow, up).isNull, "no glint in the sockets")
        let still = drawn(.bone, night(graves: [grave(.skeleton, age: Halloween.bodyTime + 0.2)]))
        let wave = drawn(.bone, night(graves: [grave(.skeleton, age: Halloween.bodyTime + 0.45)]))
        XCTAssertNotEqual(still, wave, "the skeleton is frozen")
    }

    // MARK: What a touch leaves

    /// The heap is the skeleton when it starts, so that nothing jumps when it
    /// falls, then comes apart, lies lower and lower, and sinks.
    func testTheHeapStartsAsTheSkeletonAndFallsApart() {
        let standing = drawn(.boneLine, night(graves: [grave(.skeleton, age: Halloween.bodyTime)]))
        func heap(_ progress: CGFloat, facing: CGFloat = 1) -> CGRect {
            drawn(.boneLine, night(bones: [Halloween.Bones(x: 300, age: progress * Halloween.bonesLife,
                                                            seed: 3, facing: facing)]))
        }
        XCTAssertEqual(heap(0).width, standing.width, accuracy: unit * 0.05)
        XCTAssertEqual(heap(0).height, standing.height, accuracy: unit * 0.05)
        XCTAssertEqual(heap(0).minY, standing.minY, accuracy: unit * 0.05)
        XCTAssertGreaterThan(heap(0).height, heap(0.15).height)
        XCTAssertGreaterThan(heap(0.15).height, heap(0.35).height)
        XCTAssertLessThan(heap(0.4).height, unit * 0.5, "the bones do not come down")
        XCTAssertGreaterThan(heap(0.4).width, heap(0).width, "the heap is not spread")
        XCTAssertGreaterThan(heap(0.95).minY, heap(0.4).minY + unit * 0.1, "the heap does not sink")
        let (a, b) = (heap(0.3, facing: 1), heap(0.3, facing: -1))
        XCTAssertEqual(a.minX, 600 - b.maxX, accuracy: 0.01, "the heap does not fall the way it stood")
    }

    /// The red cloud: a flash, then puffs that swell, then nothing.
    func testTheRedCloudSwellsAndThinsOut() {
        func cloud(_ progress: CGFloat) -> Halloween {
            night(bursts: [Halloween.Burst(x: 300, y: 380, age: progress * Halloween.burstLife, seed: 4)])
        }
        let early = drawn(.blood, cloud(0.15)), middle = drawn(.blood, cloud(0.5))
        XCTAssertFalse(early.isNull)
        XCTAssertGreaterThan(middle.width, early.width, "the cloud does not swell")
        XCTAssertGreaterThan(middle.width, unit * 0.4)
        XCTAssertLessThan(middle.width, unit * 1.6)
        XCTAssertFalse(drawn(.bloodLight, cloud(0.1)).isNull, "no flash")
        XCTAssertTrue(drawn(.bloodLight, cloud(0.5)).isNull, "the flash stays")
        let last = drawn(.blood, cloud(0.99))
        XCTAssertTrue(last.isNull || last.width < middle.width * 0.4, "the cloud does not thin out")
    }

    // MARK: What a smash leaves

    /// A smashed pumpkin is gone, and an orange splash swells where it stood,
    /// with seeds and rind in it, and thins out to nothing.
    func testASmashedPumpkinSplashesInOrange() {
        func splash(_ progress: CGFloat) -> Halloween {
            night(wrecks: [Halloween.Wreck(kind: .pumpkin, x: 300, age: progress * Halloween.splashLife, seed: 6)])
        }
        let early = drawn(.splash, splash(0.15)), middle = drawn(.splash, splash(0.5))
        XCTAssertFalse(early.isNull, "no splash")
        XCTAssertGreaterThan(middle.width, early.width, "the splash does not swell")
        XCTAssertGreaterThan(middle.width, unit * 0.5)
        XCTAssertLessThan(middle.width, unit * 2)
        XCTAssertEqual(middle.midX, 300, accuracy: unit * 0.4, "the splash is not where the pumpkin was")
        XCTAssertTrue(drawn(.pumpkinFront, splash(0.5)).isNull, "the pumpkin is still there")
        XCTAssertFalse(drawn(.pumpkin, splash(0.5)).isNull, "no rind in the splash")
        XCTAssertFalse(drawn(.tooth, splash(0.5)).isNull, "no seeds in the splash")
        XCTAssertFalse(drawn(.pumpkinLight, splash(0.05)).isNull, "no flash")
        let last = drawn(.splash, splash(0.99))
        XCTAssertTrue(last.isNull || last.width < middle.width * 0.3, "the splash does not thin out")
        guard case let .fill(orange, _, _) = HalloweenArt.Ink.splash.look else { return XCTFail("a splash is a fill") }
        let c = orange.components ?? [0, 0, 0]
        XCTAssertGreaterThan(c[0], 0.9)
        XCTAssertTrue(c[1] > 0.4 && c[1] < 0.8 && c[2] < 0.3, "the splash is not orange")
    }

    /// A smashed stone shakes and cracks, then breaks into pieces that fall
    /// into a low heap wider than the stone, grey dust goes up and settles, and
    /// the heap sinks.
    func testASmashedStoneFallsIntoAHeapOfGravel() {
        let stone = Halloween(petHeight: pet).stoneSize
        func gravel(_ progress: CGFloat) -> Halloween {
            night(wrecks: [Halloween.Wreck(kind: .stone, x: 300, tilt: 0.1, age: progress * Halloween.gravelLife, seed: 8)])
        }
        let cracked = gravel(0.04)
        XCTAssertGreaterThan(drawn(.stone, cracked).height, stone.height * 0.9, "the stone is broken at once")
        XCTAssertFalse(drawn(.carving, cracked).isNull, "no cracks")
        let falling = gravel(0.12)
        XCTAssertTrue(drawn(.carving, falling).isNull, "the letters are still there")
        XCTAssertFalse(drawn(.dust, falling).isNull, "no dust")
        let heap = drawn(.stone, gravel(0.5)).union(drawn(.stoneShade, gravel(0.5)))
        XCTAssertGreaterThan(heap.width, stone.width, "the gravel is not spread")
        XCTAssertLessThan(heap.height, stone.height * 0.55, "the gravel stays up in the air")
        XCTAssertLessThanOrEqual(heap.maxY, size.height + 1, "the gravel is under the ground")
        XCTAssertTrue(drawn(.dust, gravel(0.7)).isNull, "the dust does not settle")
        let sunk = drawn(.stone, gravel(0.97)).union(drawn(.stoneShade, gravel(0.97)))
        XCTAssertGreaterThan(sunk.minY, heap.minY + stone.height * 0.08, "the heap does not sink")
    }

    // MARK: The sky

    /// A bat is as wide as the model says, its wings beat, and it has eyes.
    func testABatBeatsItsWingsAndIsAsWideAsItShouldBe() {
        func bat(_ flap: CGFloat) -> Halloween {
            night(bats: [Halloween.Bat(x: 300, y: 200, speed: 50, flap: flap, phase: 0)])
        }
        XCTAssertEqual(drawn(.batWing, bat(0)).width, unit * 0.84, accuracy: 1)
        XCTAssertLessThan(drawn(.batWing, bat(.pi / 2)).minY, drawn(.batWing, bat(-.pi / 2)).minY - unit * 0.2,
                          "the wings do not beat")
        XCTAssertEqual(drawn(.batBody, bat(.pi / 2)).midX, 300, accuracy: 1)
        XCTAssertFalse(drawn(.batEye, bat(0)).isNull, "no eyes")
    }

    /// A witch flies the way she faces, in a mirror going the other way, and
    /// fits the room the model gives her, three creatures wide.
    func testAWitchFacesTheWayShesFlying() {
        func witch(_ speed: CGFloat) -> Halloween {
            night(witches: [Halloween.Witch(x: 300, y: 200, speed: speed, phase: 0.7)])
        }
        let (right, left) = (witch(40), witch(-40))
        XCTAssertGreaterThan(drawn(.witchSkin, right).midX, drawn(.straw, right).midX, "the head is not ahead of the broom")
        XCTAssertLessThan(drawn(.witchSkin, left).midX, drawn(.straw, left).midX)
        for ink in [HalloweenArt.Ink.witchSkin, .witchDress, .witchHat, .straw, .broom] {
            let (a, b) = (drawn(ink, right), drawn(ink, left))
            XCTAssertEqual(a.minX, 600 - b.maxX, accuracy: 0.01, "\(ink)")
            XCTAssertEqual(a.minY, b.minY, accuracy: 0.01, "\(ink)")
        }
        let whole = everything(right)
        XCTAssertLessThanOrEqual(whole.width, unit * 2.0, "the witch is big")
        XCTAssertLessThanOrEqual(whole.height, unit * 1.4, "the witch is tall")
        XCTAssertGreaterThan(whole.width, unit * 1.2, "the witch is small")
        XCTAssertEqual(HalloweenArt.witchScale, 0.6, accuracy: 0.001)
        // Her cloak flutters with the flight.
        let later = night(witches: [Halloween.Witch(x: 300, y: 200, speed: 40, phase: 1.9)])
        XCTAssertNotEqual(drawn(.witchDress, right), drawn(.witchDress, later))
    }

    /// A spider hangs from a thin white thread that runs up to the top of the
    /// screen, under it, and its legs work while it moves and while it hangs.
    func testASpiderHangsFromAThreadFromTheTopOfTheScreen() {
        func spider(_ state: Halloween.Spider.State, y: CGFloat = 200, waited: CGFloat = 0) -> Halloween {
            night(spiders: [Halloween.Spider(x: 300, depth: 200, y: y, state: state, waited: waited)])
        }
        let hanging = spider(.hanging, waited: 0.5)
        let thread = drawn(.thread, hanging), body = drawn(.spider, hanging)
        XCTAssertEqual(thread.minY, 0, accuracy: 0.01, "the thread does not start at the top")
        XCTAssertEqual(thread.midX, 300, accuracy: 0.01)
        XCTAssertLessThanOrEqual(thread.maxY, body.minY + 2, "the thread goes through the spider")
        XCTAssertGreaterThan(thread.maxY, body.minY - unit * 0.3, "the spider is not hanging from it")
        guard case let .line(colour, width) = HalloweenArt.Ink.thread.look else { return XCTFail("a thread is a line") }
        XCTAssertLessThanOrEqual(width, 0.8, "the thread is thick")
        XCTAssertGreaterThan((colour.components ?? [0])[0], 0.9, "the thread is not white")
        let legs = drawn(.spiderLeg, hanging)
        let side = unit * HalloweenArt.spiderScale
        XCTAssertGreaterThan(legs.width, side * 0.7)
        XCTAssertLessThanOrEqual(legs.width, side)
        XCTAssertLessThan(legs.width, unit * 1.1, "the spider is big")
        XCTAssertNotEqual(drawn(.spiderLeg, spider(.hanging, waited: 0.2)), legs, "the legs do not move while it hangs")
        XCTAssertNotEqual(drawn(.spiderLeg, spider(.down, y: 150)), drawn(.spiderLeg, spider(.down, y: 156)),
                          "the legs do not move while it falls")
        XCTAssertNotEqual(drawn(.spider, spider(.hanging, waited: 0.2)), body, "it does not sway")
    }

    // MARK: Through the layers

    /// One shape layer per ink, back to front: outlines and lines stroked,
    /// fills filled, and all of them empty after `clear`.
    func testTheLayersFollowTheInksAndClearAgain() throws {
        let root = CALayer()
        let layers = HalloweenLayers()
        layers.attach(to: root, frame: CGRect(origin: .zero, size: size))
        let shapes = try XCTUnwrap(root.sublayers as? [CAShapeLayer])
        XCTAssertEqual(shapes.count, HalloweenArt.Ink.allCases.count)
        for (shape, ink) in zip(shapes, HalloweenArt.Ink.allCases) {
            switch ink.look {
            case .fill: XCTAssertNotNil(shape.fillColor, "\(ink)")
            case .line: XCTAssertNil(shape.fillColor, "\(ink)"); XCTAssertNotNil(shape.strokeColor, "\(ink)")
            }
        }
        layers.draw(night(graves: [grave(.zombie, age: 3)], stones: [Halloween.Stone(x: 300, tilt: 0, age: 1)]),
                    in: size)
        XCTAssertNotNil(shapes[HalloweenArt.Ink.skin.rawValue].path)
        XCTAssertFalse(shapes[HalloweenArt.Ink.stone.rawValue].path?.isEmpty ?? true)
        layers.clear()
        XCTAssertTrue(shapes.allSatisfy { $0.path == nil })
    }

    private func layer(_ ink: HalloweenArt.Ink, in view: WeatherView) throws -> CAShapeLayer {
        guard case let .fill(colour, _, _) = ink.look else { throw XCTSkip("\(ink) is a line") }
        return try XCTUnwrap(view.layer?.sublayers?.compactMap { $0 as? CAShapeLayer }
            .first { $0.fillColor.map { CFEqual($0, colour) } ?? false }, "no layer for \(ink)")
    }

    private func halloweenView() -> WeatherView {
        WeatherView(frame: CGRect(x: 0, y: 0, width: 900, height: 300), intensity: .snow,
                    weather: .halloween, bedHeight: pet / WeatherField.bedsPerCat)
    }

    /// The view draws the night as the model runs it, and takes it off the
    /// screen when the season changes.
    func testTheViewDrawsTheNightAndTakesItAwayAgain() throws {
        let view = halloweenView()
        let (stone, pumpkin, bat) = (try layer(.stone, in: view), try layer(.pumpkin, in: view),
                                     try layer(.batBody, in: view))
        for _ in 0..<(30 * 25) { view.advance(by: 1 / 30) }
        XCTAssertFalse(stone.path?.isEmpty ?? true, "no tombstone on the screen")
        XCTAssertFalse(pumpkin.path?.isEmpty ?? true, "no pumpkin on the screen")
        XCTAssertNotNil(bat.path)
        view.weather = .rain
        view.advance(by: 1 / 30)
        XCTAssertTrue([stone, pumpkin, bat].allSatisfy { $0.path == nil }, "the night stayed on the screen")
    }

    /// The cat crossing the screen smashes what stands on the ground, and the
    /// view draws what is left: an orange splash, grey gravel.
    func testTheCatSmashesWhatStandsOnTheGroundThroughTheView() throws {
        let view = halloweenView()
        let (pumpkin, splash) = (try layer(.pumpkinFront, in: view), try layer(.splash, in: view))
        let (stone, dust) = (try layer(.stone, in: view), try layer(.dust, in: view))
        for _ in 0..<(30 * 25) { view.advance(by: 1 / 30) }
        XCTAssertFalse(pumpkin.path?.isEmpty ?? true, "no pumpkin to smash")
        XCTAssertTrue(splash.path?.isEmpty ?? true, "a splash with nobody there")
        view.obstacles = [CGRect(x: 0, y: 300 - 40, width: 900, height: 40)]
        view.advance(by: 1 / 30)
        view.obstacles = []
        for _ in 0..<5 { view.advance(by: 1 / 30) }
        XCTAssertFalse(splash.path?.isEmpty ?? true, "no splash")
        XCTAssertTrue(pumpkin.path?.isEmpty ?? true, "the pumpkins are still there")
        XCTAssertFalse(dust.path?.isEmpty ?? true, "no dust from the stones")
        XCTAssertFalse(stone.path?.isEmpty ?? true, "no gravel")
        for _ in 0..<(30 * 3) { view.advance(by: 1 / 30) }
        XCTAssertTrue(splash.path?.isEmpty ?? true, "the splash stays")
    }
}

import AppKit
import XCTest
@testable import Miaou

/// Santa's sleigh, which crosses the snow at Christmas when the desktop
/// changes: how it moves, what it clears, how it is drawn and how the view
/// puts it in place of the bank sinking away.
final class SleighTests: XCTestCase {
    private let size = CGSize(width: 1200, height: 700)
    /// A cat of 60 points.
    private let cat: CGFloat = 60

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

    /// A sleigh with its runner at `front`, going the way `heading` says.
    private func sleigh(at front: CGFloat, heading: CGFloat = 1) -> Sleigh {
        var sleigh = Sleigh(heading: heading, in: size, petHeight: cat)
        sleigh.front = front
        return sleigh
    }

    private func paths(_ sleigh: Sleigh) -> [CGPath] {
        SleighArt.paths(for: sleigh, in: size)
    }

    private func drawn(_ ink: SleighArt.Ink, _ sleigh: Sleigh) -> CGRect {
        paths(sleigh)[ink.rawValue].boundingBox
    }

    /// Everything drawn, as one box.
    private func extent(of paths: [CGPath]) -> CGRect {
        paths.map(\.boundingBox).reduce(.null) { $0.union($1) }
    }

    // MARK: How it moves

    /// It comes in with all of it off the edge it comes from, the nose of the
    /// first reindeer included, and it is gone when all of it has passed the
    /// far one: it is never seen to appear or vanish on the screen.
    func testItComesInAndLeavesWhollyOffTheScreen() {
        for heading in [CGFloat(1), -1] {
            var sleigh = Sleigh(heading: heading, in: size, petHeight: cat)
            let entry = extent(of: paths(sleigh))
            if heading > 0 {
                XCTAssertLessThanOrEqual(entry.maxX, 0, "it comes in already on the screen")
            } else {
                XCTAssertGreaterThanOrEqual(entry.minX, size.width, "it comes in already on the screen")
            }
            XCTAssertFalse(sleigh.isGone(in: size))
            var frames = 0
            while !sleigh.isGone(in: size), frames < 1000 {
                sleigh.advance(by: 1 / 60)
                frames += 1
            }
            XCTAssertLessThan(frames, 1000, "it never leaves")
            let exit = extent(of: paths(sleigh))
            if heading > 0 {
                XCTAssertGreaterThanOrEqual(exit.minX, size.width, "it vanishes on the screen")
            } else {
                XCTAssertLessThanOrEqual(exit.maxX, 0, "it vanishes on the screen")
            }
        }
    }

    /// The runner crosses the width of the screen in `crossing` seconds,
    /// whatever the width, and the whole sleigh is through a moment later.
    func testTheRunnerCrossesTheScreenInTheTimeItIsGiven() {
        for width in [CGFloat(800), 1512, 3000] {
            let screen = CGSize(width: width, height: 900)
            var sleigh = Sleigh(heading: 1, in: screen, petHeight: cat)
            sleigh.front = 0
            for _ in 0..<Int(Sleigh.crossing * 60) { sleigh.advance(by: 1 / 60) }
            XCTAssertEqual(sleigh.front, width, accuracy: sleigh.pace / 60, "at \(width)")
            var seconds = Sleigh.crossing
            while !sleigh.isGone(in: screen), seconds < 10 {
                sleigh.advance(by: 1 / 60)
                seconds += 1 / 60
            }
            XCTAssertGreaterThan(seconds, Sleigh.crossing)
            XCTAssertLessThan(seconds, Sleigh.crossing * 1.6, "the sleigh lingers at \(width)")
        }
    }

    /// Any heading is one of the two ways.
    func testItGoesOneWayOrTheOther() {
        XCTAssertEqual(Sleigh(heading: 0, in: size, petHeight: cat).heading, 1)
        XCTAssertEqual(Sleigh(heading: 0.2, in: size, petHeight: cat).heading, 1)
        XCTAssertEqual(Sleigh(heading: -7, in: size, petHeight: cat).heading, -1)
    }

    /// What it sweeps follows the runner and always reaches back to where the
    /// last frame left it, at any frame rate: nothing slips between two
    /// frames of a sleigh that fast.
    func testItSweepsTheWholeStretchTheRunnerCrosses() {
        for heading in [CGFloat(1), -1] {
            for frame in [1.0 / 120, 1.0 / 60, 1.0 / 30, 0.1] {
                var sleigh = Sleigh(heading: heading, in: size, petHeight: cat)
                var previous: CGRect?
                for _ in 0..<Int(4 / frame) {
                    sleigh.advance(by: CGFloat(frame))
                    let swept = sleigh.swept(by: CGFloat(frame), in: size)
                    XCTAssertEqual(heading > 0 ? swept.maxX : swept.minX, sleigh.front, accuracy: 0.001,
                                   "the runner is not at the head of what is swept")
                    XCTAssertEqual(swept.minY, 0)
                    XCTAssertEqual(swept.maxY, size.height, "it must reach the bank at any height")
                    if let previous {
                        if heading > 0 {
                            XCTAssertLessThanOrEqual(swept.minX, previous.maxX, "a gap at \(frame)")
                        } else {
                            XCTAssertGreaterThanOrEqual(swept.maxX, previous.minX, "a gap at \(frame)")
                        }
                    }
                    previous = swept
                }
            }
        }
    }

    // MARK: What it does to the snow

    /// Only snow takes the sleigh, once at a time, from a screen that has a
    /// width.
    func testOnlyTheSnowSendsASleighAndOnlyOneAtATime() {
        var random = Seeded(state: 1)
        for weather in [Weather.rain, .petals, .leaves, .beach, .halloween, .none] {
            var field = WeatherField(weather: weather)
            field.sendSleigh(in: size, using: &random)
            XCTAssertFalse(field.isSleighOut, "\(weather) sent a sleigh")
        }
        var narrow = WeatherField()
        narrow.sendSleigh(in: CGSize(width: 0, height: 700), using: &random)
        XCTAssertFalse(narrow.isSleighOut)

        var field = WeatherField(bedHeight: 20)
        field.sendSleigh(in: size, using: &random)
        XCTAssertTrue(field.isSleighOut)
        XCTAssertFalse(field.isCollapsing, "the bank sinks as well as being ploughed")
        let first = field.sleigh
        field.advance(by: 0.5, size: size, intensity: .blizzard, using: &random)
        let moved = field.sleigh
        field.sendSleigh(in: size, using: &random)
        XCTAssertEqual(field.sleigh, moved, "a second switch replaced the sleigh on its way")
        XCTAssertNotEqual(first, moved)
    }

    /// It comes in from one edge or the other, whichever the dice say.
    func testItComesFromBothEdges() {
        var seen: Set<CGFloat> = []
        for seed in 0..<40 {
            var random = Seeded(state: UInt64(seed))
            var field = WeatherField()
            field.sendSleigh(in: size, using: &random)
            if let heading = field.sleigh?.heading { seen.insert(heading) }
        }
        XCTAssertEqual(seen, [1, -1])
    }

    /// Crossing the bank, the runner leaves it cleared behind and the bank
    /// ahead of it as it was; it throws the snow it takes up in the air, and
    /// it is on its way once it has crossed.
    func testTheRunnerClearsTheBankItCrossesAndThrowsItUp() throws {
        var random = Seeded(state: 21)
        var field = WeatherField(bedHeight: 20)
        for _ in 0..<(60 * 30) {
            field.advance(by: 1 / 30, size: size, intensity: .blizzard, using: &random)
        }
        let before = field.drift
        XCTAssertGreaterThan(before.min() ?? 0, 3, "no bank to clear")
        field.sendSleigh(in: size, using: &random)
        var thrown = 0
        var sampled = false
        var seconds: CGFloat = 0
        // Little snow falls while it crosses, or what it has cleared would not stay clear
        // long enough to be measured.
        while field.isSleighOut, seconds < 10 {
            field.advance(by: 1 / 60, size: size, intensity: .flurry, using: &random)
            seconds += 1 / 60
            thrown = max(thrown, field.motes)
            guard let sleigh = field.sleigh, !sampled,
                  abs(sleigh.front - size.width / 2) < 4 else { continue }
            sampled = true
            let width = WeatherField.columnWidth
            func column(_ x: CGFloat) -> Int { Int(x / width) }
            for distance in [CGFloat(40), 150, 400] {
                let behind = column(sleigh.front - sleigh.heading * distance)
                let ahead = column(sleigh.front + sleigh.heading * distance)
                XCTAssertLessThan(field.drift[behind], before[behind] * 0.3,
                                  "the bank is left \(distance) behind the runner")
                XCTAssertGreaterThan(field.drift[ahead], before[ahead] * 0.9,
                                     "the bank is cleared \(distance) ahead of the runner")
            }
        }
        XCTAssertTrue(sampled, "the runner never reached the middle")
        XCTAssertFalse(field.isSleighOut, "the sleigh never leaves")
        XCTAssertGreaterThan(thrown, 3, "no snow thrown up")
        XCTAssertLessThanOrEqual(thrown, WeatherField.moteCap)
        XCTAssertLessThan(seconds, Sleigh.crossing * 1.6)
        // Every column has been crossed: what is left is what has fallen
        // since, a fraction of the bank.
        XCTAssertLessThan(field.drift.max() ?? 0, (before.max() ?? 0) * 0.4)
    }

    // MARK: How it is drawn

    /// The team is out in front, the red nose first of all and the lead
    /// reindeer the most advanced, the sleigh trails behind the runner and the
    /// sparks behind it, and none of it is further out than the sleigh's
    /// length says: whichever way it goes.
    func testTheTeamLeadsTheSleighAndTheSparksTrailIt() {
        let at: CGFloat = 600
        for heading in [CGFloat(1), -1] {
            let sleigh = sleigh(at: at, heading: heading)
            // How far ahead of the runner the near and far edge of a box lie.
            func ahead(_ box: CGRect) -> (near: CGFloat, far: CGFloat) {
                heading > 0 ? (box.minX - at, box.maxX - at) : (at - box.maxX, at - box.minX)
            }
            let hull = ahead(drawn(.sleigh, sleigh))
            XCTAssertLessThanOrEqual(hull.far, 0, "the body of the sleigh runs ahead of its runner")
            XCTAssertLessThan(hull.near, -cat * 1.5, "the body of the sleigh is not long")
            let deer = ahead(drawn(.deer, sleigh))
            XCTAssertGreaterThan(deer.near, cat * 0.4, "the team is on top of the sleigh")
            XCTAssertGreaterThan(deer.far, cat * 2.7, "the team is short")
            let nose = ahead(drawn(.nose, sleigh))
            XCTAssertGreaterThan(nose.far, deer.far, "the red nose does not lead")
            let sparks = ahead(drawn(.spark, sleigh))
            XCTAssertLessThan(sparks.far, -cat * 1.6, "the sparks are not in its wake")
            let everything = ahead(extent(of: paths(sleigh)))
            XCTAssertLessThanOrEqual(everything.far, cat * Sleigh.teamLength)
            XCTAssertGreaterThanOrEqual(everything.near, -cat * Sleigh.sleighLength)
        }
    }

    /// It is about a cat and three quarters high, antlers and hat included,
    /// and its runner is on the floor of the view.
    func testTheRunnerRidesTheFloor() {
        let sleigh = sleigh(at: 600)
        let runner = drawn(.gold, sleigh)
        XCTAssertLessThanOrEqual(runner.maxY, size.height, "the runner is under the screen")
        XCTAssertGreaterThan(runner.maxY, size.height - 6, "the runner floats")
        let all = extent(of: paths(sleigh))
        XCTAssertLessThanOrEqual(all.maxY, size.height)
        XCTAssertGreaterThan(all.height, cat * 1.5)
        XCTAssertLessThan(all.height, cat * 2)
    }

    /// The drawing is the same going left, in a mirror.
    func testItGoesBothWaysAlike() {
        for front in [CGFloat(300), 600, 900] {
            let right = paths(sleigh(at: front, heading: 1))
            let left = paths(sleigh(at: size.width - front, heading: -1))
            for ink in SleighArt.Ink.allCases {
                let (p, q) = (right[ink.rawValue].boundingBox, left[ink.rawValue].boundingBox)
                XCTAssertEqual(p.isNull, q.isNull, "\(ink) at \(front)")
                guard !p.isNull else { continue }
                XCTAssertEqual(p.minX, size.width - q.maxX, accuracy: 0.01, "\(ink) at \(front)")
                XCTAssertEqual(p.maxX, size.width - q.minX, accuracy: 0.01, "\(ink) at \(front)")
                XCTAssertEqual(p.minY, q.minY, accuracy: 0.01, "\(ink) at \(front)")
                XCTAssertEqual(p.maxY, q.maxY, accuracy: 0.01, "\(ink) at \(front)")
            }
        }
    }

    /// The reindeer gallop with the ground covered, a stride every seven cat
    /// heights: one stride on, the legs are in the same pose; half of one on,
    /// they are not; and a frame of a sleigh that fast turns them a small
    /// part of a stride, so they do not strobe.
    func testTheLegsGallopWithTheGroundCoveredAndNotTheFrames() {
        let stride = cat * 7
        let legs = { (front: CGFloat) in self.points(of: self.paths(self.sleigh(at: front))[SleighArt.Ink.limb.rawValue]) }
        let start = legs(500), later = legs(500 + stride), half = legs(500 + stride / 2)
        XCTAssertEqual(start.count, later.count)
        XCTAssertGreaterThan(start.count, 20)
        for (a, b) in zip(start, later) {
            XCTAssertEqual(b.x - a.x, stride, accuracy: 0.01)
            XCTAssertEqual(b.y, a.y, accuracy: 0.01, "the pose is not the same one stride on")
        }
        XCTAssertNotEqual(start.map(\.y), half.map(\.y), "the legs are frozen")
        let frame = Sleigh(heading: 1, in: size, petHeight: cat).pace / 60
        XCTAssertLessThan(frame / stride, 0.05, "a frame turns the legs by a whole stride")
    }

    /// The pale colours are outlined, under their fill and with the very same
    /// shapes, and the others are not.
    func testThePaleColoursAreOutlinedUnderTheirFill() {
        let outlined = SleighArt.Ink.allCases.filter { $0.outline != nil }
        XCTAssertEqual(Set(outlined), [.white, .gold])
        let drawing = paths(sleigh(at: 600))
        for ink in outlined {
            let outline = ink.outline!
            XCTAssertEqual(outline.rawValue, ink.rawValue - 1, "the outline of \(ink) is not just under it")
            XCTAssertTrue(outline.isOutline)
            XCTAssertFalse(ink.isOutline)
            XCTAssertEqual(drawing[outline.rawValue].boundingBox, drawing[ink.rawValue].boundingBox)
            XCTAssertFalse(drawing[ink.rawValue].isEmpty, "\(ink) is not drawn")
        }
    }

    /// A screen with no width, or a cat with no height, is nothing to draw.
    func testNothingIsDrawnWhereThereIsNothingToDrawItIn() {
        let flat = SleighArt.paths(for: sleigh(at: 0), in: CGSize(width: 0, height: 700))
        let tiny = SleighArt.paths(for: Sleigh(heading: 1, in: size, petHeight: 0), in: size)
        for drawing in [flat, tiny] {
            XCTAssertEqual(drawing.count, SleighArt.Ink.allCases.count)
            XCTAssertTrue(drawing.allSatisfy(\.isEmpty))
        }
    }

    // MARK: Through the layers

    /// One shape layer per ink, back to front: the outlines stroked, the
    /// rest filled, and all of them empty until the sleigh is drawn and again
    /// once it has gone.
    func testTheLayersDrawTheSleighAndTakeItAwayAgain() throws {
        let root = CALayer()
        let layers = SleighLayers()
        layers.attach(to: root, frame: CGRect(origin: .zero, size: size))
        let shapes = try XCTUnwrap(root.sublayers as? [CAShapeLayer])
        XCTAssertEqual(shapes.count, SleighArt.Ink.allCases.count)
        for (shape, ink) in zip(shapes, SleighArt.Ink.allCases) {
            XCTAssertEqual(shape.fillColor == nil, ink.isOutline, "\(ink)")
            XCTAssertEqual(shape.strokeColor != nil, ink.isOutline, "\(ink)")
            XCTAssertNil(shape.path)
        }
        layers.draw(sleigh(at: 600), in: size)
        XCTAssertTrue(zip(shapes, SleighArt.Ink.allCases).allSatisfy { $1 == .spark || $0.path != nil })
        layers.draw(nil, in: size)
        XCTAssertTrue(shapes.allSatisfy { $0.path == nil }, "the sleigh stayed on the screen")
        layers.draw(sleigh(at: 600), in: size)
        layers.clear()
        XCTAssertTrue(shapes.allSatisfy { $0.path == nil })
    }

    // MARK: Through the view

    private func christmasView(width: CGFloat = 900) -> WeatherView {
        let view = WeatherView(frame: CGRect(x: 0, y: 0, width: width, height: 160),
                               intensity: .blizzard, weather: .snow, bedHeight: 20)
        view.sleighOnSpaceChange = true
        return view
    }

    /// How tall the bank on screen is: nothing at all once it is gone, since the view
    /// draws no bank where no snow lies.
    private func height(of bank: CAShapeLayer) -> CGFloat {
        guard let box = bank.path?.boundingBox, !box.isNull else { return 0 }
        return box.height
    }

    private func layer(_ ink: SleighArt.Ink, in view: WeatherView) throws -> CAShapeLayer {
        try XCTUnwrap(view.layer?.sublayers?.compactMap { $0 as? CAShapeLayer }
            .first { $0.fillColor.map { CFEqual($0, ink.colour) } ?? false }, "no layer for \(ink)")
    }

    /// At Christmas a desktop switch does not sink the bank: it sends the
    /// sleigh, which clears the bank as it crosses, and the bank is not
    /// touched before the sleigh gets to it.
    func testAtChristmasTheSleighCrossesInPlaceOfTheBankSinking() throws {
        let view = christmasView()
        for _ in 0..<(30 * 90) { view.advance(by: 1 / 30) }
        let bank = try XCTUnwrap(view.layer?.sublayers?.compactMap { $0 as? CAShapeLayer }.first)
        let hull = try layer(.sleigh, in: view), deer = try layer(.deer, in: view)
        let full = try XCTUnwrap(bank.path).boundingBox.height
        XCTAssertGreaterThan(full, 3, "no bank to clear")
        XCTAssertNil(hull.path, "a sleigh with no desktop change")

        // Little snow falls while it crosses, or what it has cleared would not stay clear
        // long enough to be measured.
        view.intensity = .flurry
        view.spaceChanged()
        // It is on its way, and well off the screen: the bank stays.
        for _ in 0..<4 { view.advance(by: 1 / 30) }
        XCTAssertNotNil(hull.path)
        XCTAssertTrue(try XCTUnwrap(hull.path).boundingBox.intersection(view.bounds).isNull,
                      "the sleigh is on the screen already")
        XCTAssertGreaterThan(try XCTUnwrap(bank.path).boundingBox.height, full * 0.9,
                             "the bank sank instead of waiting for the sleigh")

        // Across the screen, on every frame, the bank is cleared behind the
        // runner and stands as it was ahead of it.
        var checked = 0
        var drawn = 0
        for _ in 0..<(30 * 6) {
            view.advance(by: 1 / 30)
            guard let hullBox = hull.path?.boundingBox, !hullBox.isNull,
                  let deerBox = deer.path?.boundingBox, !deerBox.isNull else { continue }
            drawn += 1
            let heading: CGFloat = deerBox.midX > hullBox.midX ? 1 : -1
            let front = heading > 0 ? hullBox.maxX : hullBox.minX
            guard front > 150, front < view.bounds.width - 150, let path = bank.path else { continue }
            checked += 1
            let floor = view.bounds.height - 1.5
            XCTAssertFalse(path.contains(CGPoint(x: front - heading * 80, y: floor)),
                           "snow left behind the runner at \(front)")
            XCTAssertTrue(path.contains(CGPoint(x: front + heading * 80, y: floor)),
                          "the bank is gone ahead of the runner at \(front)")
        }
        XCTAssertGreaterThan(checked, 10, "the sleigh was never seen crossing the screen")
        XCTAssertGreaterThan(drawn, 30, "the sleigh was hardly there")
        // Once it has gone nothing of it is left, and the bank is cleared.
        XCTAssertTrue([hull, deer].allSatisfy { $0.path == nil || $0.path?.boundingBox.isNull == true },
                      "the sleigh stayed on the screen")
        XCTAssertLessThan(height(of: bank), full * 0.5, "the bank was not cleared")
    }

    func testTheBankStillSinksOnDesktopSwitchWhenTheSleighIsDisabled() throws {
        let view = christmasView()
        view.sleighOnSpaceChange = false
        for _ in 0..<(30 * 90) { view.advance(by: 1 / 30) }
        let bank = try XCTUnwrap(view.layer?.sublayers?.compactMap { $0 as? CAShapeLayer }.first)
        let hull = try layer(.sleigh, in: view)
        let full = try XCTUnwrap(bank.path).boundingBox.height
        XCTAssertGreaterThan(full, 3)
        view.intensity = .flurry
        view.spaceChanged()
        for _ in 0..<30 {
            view.advance(by: 1 / 30)
            XCTAssertNil(hull.path)
        }
        XCTAssertLessThan(height(of: bank), full * 0.5, "the bank did not sink")
    }

    func testDisablingTheSleighMidCrossingSinksTheRemainingBank() throws {
        let view = christmasView()
        for _ in 0..<(30 * 90) { view.advance(by: 1 / 30) }
        let bank = try XCTUnwrap(view.layer?.sublayers?.compactMap { $0 as? CAShapeLayer }.first)
        let hull = try layer(.sleigh, in: view)
        view.intensity = .flurry
        view.spaceChanged()
        for _ in 0..<30 { view.advance(by: 1 / 30) }
        XCTAssertTrue(try XCTUnwrap(hull.path).boundingBox.intersects(view.bounds))
        let remaining = height(of: bank)
        XCTAssertGreaterThan(remaining, 3)

        view.sleighOnSpaceChange = false
        XCTAssertNil(hull.path)
        for _ in 0..<30 { view.advance(by: 1 / 30) }
        XCTAssertNil(hull.path)
        XCTAssertLessThan(height(of: bank), remaining * 0.5)
    }

    /// Where it is not snowing the sleigh has nothing to do, and a season
    /// change takes it off the screen.
    func testTheSleighIsOnlyForTheSnow() throws {
        let rain = WeatherView(frame: CGRect(x: 0, y: 0, width: 900, height: 160),
                               intensity: .blizzard, weather: .rain, bedHeight: 20)
        rain.sleighOnSpaceChange = true
        let hull = try layer(.sleigh, in: rain)
        rain.spaceChanged()
        for _ in 0..<60 { rain.advance(by: 1 / 30) }
        XCTAssertNil(hull.path)

        let view = christmasView()
        let own = try layer(.sleigh, in: view)
        view.spaceChanged()
        for _ in 0..<30 { view.advance(by: 1 / 30) }
        XCTAssertNotNil(own.path)
        view.weather = .rain
        view.advance(by: 1 / 30)
        XCTAssertNil(own.path, "the sleigh outlived the snow")
    }

    /// The christmas season asks for the sleigh, and no other does.
    func testOnlyChristmasAsksForTheSleigh() {
        XCTAssertTrue(Season.christmas.effects.sleigh)
        XCTAssertEqual(Season.christmas.effects.weather, .snow)
        for season in Season.allCases where season != .christmas {
            XCTAssertFalse(season.effects.sleigh, "\(season) sends a sleigh")
        }
    }

    func testTheSleighSettingDefaultsToEnabledAndReadsExplicitChoices() throws {
        let suite = "miaou-test-sleigh-\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        XCTAssertTrue(SnowSettings.sleighEnabled(defaults))
        defaults.set(false, forKey: SnowSettings.sleighEnabledKey)
        XCTAssertFalse(SnowSettings.sleighEnabled(defaults))
        defaults.set(true, forKey: SnowSettings.sleighEnabledKey)
        XCTAssertTrue(SnowSettings.sleighEnabled(defaults))
    }

    /// Christmas tells of its sleigh, in both languages.
    func testTheChristmasTextSpeaksOfTheSleigh() {
        let english = L10n.t("season.description.christmas", language: "en")
        let french = L10n.t("season.description.christmas", language: "fr")
        XCTAssertTrue(english.contains("sleigh"), "no sleigh in: \(english)")
        XCTAssertTrue(french.contains("traîneau"), "pas de traîneau dans : \(french)")
        XCTAssertFalse(L10n.t("season.description.winter", language: "en").contains("sleigh"))
    }

    // MARK: Helpers

    /// Every point a path goes through, in order.
    private func points(of path: CGPath) -> [CGPoint] {
        var points: [CGPoint] = []
        path.applyWithBlock { element in
            switch element.pointee.type {
            case .moveToPoint, .addLineToPoint: points.append(element.pointee.points[0])
            case .addQuadCurveToPoint: points.append(element.pointee.points[1])
            case .addCurveToPoint: points.append(element.pointee.points[2])
            default: break
            }
        }
        return points
    }
}

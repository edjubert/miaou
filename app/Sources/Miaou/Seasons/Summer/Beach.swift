import CoreGraphics

/// The summer beach, as a pure model like `WeatherField`: sandcastles, parasols,
/// deckchairs, surfboards, beach balls, shells and an ice-cream tricycle, which
/// appear on their own clock, at random, and stay until the cat or the pointer
/// walks through them, and crabs that scuttle across the sand. It knows
/// nothing of windows or layers: `BeachLayers` draws it, and `WeatherField`
/// carries the grains it throws up.
struct Beach {
    /// The cat's height without its decoration: the tallest castle reaches
    /// it, and every other size follows.
    let petHeight: CGFloat
    private(set) var items: [BeachItem] = []
    private(set) var crabs: [Crab] = []
    /// A wave washing the beach from one edge to the other, taking with it
    /// everything it passes. Only a desktop switch brings one.
    private(set) var wave: Wave?
    /// Moves on every change of the still things (an item coming up, standing
    /// up, falling), so the view redraws them only when something happened.
    /// The crabs move all the time and are drawn every frame.
    private(set) var version = 0
    /// Seconds since the last item, and how long until the next one.
    private var clock: CGFloat = 0
    private var due: CGFloat = Beach.firstItem
    /// The same for the crabs.
    private var crabClock: CGFloat = 0
    private var crabDue: CGFloat = Beach.firstCrab

    init(petHeight: CGFloat) {
        self.petHeight = petHeight
    }

    /// Seconds between two items at the reference step: a denser step divides
    /// it, so the beach fills faster as well as fuller.
    static let interval: ClosedRange<CGFloat> = 3...7
    /// The wait before the first item of a fresh beach.
    static let firstItem: CGFloat = 1.5
    /// Items a screen holds at the reference step, per cat height of width.
    /// The step's density scales it: that is what the intensity reglette
    /// does on the beach.
    static let itemsPerCat: CGFloat = 0.5
    /// Items a screen holds whatever the step: it only guards against a
    /// runaway beach, as `bloomCap` does for the flowers.
    static let itemCap = 28
    /// Empty sand kept between two items, as a share of the cat's height.
    static let gap: CGFloat = 0.12
    /// Spots tried for a new item or crab before the beach is called full.
    static let placementTries = 14
    /// The same for the crabs: seconds between two, how many a screen holds
    /// per cat height of width at the reference step, and the guard.
    static let crabInterval: ClosedRange<CGFloat> = 6...14
    static let firstCrab: CGFloat = 4
    static let crabsPerCat: CGFloat = 0.1
    static let crabCap = 6
    /// Grains a fallen item throws, and how many may be in the air at once:
    /// a stampede over the beach must not become a sandstorm.
    static let grainsPerItem = 6...18
    static let grainCap = 140
    static let grainLife: ClosedRange<CGFloat> = 0.45...0.95
    static let grainLift: ClosedRange<CGFloat> = 60...150
    static let grainSpread: CGFloat = 60
    /// Grains thrown where a parasol goes under the sand, and where a crab
    /// that was running dives.
    static let grainsPerLanding = 8
    static let grainsPerDive = 8
    /// How far a ball rolls, and a parasol drifts, in their own widths.
    static let ballRoll: CGFloat = 3.2
    static let parasolDrift: CGFloat = 0.9
    /// Pace of the ice-cream tricycle driving off, in its own heights a second.
    static let tricyclePace: CGFloat = 4
    /// Seconds a wave takes to cross the screen, and how high it stands, in
    /// cat heights. Only a desktop switch brings one.
    static let waveTime: CGFloat = 1.6
    static let waveHeight: CGFloat = 0.55

    /// A wave on its way across the beach: the line of its foam, the way it
    /// goes, and the pace it goes at.
    struct Wave: Equatable {
        /// Where the foam is, across the view.
        var front: CGFloat
        /// +1 washes to the right, -1 to the left.
        let heading: CGFloat
        /// Points a second: the screen is crossed in `waveTime`.
        let pace: CGFloat
    }

    // MARK: Ground

    /// Thickness of the strip of sand everything stands in. The beach is only
    /// a floor to plant things in, so it stays thin.
    var depth: CGFloat { min(max(petHeight * 0.1, 5), 14) }

    /// The line the items stand on: inside the strip, so the sand in front of
    /// them hides their feet.
    func groundLine(in size: CGSize) -> CGFloat { size.height - depth * 0.55 }

    /// The line the crabs walk on: on the front of the strip, so they are
    /// seen in full.
    func crabGround(in size: CGSize) -> CGFloat { size.height - depth * 0.3 }

    /// Items a screen of `size` holds at a step: the ceiling of the beach.
    /// It grows with the width, shrinks with the cat, since items are sized
    /// on it, and follows the step's density.
    func limit(for size: CGSize, intensity: SnowIntensity) -> Int {
        guard petHeight > 0 else { return 0 }
        let room = size.width / petHeight * Self.itemsPerCat * intensity.profile.density
        return min(Self.itemCap, max(1, Int(room)))
    }

    /// Crabs a screen of `size` holds at a step.
    func crabLimit(for size: CGSize, intensity: SnowIntensity) -> Int {
        guard petHeight > 0 else { return 0 }
        let room = size.width / petHeight * Self.crabsPerCat * intensity.profile.density
        return min(Self.crabCap, max(1, Int(room)))
    }

    // MARK: The wave

    /// Sends a wave in from one edge, or the other, at random. Whatever it
    /// passes goes the way the cat or the pointer would have sent it.
    mutating func wash(in size: CGSize, using random: inout some RandomNumberGenerator) {
        guard petHeight > 0, wave == nil, size.width > 0 else { return }
        let heading: CGFloat = Bool.random(using: &random) ? 1 : -1
        let pace = size.width / Self.waveTime
        wave = Wave(front: heading > 0 ? -Self.waveStart : size.width + Self.waveStart,
                    heading: heading, pace: pace)
    }

    /// How far outside the screen a wave starts and ends, so it is never seen
    /// to appear or vanish on the last pixel.
    static let waveStart: CGFloat = 12

    /// The front moves on, and the wave is done once it is past the far edge.
    private mutating func advanceWave(by dt: CGFloat, size: CGSize) {
        guard var wave else { return }
        wave.front += wave.heading * wave.pace * dt
        let over = wave.heading > 0 ? wave.front > size.width + Self.waveStart
                                    : wave.front < -Self.waveStart
        self.wave = over ? nil : wave
    }

    /// The stretch of beach the wave crosses this frame, so nothing slips
    /// between two frames of a wave that fast.
    private func waveBox(_ wave: Wave, dt: CGFloat, size: CGSize) -> CGRect {
        let reach = wave.pace * max(dt, 0.01) + 8
        let left = wave.heading > 0 ? wave.front - reach : wave.front
        return CGRect(x: left, y: 0, width: reach, height: size.height)
    }

    // MARK: Time

    /// Moves the beach on: items come up and a new one is raised when its
    /// time comes, crabs walk, and whatever the cat or the pointer crosses
    /// goes: castles fall, a ball rolls off and bursts, a parasol flies away,
    /// a crab runs before it dives. Returns the grains thrown up, at most
    /// `room`.
    mutating func advance(by dt: CGFloat, size: CGSize, intensity: SnowIntensity,
                          obstacles: [CGRect], room: Int,
                          using random: inout some RandomNumberGenerator) -> [Particle] {
        build(by: dt, size: size, intensity: intensity, obstacles: obstacles, using: &random)
        advanceWave(by: dt, size: size)
        var impacts = animate(by: dt)
        impacts += roam(by: dt, size: size, intensity: intensity, obstacles: obstacles, using: &random)
        var crossing = obstacles
        if let wave { crossing.append(waveBox(wave, dt: dt, size: size)) }
        return trample(obstacles: crossing, impacts: impacts, size: size, room: room,
                       using: &random)
    }

    /// A patch of sand the beach throws up on its own, with nothing to fall:
    /// a parasol going under where it lands, a crab diving.
    private struct Impact {
        let span: ClosedRange<CGFloat>
        /// Height of what went under, for the grains to start at.
        let top: CGFloat
        /// True for the crabs, which walk on the front of the strip.
        let front: Bool
        let count: Int
    }

    /// Items sent off by the cat or the pointer carry on: a ball rolls and
    /// bursts, a parasol flies and sinks where it lands. They are redrawn on
    /// every frame they move. Returns the sand thrown where one came down.
    private mutating func animate(by dt: CGFloat) -> [Impact] {
        guard items.contains(where: \.isMoving) else { return [] }
        var impacts: [Impact] = []
        var changed = false
        for index in items.indices where items[index].isMoving {
            items[index].motionAge += dt
            guard !items[index].isGone else {
                // A parasol is swallowed by the sand where it lands: that is
                // the spot that throws some up.
                if case .lift = items[index].motion {
                    let landed = items[index].drawnX, half = items[index].width / 2
                    impacts.append(Impact(span: landed - half...landed + half, top: 0,
                                          front: false, count: Self.grainsPerLanding))
                }
                continue
            }
            changed = true
        }
        let count = items.count
        items.removeAll(where: \.isGone)
        // The frame that moves something and the frame that takes it away both
        // have to reach the screen.
        if changed || items.count != count { version += 1 }
        return impacts
    }

    /// Items come up on a timer, one at a time, until the screen holds as
    /// many as the step allows. Those already up only finish coming up.
    private mutating func build(by dt: CGFloat, size: CGSize, intensity: SnowIntensity,
                                obstacles: [CGRect],
                                using random: inout some RandomNumberGenerator) {
        var changed = false
        for index in items.indices where items[index].age < items[index].settleTime {
            items[index].age += dt
            changed = true
        }
        // A narrower screen leaves its far items behind.
        if items.contains(where: { $0.span.lowerBound >= size.width }) {
            items.removeAll { $0.span.lowerBound >= size.width }
            changed = true
        }
        clock += dt
        if clock >= due {
            clock = 0
            due = CGFloat.random(in: Self.interval, using: &random) / intensity.profile.density
            if items.count < limit(for: size, intensity: intensity),
               let item = raise(size: size, obstacles: obstacles, using: &random) {
                items.append(item)
                changed = true
            }
        }
        if changed { version += 1 }
    }

    /// Looks for room for one more item, toy included: random spots, and the
    /// first that clears the other items and the cat wins. Nil when the beach
    /// is too full, or the screen too narrow, to place it.
    private func raise(size: CGSize, obstacles: [CGRect],
                       using random: inout some RandomNumberGenerator) -> BeachItem? {
        guard petHeight > 0 else { return nil }
        var draft = BeachItem.random(petHeight: petHeight, using: &random)
        // One ice-cream tricycle a screen is plenty: it is the loudest thing
        // here, so a second roll is taken rather than leaving the beach bare.
        if draft.kind == .iceCream, items.contains(where: { $0.kind == .iceCream }) {
            draft = BeachItem.random(petHeight: petHeight, using: &random)
        }
        guard draft.kind != .iceCream || !items.contains(where: { $0.kind == .iceCream })
        else { return nil }
        let gap = petHeight * Self.gap
        let extent = draft.span
        guard extent.upperBound - extent.lowerBound + 2 * gap < size.width else { return nil }
        for _ in 0..<Self.placementTries {
            let centre = CGFloat.random(in: (gap - extent.lowerBound)...(size.width - gap - extent.upperBound),
                                        using: &random)
            let item = draft.placed(at: centre)
            let span = item.span
            let crowded = items.contains {
                $0.span.lowerBound - gap < span.upperBound && span.lowerBound < $0.span.upperBound + gap
            }
            // Not under the cat either: it would fall before anyone saw it.
            guard !crowded,
                  !obstacles.contains(where: { Self.touches($0, span: span, height: item.height, in: size) })
            else { continue }
            return item
        }
        return nil
    }

    /// Crabs come out of the sand now and then, scuttle sideways, stop to look
    /// around, turn back, and go under again when their time is up. Returns
    /// the sand thrown by those that dived on the way.
    private mutating func roam(by dt: CGFloat, size: CGSize, intensity: SnowIntensity,
                               obstacles: [CGRect],
                               using random: inout some RandomNumberGenerator) -> [Impact] {
        var impacts: [Impact] = []
        crabClock += dt
        if crabClock >= crabDue {
            crabClock = 0
            crabDue = CGFloat.random(in: Self.crabInterval, using: &random)
                / intensity.profile.density
            if crabs.count < crabLimit(for: size, intensity: intensity),
               let crab = emerge(size: size, obstacles: obstacles, using: &random) {
                crabs.append(crab)
            }
        }
        for index in crabs.indices {
            crabs[index].age += dt
            // A crab whose time is up only sinks back under the sand.
            guard crabs[index].age < crabs[index].life else { continue }
            if crabs[index].isFleeing {
                // It runs flat out, then dives where it stands, or at the edge
                // of the screen rather than back into what startled it.
                let done = crabs[index].run(by: dt)
                let edge = crabs[index].x <= crabs[index].width / 2
                    || crabs[index].x >= size.width - crabs[index].width / 2
                if done || edge {
                    impacts.append(Impact(span: crabs[index].span,
                                          top: crabs[index].height * crabs[index].visibility,
                                          front: true, count: Self.grainsPerDive))
                    crabs[index].dive()
                }
                continue
            }
            if crabs[index].pause > 0 {
                crabs[index].pause -= dt
                continue
            }
            crabs[index].walk(by: dt)
            crabs[index].turnBack(within: size.width, margin: crabs[index].width)
            // Now and then it stops for a moment, or turns round.
            let roll = CGFloat.random(in: 0..<1, using: &random)
            if roll < 0.4 * dt {
                crabs[index].pause = CGFloat.random(in: 0.4...1.6, using: &random)
            } else if roll < 0.55 * dt {
                crabs[index].heading = -crabs[index].heading
            }
        }
        crabs.removeAll { $0.isGone }
        return impacts
    }

    /// A crab at a random spot, away from the cat and the pointer.
    private func emerge(size: CGSize, obstacles: [CGRect],
                        using random: inout some RandomNumberGenerator) -> Crab? {
        guard petHeight > 0 else { return nil }
        let draft = Crab.random(petHeight: petHeight, using: &random)
        guard draft.width * 4 < size.width else { return nil }
        for _ in 0..<Self.placementTries {
            let crab = draft.placed(at: CGFloat.random(in: draft.width...(size.width - draft.width),
                                                       using: &random))
            guard !obstacles.contains(where: {
                Self.touches($0, span: crab.span, height: crab.height, in: size)
            }) else { continue }
            return crab
        }
        return nil
    }

    // MARK: Destruction

    /// True when `obstacle` walks through something standing on `span`: it
    /// crosses the stretch while its feet are on the sand. The reach is the
    /// spring's own: a cat that hops still knocks things down, and what is
    /// taller than that reach is also hit by anything touching its upper part.
    private static func touches(_ obstacle: CGRect, span: ClosedRange<CGFloat>,
                                height: CGFloat, in size: CGSize) -> Bool {
        guard obstacle.maxY > size.height - max(WeatherField.trailReach, height) else { return false }
        return obstacle.minX <= span.upperBound && span.lowerBound <= obstacle.maxX
    }

    /// The cat or the pointer crosses the beach: castles and the rest fall
    /// where they stand, toy and all, a ball rolls off, a parasol flies away,
    /// a crab runs, and the sand goes up in a spray where anything fell.
    private mutating func trample(obstacles: [CGRect], impacts: [Impact], size: CGSize,
                                  room: Int,
                                  using random: inout some RandomNumberGenerator) -> [Particle] {
        var grains: [Particle] = []
        let ground = groundLine(in: size)

        // What came down on its own, before anything is touched this frame.
        for impact in impacts {
            throwSand(over: impact.span, from: impact.front ? crabGround(in: size) : ground,
                      up: impact.top, count: impact.count, room: room, into: &grains,
                      using: &random)
        }
        guard !obstacles.isEmpty, !items.isEmpty || !crabs.isEmpty else { return grains }

        var standing: [BeachItem] = []
        var fallen: [BeachItem] = []
        var sent = false
        for item in items {
            let touched = !item.isMoving && obstacles.contains {
                Self.touches($0, span: item.span, height: item.height, in: size)
            }
            guard touched else {
                standing.append(item)
                continue
            }
            if let motion = Self.motion(for: item, in: size, awayFrom: obstacles) {
                var moving = item
                moving.start(motion)
                standing.append(moving)
                sent = true
            } else {
                fallen.append(item)
            }
        }
        if sent || !fallen.isEmpty {
            items = standing
            version += 1
        }
        for item in fallen {
            let count = min(Self.grainsPerItem.upperBound,
                            max(Self.grainsPerItem.lowerBound, Int(item.width / 4)))
            throwSand(over: item.x - item.width / 2...item.x + item.width / 2, from: ground,
                      up: item.height * item.progress, count: count, room: room,
                      into: &grains, using: &random)
            if let toy = item.toy, let toyX = item.toyX {
                throwSand(over: toyX - toy.width / 2...toyX + toy.width / 2, from: ground,
                          up: toy.height * item.toyProgress, count: 3, room: room,
                          into: &grains, using: &random)
            }
        }

        // A crab would rather run than be walked over: it dives further off.
        for index in crabs.indices where !crabs[index].isFleeing {
            guard obstacles.contains(where: {
                Self.touches($0, span: crabs[index].span, height: crabs[index].height, in: size)
            }) else { continue }
            crabs[index].startle(towards: Self.side(of: obstacles, from: crabs[index].x))
        }
        return grains
    }

    /// The way a startled thing runs: away from whatever came down on it, and
    /// to the right when it straddles the thing.
    private static func side(of obstacles: [CGRect], from x: CGFloat) -> CGFloat {
        let middle = obstacles.reduce(0) { $0 + $1.midX } / CGFloat(max(1, obstacles.count))
        return middle <= x ? 1 : -1
    }

    /// What a touched item does rather than fall where it stands: a ball rolls
    /// off and bursts, a parasol, a deckchair and a surfboard take off, the
    /// ice-cream tricycle drives off the screen. Nil for everything else, the
    /// castles and the shells included.
    private static func motion(for item: BeachItem, in size: CGSize,
                               awayFrom obstacles: [CGRect]) -> BeachItem.Motion? {
        let away = side(of: obstacles, from: item.x)
        switch item.kind {
        case .ball:
            return .roll(heading: away, distance: item.width * ballRoll)
        case .parasol, .deckchair, .surfboard:
            return .lift(heading: away, distance: item.width * parasolDrift)
        case .iceCream:
            // It rolls the way it is built to face, handlebars first: a
            // tricycle does not back out, whatever came down on it. The
            // distance is whatever is left of the screen, plus its own half
            // width to clear the edge.
            let edge = item.facing > 0 ? size.width - item.x : item.x
            return .drive(heading: item.facing, distance: edge + item.width / 2,
                          pace: item.height * tricyclePace)
        default:
            return nil
        }
    }

    /// `count` grains thrown up from a stretch of the beach, at random
    /// heights up to `up` above `ground`, as long as `room` is not used up.
    private func throwSand(over span: ClosedRange<CGFloat>, from ground: CGFloat, up top: CGFloat,
                           count: Int, room: Int, into grains: inout [Particle],
                           using random: inout some RandomNumberGenerator) {
        for _ in 0..<count {
            guard grains.count < room else { return }
            let life = CGFloat.random(in: Self.grainLife, using: &random)
            grains.append(Particle(
                kind: .puff,
                x: CGFloat.random(in: span, using: &random),
                y: ground - CGFloat.random(in: 0...max(1, top), using: &random),
                radius: CGFloat.random(in: 1...2.4, using: &random),
                fallSpeed: 0,
                swayPhase: 0,
                swaySpeed: 0,
                swayAmplitude: 0,
                alpha: 0.9,
                velocityY: -CGFloat.random(in: Self.grainLift, using: &random),
                velocityX: CGFloat.random(in: -Self.grainSpread...Self.grainSpread, using: &random),
                life: life,
                startLife: life,
                variant: Int.random(in: 0..<BeachArt.grainVariants, using: &random)
            ))
        }
    }
}

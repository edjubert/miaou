import CoreGraphics
import Foundation

/// How hard it snows: the five steps of the settings reglette, from a few
/// particles to a wind-driven blizzard. Step 3 is the reference snowfall, the
/// one an untouched install gets. Ported from CadencR's season mode, where
/// each step is a superset of the one below: more particles, falling faster,
/// swinging wider and drifting further, wind only once it reads as a storm.
enum EffectStep: Int, CaseIterable, Identifiable {
    case flurry = 1
    case light = 2
    case snow = 3
    case storm = 4
    case blizzard = 5

    static let `default` = EffectStep.snow

    var id: Int { rawValue }

    var label: String { L10n.t("season.intensity.\(rawValue)") }

    var profile: WeatherProfile {
        switch self {
        case .flurry: return WeatherProfile(density: 0.30, fallSpeed: 0.80, sway: 0.80, wind: 0)
        case .light: return WeatherProfile(density: 0.55, fallSpeed: 0.90, sway: 0.90, wind: 0)
        case .snow: return WeatherProfile(density: 1.00, fallSpeed: 1.00, sway: 1.00, wind: 0)
        case .storm: return WeatherProfile(density: 1.90, fallSpeed: 1.30, sway: 1.40, wind: 45)
        case .blizzard: return WeatherProfile(density: 3.10, fallSpeed: 1.65, sway: 1.90, wind: 110)
        }
    }

    /// Reads the stored step. Anything the reglette could not have written
    /// falls back to the reference snowfall instead of an extreme.
    static func stored(_ value: Any?) -> EffectStep {
        guard let number = value as? Int, let step = EffectStep(rawValue: number) else {
            return .default
        }
        return step
    }
}

/// The four knobs one step drives.
struct WeatherProfile {
    let density: CGFloat
    let fallSpeed: CGFloat
    let sway: CGFloat
    /// Horizontal push in points per second, on top of each particle's own
    /// drift; only the storm and blizzard steps use it.
    let wind: CGFloat
}

/// One particle. Most fall from the sky; a mote is snow thrown up by a sweep,
/// which comes back down under its own gravity and fades away.
struct Particle {
    enum Kind {
        case falling
        /// A rain drop. Its position is the leading tip of the streak.
        case drop
        /// Lifted by the cat or the pointer: gravity, no landing.
        case mote
    }

    var kind: Kind = .falling
    var x: CGFloat
    var y: CGFloat
    var radius: CGFloat
    /// Terminal speed before the step multiplier.
    var fallSpeed: CGFloat
    var swayPhase: CGFloat
    var swaySpeed: CGFloat
    var swayAmplitude: CGFloat
    var alpha: CGFloat
    /// Vertical drift, eased toward `fallSpeed` so a particle accelerates
    /// instead of starting at full speed. A mote keeps its own velocity.
    var velocityY: CGFloat = 1.5
    var velocityX: CGFloat = 0
    /// Seconds a mote stays in the air, and the value it started at, used
    /// for the fade.
    var life: CGFloat = .infinity
    var startLife: CGFloat = .infinity
    /// Swirl left over from a shaken snow globe, in points per second: it
    /// dies out in about a second and leaves the fall untouched.
    var shakeX: CGFloat = 0
    var shakeY: CGFloat = 0
    /// Which sprite the view draws: petals come in several shapes and
    /// colours, particles and drops ignore it.
    var variant: Int = 0
    /// A droplet thrown up by a splash. Water is drawn plain, never as a leaf
    /// of the season it falls in.
    var water: Bool = false
    var splashFloor: CGFloat = .infinity
    /// A particle that turns on itself as it falls: its own angle and speed, and a
    /// tumble that squashes it sideways as if it showed its edge.
    var spin: CGFloat = 0
    var spinSpeed: CGFloat = 0
    var tumble: CGFloat = 0
    var tumbleSpeed: CGFloat = 0
    /// A flake that slipped off a roof, or a drop falling in front of the
    /// windows. Both keep falling to the ground.
    var passesRoofs = false
}

/// Who clears the bank: the cat walking through it, the pointer wiping it,
/// or the weather itself (the slow thaw, a desktop switch sinking the bank,
/// Santa's sleigh). The counters credit what each one removes.
enum SnowCleaner {
    case cat
    case pointer
    case automatic
}

/// One pass over the bank: what crosses it, and who does the clearing.
struct Sweep {
    let rect: CGRect
    let cleaner: SnowCleaner
}

/// One screen's snowfall, and the drift it piles up along the bottom edge.
/// Pure: the view only draws what `advance` produced, so the whole motion
/// is testable without a window.
struct WeatherField {
    /// Width of one drift column, in points. Small enough to read as a
    /// curve, wide enough to keep the array in the hundreds.
    static let columnWidth: CGFloat = 6
    /// Deepest drift, in points. A screen-wide snow bank thicker than this
    /// hides the Dock.
    static let deepestDrift: CGFloat = 26
    /// Flakes a calm screen holds, before the step multiplies them. A full
    /// screen needs far more than an app window to read as snow, hence the
    /// floor: below it the fall looks like dust.
    static let calmParticles = 60
    static let particleCap = 320
    /// Slow melt, in points per second, once the drift is deeper than a
    /// dusting: snow on a screen does not stay forever.
    static let meltRate: CGFloat = 0.08
    static let meltFloor: CGFloat = 1.5
    /// Half-width of the slope the cat leaves at the edge of its trail.
    static let trailRamp: CGFloat = 10
    /// Half-width of the hole the pointer wipes as it crosses the bank.
    static let pointerRadius: CGFloat = 12
    /// How close to the bottom edge a footprint must reach for the cat to
    /// plough the bank. A hop lifts the cat by up to half its height.
    static let trailReach: CGFloat = 60
    /// Puffs a single sweep may throw, and how many may live at once: a fast
    /// stroke clears hundreds of columns and must not become a snowstorm.
    static let motesPerSweep = 7
    static let moteCap = 90
    /// Snow globe impulse, and how fast the swirl dies out.
    static let shakeSpread: ClosedRange<CGFloat> = -300...300
    static let shakeLift: ClosedRange<CGFloat> = 60...260
    static let shakeDecay: CGFloat = 2.2
    /// Puffs fly up, come back under gravity and fade over their short life.
    static let moteGravity: CGFloat = 700
    static let moteLife: ClosedRange<CGFloat> = 0.7...1.3
    static let moteLift: ClosedRange<CGFloat> = 70...190
    static let moteSpread: CGFloat = 55

    /// How long the bank takes to sink away after a desktop change.
    static let collapseDuration: CGFloat = 0.35

    /// Colours of the leaves, gold to red: `WeatherView.leafColours` holds the
    /// matching palette.
    static let leafColours = 5
    /// Size of one leaf on the bed, in points: a leaf that lands adds a single
    /// blade of its own colour, the size of the leaves still in the air, so the
    /// bed is a heap of recognisable leaves and not of grains.
    static let leafCell: CGFloat = 9
    /// One leaf of the bed: how thick it lies, which colour, and which of the
    /// two shapes the fall draws.
    struct LeafRow {
        var height: CGFloat
        var tint: Int
        var shape: Int
    }

    private(set) var particles: [Particle] = []
    struct RainRipple {
        let center: CGPoint
        var age: CGFloat = 0
        static let lifetime: CGFloat = 0.32
    }
    private(set) var rainRipples: [RainRipple] = []
    static let rainRippleCap = 36
    private(set) var drift: [CGFloat] = []
    /// The rows of leaves piled in each column, oldest at the bottom.
    private(set) var rows: [[LeafRow]] = []
    private var collapseFrom: [CGFloat] = []
    private var collapseLeft: CGFloat = 0
    /// Refill credit, so particles appear at a steady rate.
    private var spawnCredit: CGFloat = 0
    /// What falls: snow piles up along the bottom edge, rain only runs down.
    let weather: Weather
    /// A flower planted by a petal that landed: where, which sprite, and how
    /// long it has been growing.
    struct Bloom {
        let x: CGFloat
        let variant: Int
        var age: CGFloat
    }

    /// The spring bed: grass that grows on its own clock, and the flowers the
    /// petals plant where they land. It owes nothing to the snow's bank.
    private(set) var blooms: [Bloom] = []
    private(set) var grass: CGFloat = 0
    /// Flowers the bed holds before nothing more takes root. It only guards
    /// against runaway growth, so it is set well above what a screen reads
    /// as full: at 260 a mown gap had no room left to come back.
    static let bloomCap = 520
    /// How much grass is left, column by column: the cat and the pointer cut
    /// it to nothing, and it grows back at this rate.
    private(set) var cut: [CGFloat] = []
    /// Seconds the grass takes to reach the bed height. Slow on purpose: the
    /// bed fills over several minutes.
    static let grassRamp: CGFloat = 450
    /// Seconds a mown patch takes to close. Faster than the first growth, as
    /// cut grass does: a gap in a lawn fills in a handful of seconds, not in
    /// the seven minutes the whole bed needs.
    static let regrowRamp: CGFloat = 30

    /// How tall the bed may grow, in points. A tall cat ploughs a deeper bed,
    /// so the same weather reads the same against it whatever the pet size.
    let bedHeight: CGFloat

    /// The bed is a third of the cat. The settings size it from the cat's
    /// height without its decoration, and the summer beach reads the cat's
    /// height back from the bed, so the two share this figure.
    static let bedsPerCat: CGFloat = 3

    /// The summer beach, run by the beach weather alone. Its grains are motes
    /// of this field: the beach throws them, `dispatch` lands them.
    private(set) var beach: Beach
    /// The Halloween night, when the season has it.
    private(set) var halloween: Halloween
    /// Santa's sleigh, while it crosses the snow after a desktop switch at
    /// Christmas.
    private(set) var sleigh: Sleigh?

    // MARK: Snow counters

    /// Bank width cleared since the last `collectStats()`, in points, by
    /// who cleared it. A column counts its width times the share of its
    /// snow the sweep took, so crossing a screen counts its width. The
    /// view converts the points to real meters at its screen's own scale.
    private(set) var clearedByCat: CGFloat = 0
    private(set) var clearedByPointer: CGFloat = 0
    private(set) var clearedAutomatically: CGFloat = 0
    /// Snow mass that landed since the last `collectStats()`, on the
    /// ground and on the roofs: points of depth summed over the columns.
    /// `collectStats` averages it over the bank's columns.
    private(set) var fallen: CGFloat = 0

    /// Hands the accumulated counters to the caller and zeroes them, so the
    /// view can persist them without counting twice. The fallen mass is
    /// averaged over the bank's columns: a forecast reads centimeters of
    /// snow per square meter, not the sum over every column of the screen.
    mutating func collectStats() -> SnowStats.Delta {
        let columns = max(1, CGFloat(drift.count))
        let delta = SnowStats.Delta(cat: clearedByCat, pointer: clearedByPointer,
                                    automatic: clearedAutomatically,
                                    fallen: fallen / columns)
        clearedByCat = 0
        clearedByPointer = 0
        clearedAutomatically = 0
        fallen = 0
        return delta
    }

    /// Credits cleared bank width to one cleaner. Only snow is counted:
    /// the leaf bed and the grass owe nothing to these counters.
    private mutating func credit(_ width: CGFloat, to cleaner: SnowCleaner) {
        guard weather == .snow, width > 0 else { return }
        switch cleaner {
        case .cat: clearedByCat += width
        case .pointer: clearedByPointer += width
        case .automatic: clearedAutomatically += width
        }
    }

    /// Credits landed snow height to the fallen counter.
    private mutating func creditFallen(_ height: CGFloat) {
        guard weather == .snow, height > 0 else { return }
        fallen += height
    }

    init(weather: Weather = .snow, bedHeight: CGFloat = WeatherField.deepestDrift) {
        self.weather = weather
        self.bedHeight = bedHeight
        self.beach = Beach(petHeight: bedHeight * Self.bedsPerCat)
        self.halloween = Halloween(petHeight: bedHeight * Self.bedsPerCat)
    }

    /// The cat or the pointer crosses the bed: the flowers it passes are cut,
    /// and the clippings go up in the air. The grass stays, it grows back on
    /// its own clock.
    private mutating func mow(obstacles: [CGRect], size: CGSize,
                              using random: inout some RandomNumberGenerator) {
        guard !obstacles.isEmpty, !blooms.isEmpty || !cut.isEmpty else { return }
        for obstacle in obstacles {
            guard obstacle.maxY > size.height - Self.trailReach else { continue }
            for bloom in blooms where obstacle.minX <= bloom.x && bloom.x <= obstacle.maxX {
                lift(1, at: CGPoint(x: bloom.x, y: size.height), using: &random)
            }
            blooms.removeAll { obstacle.minX <= $0.x && $0.x <= obstacle.maxX }
            // The grass is cut too, and grows back on its own.
            for index in cut.indices {
                let x = (CGFloat(index) + 0.5) * Self.columnWidth
                guard obstacle.minX - Self.columnWidth <= x,
                      x <= obstacle.maxX + Self.columnWidth, cut[index] > 0.2 else { continue }
                cut[index] = 0
                lift(0.6, at: CGPoint(x: x, y: size.height), using: &random)
            }
        }
    }

    /// A petal that reached the ground plants a flower there, in its own
    /// colour. The bed keeps the last few hundred and forgets the rest.
    /// The grass left at `x`, from 0 where it was just cut to 1 where it
    /// stands.
    func grassLeft(at x: CGFloat) -> CGFloat {
        guard !cut.isEmpty else { return 1 }
        let index = min(cut.count - 1, max(0, Int(x / Self.columnWidth)))
        return cut[index]
    }

    private mutating func fitCut(to size: CGSize) {
        let columns = max(1, Int(ceil(size.width / Self.columnWidth)))
        if cut.count != columns {
            var resized = Array(repeating: CGFloat(1), count: columns)
            for index in 0..<min(columns, cut.count) { resized[index] = cut[index] }
            cut = resized
        }
    }

    private mutating func plant(at x: CGFloat, variant: Int) {
        // A flower never leaves on its own: only the cat or the pointer can
        // cut one. Once the bed is full, nothing more takes root.
        guard blooms.count < Self.bloomCap else { return }
        blooms.append(Bloom(x: x, variant: variant, age: 0))
    }

    /// A field with an existing bank, so the melt can be exercised without
    /// waiting for minutes of snowfall.
    init(drift: [CGFloat]) {
        self.weather = .snow
        self.bedHeight = WeatherField.deepestDrift
        self.beach = Beach(petHeight: WeatherField.deepestDrift * Self.bedsPerCat)
        self.halloween = Halloween(petHeight: WeatherField.deepestDrift * Self.bedsPerCat)
        self.drift = drift
    }

    var isEmpty: Bool {
        particles.isEmpty && rainRipples.isEmpty && drift.allSatisfy { $0 < 0.1 }
            && roofSnow.values.allSatisfy { $0.total < 0.1 }
    }

    /// Particles the step asks for on a screen of `size`. A drop is much
    /// thinner than a particle, so rain needs more of them to read as rain.
    static func targetParticles(size: CGSize, intensity: EffectStep,
                             weather: Weather = .snow) -> Int {
        let calm = (size.width * size.height / 9_000).rounded()
        let base = min(max(calm, CGFloat(calmParticles)), 160)
        let width: CGFloat
        switch weather {
        case .rain: width = Self.rainDensity(for: intensity)
        case .petals, .rosePetals: width = Self.petalDensity
        case .leaves: width = Self.leafDensity
        case .none, .snow, .beach, .halloween: width = 1
        }
        let target = base * intensity.profile.density * width
        let cap = weather == .rain ? Self.rainCap : particleCap
        return min(cap, max(8, Int(target.rounded())))
    }

    /// Rain drops cover far less of the screen than snow particles: a thin streak
    /// reads as almost nothing, so the count is scaled up. The two softest
    /// steps scale less: a drizzle with the same multiplier fills the screen
    /// and reads as a storm.
    static func rainDensity(for intensity: EffectStep) -> CGFloat {
        switch intensity {
        case .flurry: return 1.2
        case .light: return 2.0
        case .snow, .storm, .blizzard: return 3.4
        }
    }
    /// A drop is cheaper to draw and far less noticeable than a particle, so the
    /// rain may hold more of them without becoming a storm over the windows.
    static let rainCap = 480
    /// Rain closer to the viewer still reaches the ground when a window
    /// takes up most of the screen.
    static let foregroundRainShare: CGFloat = 0.35
    /// Petals are wider than particles: fewer of them cover the same screen, and
    /// the bed needs more of them to grow.
    static let petalDensity: CGFloat = 1.6
    /// Leaves are bigger than a petal: fewer of them fill the screen.
    static let leafDensity: CGFloat = 0.8
    /// A petal weighs more than a particle of the same size in the bed: the
    /// grass grows visibly in a minute instead of a quarter of an hour.
    static let petalMass: CGFloat = 6.5
    /// Height of the band along the bottom edge where the pointer touches the
    /// ground and rain splashes.
    static let splashBand: CGFloat = 48
    /// Droplets one splash throws, how long they live and how high they go.
    static let splashDrops = 4
    /// A drop landing on the edge throws fewer droplets than a touch does:
    /// dozens of them land every second.
    static let groundSplashDrops = 2
    static let splashLife: ClosedRange<CGFloat> = 0.18...0.32
    static let splashGravity: CGFloat = 440

    /// Flakes still in the air, and those already on the ground: the view
    /// draws the drift, the particles fall in front of it.
    mutating func advance<R: RandomNumberGenerator>(by elapsed: CGFloat,
                                                    size: CGSize,
                                                    intensity: EffectStep,
                                                    obstacles: [CGRect] = [],
                                                    pointerObstacles: [CGRect] = [],
                                                    roofs: [Roof] = [],
                                                    using random: inout R) {
        // A late callback is most apparent on fast rain streaks. Limit how
        // far they catch up in one frame while allowing a 30 Hz refresh.
        let dt = min(max(elapsed, 0), weather == .rain ? 1.0 / 30 : 0.05)
        guard size.width > 0, size.height > 0 else { return }
        let profile = intensity.profile
        for index in rainRipples.indices { rainRipples[index].age += dt }
        rainRipples.removeAll { $0.age >= RainRipple.lifetime }
        if weather == .halloween {
            // Nothing falls on Halloween: the graves and the bats run on their
            // own clocks, and a touch leaves a cloud or a heap of bones.
            halloween.advance(by: dt, size: size, intensity: intensity,
                              obstacles: obstacles, using: &random)
            return
        }
        if weather == .beach {
            // Nothing falls on the beach: it runs on its own clock, and only
            // the grains a fallen item threw up are in the air.
            let grains = beach.advance(by: dt, size: size, intensity: intensity,
                                       obstacles: obstacles, room: Beach.grainCap - motes,
                                       using: &random)
            dispatch(by: dt, size: size, profile: profile, roofs: roofs, using: &random)
            particles.append(contentsOf: grains)
            return
        }
        if weather == .petals {
            // The grass grows on its own: it never waits for a petal. The
            // petals only plant flowers where they land.
            // Slow on purpose: the bed takes minutes to fill, not seconds.
            grass = min(bedHeight, grass + bedHeight * dt / Self.grassRamp)
            for index in blooms.indices { blooms[index].age += dt }
            fitCut(to: size)
            for index in cut.indices { cut[index] = min(1, cut[index] + dt / Self.regrowRamp) }
            spawn(by: dt, size: size, intensity: intensity, using: &random)
            dispatch(by: dt, size: size, profile: intensity.profile, roofs: roofs, using: &random)
            mow(obstacles: obstacles + pointerObstacles, size: size, using: &random)
            return
        }
        // Rain and rose petals leave no bank to update.
        guard weather.settles else {
            spawn(by: dt, size: size, intensity: intensity, using: &random)
            dispatch(by: dt, size: size, profile: profile, roofs: roofs, using: &random)
            return
        }
        fitDrift(to: size)
        if weather == .snow { reconcile(roofs: roofs, using: &random) }
        spawn(by: dt, size: size, intensity: intensity, using: &random)
        dispatch(by: dt, size: size, profile: profile, roofs: roofs, using: &random)
        // The runner of Santa's sleigh clears the bank it crosses, as the cat
        // does, the same way and in the same spray. Each sweep keeps its own
        // cleaner, so the counters know who removed what.
        var sweeps = obstacles.map { Sweep(rect: $0, cleaner: .cat) }
        sweeps.append(contentsOf: pointerObstacles.map { Sweep(rect: $0, cleaner: .pointer) })
        if let swept = advanceSleigh(by: dt, size: size) {
            sweeps.append(Sweep(rect: swept, cleaner: .automatic))
        }
        clear(sweeps, size: size, using: &random)
        collapse(by: dt)
        // Grass and leaves do not melt: those beds only grow while the season
        // lasts, and a desktop change still clears them. Snow keeps its slow
        // melt, on the ground and on every roof. Every roof sheds its small
        // clumps, whatever it holds.
        if weather == .snow {
            melt(by: dt)
            meltRoofs(by: dt)
        }
        slideRoofs(by: dt, using: &random)
    }

    /// The cat walks through the bank: it clears the snow under itself and
    /// leaves a slope on each side, so the trail reads as shoved aside.
    private mutating func clear(_ sweeps: [Sweep], size: CGSize,
                                using random: inout some RandomNumberGenerator) {
        guard !sweeps.isEmpty, !drift.isEmpty else { return }
        var liftLeft = Self.motesPerSweep
        for sweep in sweeps {
            let obstacle = sweep.rect
            // Only a footprint that reaches the bottom edge ploughs the bank.
            guard obstacle.maxY > size.height - Self.trailReach else { continue }
            for column in drift.indices {
                let x = (CGFloat(column) + 0.5) * Self.columnWidth
                let outside = max(obstacle.minX - x, x - obstacle.maxX, 0)
                guard outside < Self.trailRamp else { continue }
                let factor = min(1, outside / Self.trailRamp)
                let before = drift[column]
                let removed = before * (1 - factor)
                drift[column] *= factor
                // The column counts its width times the share of its snow
                // the sweep took: full under the body, a slope at the flanks.
                if before > 0 {
                    credit(Self.columnWidth * removed / before, to: sweep.cleaner)
                }
                // The leaf bed is its rows: a paw takes the top ones, the way
                // it takes the top of the heap.
                if weather == .leaves {
                    wipeRows(ofColumn: column, to: drift[column])
                    drift[column] = rows[column].reduce(0) { $0 + $1.height }
                }
                // The snow that leaves the bank is thrown in the air, not
                // deleted: it comes back down and fades.
                guard removed > 0.25, liftLeft > 0, motes < Self.moteCap else { continue }
                liftLeft -= 1
                lift(removed, at: CGPoint(x: x, y: size.height - drift[column]),
                     using: &random)
            }
        }
    }

    /// Number of motes currently in the air.
    var motes: Int { particles.count { $0.kind == .mote } }

    /// Throws a small clump of snow up from `point`, one particle per point
    /// of bank height removed.
    private mutating func lift(_ removed: CGFloat, at point: CGPoint,
                               cap: Int = WeatherField.moteCap,
                               using random: inout some RandomNumberGenerator) {
        let count = min(3, max(1, Int(removed)))
        for _ in 0..<count {
            guard motes < cap else { return }
            let life = CGFloat.random(in: Self.moteLife, using: &random)
            particles.append(Particle(
                kind: .mote,
                x: point.x + CGFloat.random(in: -6...6, using: &random),
                y: point.y,
                radius: CGFloat.random(in: 0.8...2, using: &random),
                fallSpeed: 0,
                swayPhase: 0,
                swaySpeed: 0,
                swayAmplitude: 0,
                alpha: 0.9,
                velocityY: -CGFloat.random(in: Self.moteLift, using: &random),
                velocityX: CGFloat.random(in: -Self.moteSpread...Self.moteSpread, using: &random),
                life: life,
                startLife: life,
                variant: sweptVariant(at: point.x, using: &random)
            ))
        }
    }

    /// The sprite a mote of what was swept up takes: a petal or a grass
    /// clipping in spring, a leaf bit in the colours of the bed it came from
    /// in autumn, the plain grain otherwise.
    private func sweptVariant<R: RandomNumberGenerator>(at x: CGFloat,
                                                        using random: inout R) -> Int {
        switch weather {
        case .petals:
            return clippingVariant(using: &random)
        case .leaves:
            let column = min(rows.count - 1, max(0, Int(x / Self.columnWidth)))
            let laid = rows.indices.contains(column) ? rows[column].last?.tint : nil
            let tint = laid ?? Int.random(in: 0..<Self.leafColours, using: &random)
            return tint * 2 + Int.random(in: 0...1, using: &random)
        case .none, .snow, .rain, .rosePetals, .beach, .halloween:
            return 0
        }
    }

    /// A sprite for the weather: a falling petal picks a blossom, a leaf picks
    /// one of the five colours and two shapes, snow and rain ignore it, so
    /// their own random sequence never shifts between two runs of the same
    /// field.
    private func variant<R: RandomNumberGenerator>(using random: inout R) -> Int {
        switch weather {
        case .petals, .rosePetals:
            return Int.random(in: 0..<WeatherView.petalVariants, using: &random)
        case .leaves: return Int.random(in: 0..<WeatherView.leafVariants, using: &random)
        case .none, .snow, .rain, .beach, .halloween: return 0
        }
    }

    /// What a cut tuft throws: two thirds grass clippings, the rest blossom
    /// knocked off with them.
    private func clippingVariant<R: RandomNumberGenerator>(using random: inout R) -> Int {
        guard weather == .petals else { return 0 }
        let green = Int.random(in: 0..<3, using: &random) < 2
        guard green else { return Int.random(in: 0..<WeatherView.petalVariants, using: &random) }
        return WeatherView.petalVariants
            + Int.random(in: 0..<WeatherView.clippingVariants, using: &random)
    }

    /// A small splash where the pointer touches the ground: a few droplets
    /// thrown up and gone in a third of a second. Nothing joins the bank,
    /// rain or not.
    mutating func splash(at point: CGPoint, drops: Int = WeatherField.splashDrops,
                         using random: inout some RandomNumberGenerator) {
        var room = Self.moteCap - motes
        splash(RainImpact(point: point, surface: .ground), drops: drops,
               room: &room, using: &random)
    }

    private mutating func splash(_ impact: RainImpact, drops: Int, room: inout Int,
                                 using random: inout some RandomNumberGenerator) {
        let point = impact.point
        if impact.surface == .ground, rainRipples.count < Self.rainRippleCap,
           weather == .rain || (weather == .leaves && driftHeight(at: point.x) < 0.5) {
            rainRipples.append(RainRipple(center: CGPoint(x: point.x, y: point.y - 3)))
        }
        let count = max(0, min(drops, room))
        room -= count
        for index in 0..<count {
            let life = CGFloat.random(in: Self.splashLife, using: &random)
            let vx: CGFloat
            let vy: CGFloat
            let floor: CGFloat
            switch impact.surface {
            case .ground:
                let direction: CGFloat = index.isMultiple(of: 2) ? -1 : 1
                vx = direction * .random(in: 20...53, using: &random)
                vy = -.random(in: 44...82, using: &random)
                floor = point.y
            case .roof:
                let direction: CGFloat = index.isMultiple(of: 2) ? -1 : 1
                vx = direction * .random(in: 16...45, using: &random)
                vy = -.random(in: 30...61, using: &random)
                floor = point.y
            case let .flank(outward):
                vx = outward * .random(in: 24...60, using: &random)
                vy = .random(in: -38...24, using: &random)
                floor = .infinity
            }
            particles.append(Particle(
                kind: .mote,
                x: point.x,
                y: point.y - (impact.surface == .ground ? 1 : 0),
                radius: CGFloat.random(in: 0.55...1.25, using: &random),
                fallSpeed: 0,
                swayPhase: 0,
                swaySpeed: 0,
                swayAmplitude: 0,
                alpha: 0.85,
                velocityY: vy,
                velocityX: vx,
                life: life,
                startLife: life,
                water: true,
                splashFloor: floor
            ))
        }
    }

    /// The drift height under `x`, in points.
    func driftHeight(at x: CGFloat) -> CGFloat {
        guard !drift.isEmpty, WeatherField.columnWidth > 0 else { return 0 }
        let index = min(drift.count - 1, max(0, Int(x / WeatherField.columnWidth)))
        return drift[index]
    }

    /// One roof the snow can pile on: a window's top edge, in this field's
    /// own coordinates, y growing down. Nothing here knows it is a window:
    /// the caller turns the observed surfaces into roofs, the field only
    /// sees a ledge to land on.
    struct Roof {
        let id: CGWindowID
        let x: CGFloat
        let y: CGFloat
        let width: CGFloat
        /// The window's own sides, when the caller knows them: a drop the
        /// wind pushes into a window splashes on the flank it crosses. Nil
        /// when the caller only has a ledge to offer.
        var left: CGFloat?
        var right: CGFloat?
        /// The window's height, for the same flank hits.
        var height: CGFloat = 0

        var frame: CGRect? {
            guard let left, let right, right > left, height > 0 else { return nil }
            return CGRect(x: left, y: y, width: right - left, height: height)
        }
    }

    /// The snow one roof holds: where the roof stood when the snow piled up,
    /// and the drift along it. A window that moves, resizes or closes takes
    /// none of it along: the snow becomes falling particles again.
    struct RoofSnow {
        let id: CGWindowID
        let x: CGFloat
        let y: CGFloat
        let width: CGFloat
        /// The bank along the roof, one entry per column. The field is the
        /// only writer: the view reads what `advance` produced.
        var drift: [CGFloat]
        /// Seconds until the next clump slides off, a new draw each time.
        var slideIn: CGFloat

        /// Total snow the roof carries, in points of bank.
        var total: CGFloat { drift.reduce(0, +) }
    }

    /// Deepest drift a roof may hold, in points: a window's edge is narrower
    /// than a screen's bottom, and the bank must not bury the title bar.
    static let roofDrift: CGFloat = 9
    /// Share of the snow that reaches a roof and sticks there. The rest has
    /// had its chance and falls past every roof: a ledge, not a second
    /// ground.
    static let roofRetention: CGFloat = 0.5
    /// Seconds a roof waits between two slides, and how many columns one
    /// slide takes: snow on a window does not pile for long, it sheds in
    /// small clumps.
    static let roofSlideDelay: ClosedRange<CGFloat> = 3...8
    static let roofSlideColumns: ClosedRange<Int> = 4...9
    /// Flakes a moving window may drop on top of a saturated fall: the
    /// ambient snow fills the particle cap on its own at the hardest steps,
    /// and without this headroom a full screen would swallow the snow a
    /// window releases instead of letting it fall.
    static let releaseRoom = 90

    /// The snow heaped on the roofs, by window. Empty until a settling
    /// season sends roofs in.
    private(set) var roofSnow: [CGWindowID: RoofSnow] = [:]
    /// True on the frame a roof gave its snow back: the bank layers must
    /// redraw at once instead of waiting for the next throttled pass.
    private(set) var roofsChanged = false

    /// The redraw has caught up with the roofs: the flag clears until a roof
    /// gives its snow back again.
    mutating func roofsRedrawn() { roofsChanged = false }

    /// The drift height at `x` on one roof, in points, zero off its span.
    func roofDriftHeight(_ snow: RoofSnow, at x: CGFloat) -> CGFloat {
        guard !snow.drift.isEmpty, Self.columnWidth > 0 else { return 0 }
        let index = min(snow.drift.count - 1,
                        max(0, Int((x - snow.x) / Self.columnWidth)))
        return snow.drift[index]
    }

    struct RainImpact {
        enum Surface: Equatable {
            case ground, roof, flank(outward: CGFloat)
        }

        let point: CGPoint
        let surface: Surface
    }

    /// The first visible edge crossed by the drop's tip between frames.
    /// WindowServer supplies the frames in front-to-back order.
    static func rainImpact(from start: CGPoint, to end: CGPoint, roofs: [Roof],
                           in size: CGSize, groundY: CGFloat) -> RainImpact? {
        let dx = end.x - start.x
        let dy = end.y - start.y
        guard dy > 0 else { return nil }

        var result: RainImpact?
        var first = CGFloat.infinity
        if end.y >= groundY {
            first = max(0, (groundY - start.y) / dy)
            let x = start.x + dx * first
            if x >= 0, x <= size.width {
                result = RainImpact(point: CGPoint(x: x, y: groundY), surface: .ground)
            }
        }

        func consider(_ fraction: CGFloat, at point: CGPoint, surface: RainImpact.Surface,
                      window index: Int) {
            guard fraction >= 0, fraction <= 1, fraction < first,
                  point.x >= 0, point.x <= size.width, point.y >= 0,
                  point.y < size.height,
                  !roofs[..<index].contains(where: { $0.frame?.contains(point) == true })
            else { return }
            first = fraction
            result = RainImpact(point: point, surface: surface)
        }

        for (index, roof) in roofs.enumerated() {
            // The flat top stops inside the rounded corners. A top flush
            // with the display edge leaves room for rain to enter the screen.
            if roof.y > 0, roof.width > 0, start.y <= roof.y, end.y >= roof.y {
                let fraction = (roof.y - start.y) / dy
                let x = start.x + dx * fraction
                if x >= roof.x, x <= roof.x + roof.width {
                    consider(fraction, at: CGPoint(x: x, y: roof.y), surface: .roof, window: index)
                }
            }

            guard dx != 0, let frame = roof.frame else { continue }
            let side = dx > 0 ? frame.minX : frame.maxX
            guard dx > 0 ? start.x <= side && side <= end.x : end.x <= side && side <= start.x
            else { continue }
            let fraction = (side - start.x) / dx
            let y = start.y + dy * fraction
            if y >= frame.minY, y < frame.maxY {
                consider(fraction, at: CGPoint(x: side, y: y),
                         surface: .flank(outward: dx > 0 ? -1 : 1), window: index)
            }
        }
        return result
    }

    /// The first roof under a particle, the one whose edge it meets first on
    /// its way down: the topmost at its x, snow included. Nil off every
    /// roof's span, and for a particle that already had its chance and fell
    /// past. A roof whose edge the particle has already fallen past is
    /// behind the window now: it must not catch anything from below.
    private func roofUnder(_ particle: Particle) -> (id: CGWindowID, top: CGFloat)? {
        guard !particle.passesRoofs else { return nil }
        var first: (id: CGWindowID, top: CGFloat)?
        for snow in roofSnow.values
        where snow.x <= particle.x && particle.x <= snow.x + snow.width {
            let top = snow.y - roofDriftHeight(snow, at: particle.x)
            guard top >= particle.y - particle.radius else { continue }
            if first == nil || top < first!.top { first = (snow.id, top) }
        }
        return first
    }

    /// Brings the roof snow in line with the roofs standing now: a roof that
    /// moved, resized or left drops what it carried, as falling particles
    /// wherever it stood, and the rest keeps its bank.
    private mutating func reconcile<R: RandomNumberGenerator>(roofs: [Roof],
                                                              using random: inout R) {
        var kept: [CGWindowID: RoofSnow] = [:]
        for roof in roofs {
            guard roof.width > 0, roof.y > 0 else { continue }
            if let snow = roofSnow[roof.id],
               snow.x == roof.x, snow.y == roof.y, snow.width == roof.width {
                kept[roof.id] = snow
                continue
            }
            if let old = roofSnow[roof.id] { release(old, using: &random) }
            let columns = max(1, Int(ceil(roof.width / Self.columnWidth)))
            kept[roof.id] = RoofSnow(id: roof.id, x: roof.x, y: roof.y,
                                     width: roof.width,
                                     drift: Array(repeating: 0, count: columns),
                                     slideIn: CGFloat.random(in: Self.roofSlideDelay,
                                                             using: &random))
        }
        for (id, snow) in roofSnow where kept[id] == nil {
            release(snow, using: &random)
        }
        roofSnow = kept
    }

    /// Drops the snow one roof carried back into the fall, spread along the
    /// span it lay on: it comes down again under its own weight, onto
    /// whatever stands below, the way snow leaves a roof that slides away.
    private mutating func release(_ snow: RoofSnow,
                                  using random: inout some RandomNumberGenerator) {
        for (column, height) in snow.drift.enumerated() where height > 0.5 {
            let count = min(2, max(1, Int(height / 4)))
            for _ in 0..<count {
                // A saturated fall owns the whole cap: the snow a moving
                // window drops is transient, and it needs headroom above
                // it, or a full screen makes it vanish instead of fall.
                guard particles.count < Self.particleCap + Self.releaseRoom else { continue }
                particles.append(Particle(
                    x: snow.x + CGFloat(column) * Self.columnWidth
                        + CGFloat.random(in: 0...Self.columnWidth, using: &random),
                    y: snow.y - height + CGFloat.random(in: -2...0, using: &random),
                    radius: CGFloat.random(in: 1.2...2.6, using: &random),
                    fallSpeed: CGFloat.random(in: 45...130, using: &random),
                    swayPhase: CGFloat.random(in: 0...(2 * .pi), using: &random),
                    swaySpeed: CGFloat.random(in: 1.2...3.6, using: &random),
                    swayAmplitude: CGFloat.random(in: 4...12, using: &random),
                    alpha: CGFloat.random(in: 0.6...0.95, using: &random)
                ))
            }
        }
        roofsChanged = true
    }

    /// Depth one roof column fills to, in points. Like the ground ceiling,
    /// a little different from its neighbours so a saturated roof keeps a
    /// relief instead of flattening into a bar.
    static func roofCeiling(forColumn column: Int) -> CGFloat {
        let relief = sin(CGFloat(column) * 0.7) * 0.6 + sin(CGFloat(column) * 0.23 + 1.7) * 0.4
        return roofDrift * (0.85 + 0.15 * relief)
    }

    /// Deposits one particle onto a roof's drift, spread over five columns
    /// so the snow grows in soft piles instead of spikes. Near the ends of
    /// the roof, the drift is capped by its distance to the edge: the bank
    /// tapers away in a gentle slope instead of standing square, the way
    /// snow sloughs off the sides of a ledge.
    private mutating func buryOnRoof(_ particle: Particle, id: CGWindowID) {
        guard var snow = roofSnow[id] else { return }
        let index = min(snow.drift.count - 1,
                        max(0, Int((particle.x - snow.x) / Self.columnWidth)))
        // A leaf is a wide flat blade and a petal a broad blossom: both read
        // heavier on a ledge than a round snow particle of the same size.
        let mass = particle.radius * (weather == .petals ? 4
                                       : weather == .leaves ? 2.4 : 1.6)
        let weights: [CGFloat] = [0.15, 0.2, 0.3, 0.2, 0.15]
        var deposited: CGFloat = 0
        for (offset, weight) in weights.enumerated() {
            let column = index + offset - 2
            guard snow.drift.indices.contains(column) else { continue }
            let before = snow.drift[column]
            let grown = min(Self.roofCeiling(forColumn: column),
                            before + mass * weight)
            snow.drift[column] = min(grown, Self.roofEdgeLimit(column: column,
                                                                of: snow.drift.count))
            deposited += snow.drift[column] - before
        }
        roofSnow[id] = snow
        creditFallen(deposited)
    }

    /// How high the snow may stand this close to the end of a roof, in
    /// points: half the distance to the edge, so the crest comes down over
    /// a couple of dozen columns rather than dropping off a cliff.
    static let roofEdgeSlope: CGFloat = 0.5

    /// The height limit of one column, from how far it sits from the
    /// nearest end of the roof: the outermost columns hold nothing, the
    /// ones before them hold proportionally less.
    static func roofEdgeLimit(column: Int, of columns: Int) -> CGFloat {
        let fromLeft = CGFloat(column)
        let fromRight = CGFloat(columns - 1 - column)
        return min(fromLeft, fromRight) * columnWidth * roofEdgeSlope
    }

    /// The same slow thaw as the ground bank, for every roof.
    private mutating func meltRoofs(by dt: CGFloat) {
        for id in roofSnow.keys {
            guard var snow = roofSnow[id] else { continue }
            for index in snow.drift.indices where snow.drift[index] > Self.meltFloor {
                let before = snow.drift[index]
                snow.drift[index] = max(Self.meltFloor, before - Self.meltRate * dt)
                credit(Self.columnWidth * (before - snow.drift[index]) / before,
                       to: .automatic)
            }
            roofSnow[id] = snow
        }
    }

    /// Slides a roof has shed so far, for the tests.
    private(set) var roofSlides = 0

    /// Every roof sheds what it holds on its own clock: a small clump slides
    /// off, whole, back into the fall. Snow on a window does not pile up for
    /// long, it leaves in little heaps, and the fall it feeds is what keeps
    /// the drift thin.
    private mutating func slideRoofs<R: RandomNumberGenerator>(by dt: CGFloat,
                                                              using random: inout R) {
        for id in roofSnow.keys {
            guard var snow = roofSnow[id] else { continue }
            snow.slideIn -= dt
            guard snow.slideIn <= 0 else {
                roofSnow[id] = snow
                continue
            }
            snow.slideIn = CGFloat.random(in: Self.roofSlideDelay, using: &random)
            guard snow.total > Self.meltFloor * 3, snow.drift.count > 2 else {
                roofSnow[id] = snow
                continue
            }
            // One clump: a run of columns that loses most of what it holds.
            let span = Int.random(in: Self.roofSlideColumns, using: &random)
            let start = Int.random(in: 0...max(0, snow.drift.count - span), using: &random)
            let end = min(snow.drift.count, start + span)
            var clump: [CGFloat] = []
            for column in start..<end {
                let taken = snow.drift[column] * 0.7
                snow.drift[column] -= taken
                clump.append(taken)
            }
            for (offset, taken) in clump.enumerated() where taken > 0.4 {
                for _ in 0..<min(2, max(1, Int(taken / 3))) {
                    guard particles.count < Self.particleCap + Self.releaseRoom else { break }
                    particles.append(Particle(
                        x: snow.x + CGFloat(start + offset) * Self.columnWidth
                            + CGFloat.random(in: 0...Self.columnWidth, using: &random),
                        y: snow.y - snow.drift[start + offset],
                        radius: CGFloat.random(in: 1.2...2.4, using: &random),
                        fallSpeed: CGFloat.random(in: 45...130, using: &random),
                        swayPhase: CGFloat.random(in: 0...(2 * .pi), using: &random),
                        swaySpeed: CGFloat.random(in: 1.2...3.6, using: &random),
                        swayAmplitude: CGFloat.random(in: 4...12, using: &random),
                        alpha: CGFloat.random(in: 0.6...0.95, using: &random)
                    ))
                }
            }
            roofSnow[id] = snow
            roofSlides += 1
        }
    }

    private mutating func fitDrift(to size: CGSize) {
        let columns = max(1, Int(ceil(size.width / Self.columnWidth)))
        if drift.count != columns {
            var resized = Array(repeating: CGFloat(0), count: columns)
            for index in 0..<min(columns, drift.count) {
                resized[index] = drift[index]
            }
            drift = resized
        }
        if rows.count != columns {
            var resized = Array(repeating: [LeafRow](), count: columns)
            for index in 0..<min(columns, rows.count) {
                resized[index] = rows[index]
            }
            rows = resized
        }
    }

    private mutating func spawn<R: RandomNumberGenerator>(by dt: CGFloat,
                                                          size: CGSize,
                                                          intensity: EffectStep,
                                                          using random: inout R) {
        let target = Self.targetParticles(size: size, intensity: intensity, weather: weather)
        let rain = weather == .rain
        let petals = weather.hasPetals
        let petalScale: CGFloat = weather == .rosePetals ? 1.5 : 1
        let drifting = weather.tumbles
        guard particles.count - motes < target else { return }
        // Refill at a steady rate instead of all at once, so the first
        // second of a launch does not drop a wall of snow.
        spawnCredit += (CGFloat(target) / 6) * dt
        while spawnCredit >= 1, particles.count - motes < target {
            spawnCredit -= 1
            // The two softest steps in autumn only have leaves. Above that,
            // half the particles are drops.
            if rain || (weather == .leaves && intensity.rawValue >= EffectStep.snow.rawValue
                        && Bool.random(using: &random)) {
                particles.append(Particle(
                    kind: .drop,
                    x: CGFloat.random(in: 0...size.width, using: &random),
                    y: -8,
                    radius: .random(in: rain ? 0.7...1.5 : 0.9...1.7, using: &random),
                    fallSpeed: CGFloat.random(in: 195...350, using: &random),
                    swayPhase: CGFloat.random(in: 0...(2 * .pi), using: &random),
                    swaySpeed: CGFloat.random(in: 2...5, using: &random),
                    swayAmplitude: CGFloat.random(in: 1...6, using: &random),
                    alpha: .random(in: rain ? 0.25...0.55 : 0.45...0.8, using: &random),
                    velocityY: 0,
                    passesRoofs: CGFloat.random(in: 0..<1, using: &random) < Self.foregroundRainShare
                ))
                continue
            }
            particles.append(Particle(
                x: CGFloat.random(in: 0...size.width, using: &random),
                y: -8,
                radius: petals ? CGFloat.random(in: 2.4...4.4, using: &random) * petalScale
                        : weather == .leaves ? .random(in: 4.6...7.8, using: &random)
                                 : .random(in: 1.4...3.4, using: &random),
                // A leaf is heavier than a petal: it falls faster, though it
                // still drifts.
                fallSpeed: weather == .leaves ? .random(in: 70...125, using: &random)
                          : drifting ? .random(in: 28...70, using: &random)
                                   : .random(in: 45...130, using: &random),
                swayPhase: CGFloat.random(in: 0...(2 * .pi), using: &random),
                swaySpeed: .random(in: 1.2...3.6, using: &random),
                swayAmplitude: drifting ? .random(in: 16...44, using: &random)
                                       : .random(in: 8...30, using: &random),
                alpha: drifting ? .random(in: 0.65...0.95, using: &random)
                                : .random(in: 0.55...1, using: &random),
                variant: variant(using: &random),
                spin: drifting ? .random(in: 0...(2 * .pi), using: &random) : 0,
                spinSpeed: drifting ? .random(in: -3.2...3.2, using: &random) : 0,
                tumble: drifting ? .random(in: 0...(2 * .pi), using: &random) : 0,
                tumbleSpeed: drifting ? .random(in: 1.6...5.4, using: &random) : 0
            ))
        }
        if particles.count - motes >= target { spawnCredit = min(spawnCredit, 1) }
    }

    private mutating func dispatch<R: RandomNumberGenerator>(by dt: CGFloat, size: CGSize,
                                                             profile: WeatherProfile,
                                                             roofs: [Roof] = [],
                                                             using random: inout R) {
        var survivors: [Particle] = []
        survivors.reserveCapacity(particles.count)
        // Emit splashes after replacing the particles with the survivors.
        var landings: [RainImpact] = []
        var survivingMotes = 0
        for var particle in particles {
            if particle.kind == .mote {
                particle.life -= dt
                guard particle.life > 0 else { continue }
                let gravity = particle.water ? Self.splashGravity : Self.moteGravity
                if particle.water { particle.y -= 0.5 * gravity * dt * dt }
                particle.velocityY += gravity * dt
                particle.x += particle.velocityX * dt
                particle.y += particle.velocityY * dt
                particle.alpha = 0.9 * (particle.life / particle.startLife)
                if particle.y > size.height + 12 || particle.y > particle.splashFloor { continue }
                // Sand lands in the sand: a grain coming back down to the
                // beach is gone.
                if weather == .beach, particle.velocityY > 0,
                   particle.y >= beach.groundLine(in: size) { continue }
                survivors.append(particle)
                survivingMotes += 1
                continue
            }
            particle.swayPhase += particle.swaySpeed * dt
            particle.spin += particle.spinSpeed * dt
            particle.tumble += particle.tumbleSpeed * dt
            let terminal = particle.fallSpeed * profile.fallSpeed
            // Ease toward the terminal speed, as CadencR does: a particle
            // leaving the top of the screen should not appear at full tilt.
            particle.velocityY += (terminal - particle.velocityY) * min(1, 4 * dt)
            let before = CGPoint(x: particle.x, y: particle.y)
            let vx = profile.wind + sin(particle.swayPhase) * particle.swayAmplitude * profile.sway
                     + particle.shakeX
            particle.x += vx * dt
            particle.y += particle.velocityY * dt - particle.shakeY * dt
            let swirl = min(1, Self.shakeDecay * dt)
            particle.shakeX *= 1 - swirl
            particle.shakeY *= 1 - swirl
            if particle.kind == .drop {
                // Test the actual segment before wrapping so crossing one
                // side of the display can't hit windows across the screen.
                let groundY = size.height - driftHeight(at: particle.x)
                if let impact = Self.rainImpact(from: before,
                                                to: CGPoint(x: particle.x, y: particle.y),
                                                roofs: particle.passesRoofs ? [] : roofs,
                                                in: size, groundY: groundY) {
                    landings.append(impact)
                    continue
                }
                if particle.y >= groundY { continue }
                particle.velocityX = vx
            }
            if particle.x < -12 {
                particle.x = size.width + 10
            } else if particle.x > size.width + 12 {
                particle.x = -10
            }
            if weather.hasPetals {
                if particle.kind == .falling, particle.y >= size.height {
                    if weather == .petals { plant(at: particle.x, variant: particle.variant) }
                    continue
                }
                survivors.append(particle)
                continue
            }
            if particle.kind == .drop {
                survivors.append(particle)
                continue
            }
            // The first surface the particle meets on its way down: a
            // roof's snow, a roof's bare edge, or the ground. Only the snow
            // settles on the roofs; the leaves fall past them to the bed.
            var surfaceY = size.height - driftHeight(at: particle.x)
            var landing: (id: CGWindowID, top: CGFloat)?
            if weather == .snow, let under = roofUnder(particle) {
                surfaceY = under.top
                landing = under
            }
            if particle.y + particle.radius >= surfaceY {
                if let landing {
                    // A flake that reaches a roof keeps its one chance to
                    // stick: the one in five that misses falls on, past
                    // every roof, the way snow slides off a ledge.
                    if CGFloat.random(in: 0...1, using: &random) < Self.roofRetention {
                        buryOnRoof(particle, id: landing.id)
                    } else {
                        particle.passesRoofs = true
                        survivors.append(particle)
                    }
                    continue
                }
                bury(particle)
                continue
            }
            if particle.y > size.height + 24 { continue }
            survivors.append(particle)
        }
        particles = survivors
        var room = Self.moteCap - survivingMotes
        for landing in landings {
            splash(landing, drops: Self.groundSplashDrops, room: &room, using: &random)
        }
    }

    /// Deposits one particle into the drift, spread over five columns so the
    /// bank grows in soft piles instead of spikes. A particle weighs more than
    /// its radius: a screen-wide bank would never show otherwise.
    private mutating func bury(_ particle: Particle) {
        let index = min(drift.count - 1, max(0, Int(particle.x / Self.columnWidth)))
        let mass = particle.radius * (weather == .petals ? Self.petalMass : 1.6)
        let weights: [CGFloat] = [0.15, 0.2, 0.3, 0.2, 0.15]
        // A leaf that lands adds one pixel of its own colour to the bed: the
        // heap grows cell by cell instead of being repainted. The rows are the
        // bed, so the drift follows what they add up to.
        if weather == .leaves, rows.indices.contains(index) {
            let tint = abs(particle.variant) / 2 % Self.leafColours
            let shape = abs(particle.variant) % 2
            rows[index].append(LeafRow(height: Self.leafCell, tint: tint, shape: shape))
            trimRows(ofColumn: index)
            drift[index] = rows[index].reduce(0) { $0 + $1.height }
            return
        }
        for (offset, weight) in weights.enumerated() {
            let column = index + offset - 2
            guard drift.indices.contains(column) else { continue }
            let before = drift[column]
            drift[column] = min(ceiling(forColumn: column),
                                before + mass * weight)
            creditFallen(drift[column] - before)
        }
    }

    /// Depth one column fills to. Slightly different from its neighbours, so
    /// a bank at its maximum keeps a relief instead of flattening into a bar
    /// the moment it saturates.
    func ceiling(forColumn column: Int) -> CGFloat {
        let relief = sin(CGFloat(column) * 0.7) * 0.6 + sin(CGFloat(column) * 0.23 + 1.7) * 0.4
        return bedHeight * (0.85 + 0.15 * relief)
    }

    /// The desktop changed: nothing of the Halloween night follows the cat
    /// onto the new one.
    mutating func clearHalloween() {
        halloween.clear()
    }

    /// The desktop changed: the bank sinks away in a fraction of a second,
    /// with no spray, so nothing of the old space lingers and the change
    /// reads as an effect rather than a glitch.
    mutating func dropBank() {
        sleigh = nil
        collapseFrom = drift
        collapseLeft = Self.collapseDuration
        rows = Array(repeating: [LeafRow](), count: rows.count)
        // The roofs belong to the old desktop's windows: none of their snow
        // follows, and none of it falls either.
        roofSnow = [:]
        roofsChanged = true
    }

    /// Keeps the rows of a column under its ceiling: the oldest leaves are
    /// eaten away rather than dropped, so the heap keeps its shape and the
    /// stack stays short.
    private mutating func trimRows(ofColumn column: Int) {
        var total = rows[column].reduce(0) { $0 + $1.height }
        // A whole leaf may be more than the excess: eat through as many of the
        // oldest as it takes, and never leave the column over its ceiling.
        while total > ceiling(forColumn: column), !rows[column].isEmpty {
            let eat = min(rows[column][0].height, total - ceiling(forColumn: column))
            rows[column][0].height -= eat
            total -= eat
            if rows[column][0].height <= 0 { rows[column].removeFirst() }
        }
    }

    /// Takes the bed down to `height`: the newest rows go first, the way a paw
    /// crossing the heap takes what lies on top.
    private mutating func wipeRows(ofColumn column: Int, to height: CGFloat) {
        var total = rows[column].reduce(0) { $0 + $1.height }
        while total > height, let top = rows[column].last {
            if total - top.height >= height {
                rows[column].removeLast()
                total -= top.height
            } else {
                rows[column][rows[column].count - 1].height -= (total - height)
                total = height
            }
        }
    }

    /// A desktop switch washes the beach: the wave sends in from one edge
    /// takes what it passes, as the cat would.
    mutating func wash(in size: CGSize, using random: inout some RandomNumberGenerator) {
        beach.wash(in: size, using: &random)
    }

    /// A desktop switch at Christmas sends Santa's sleigh in from one edge, or
    /// the other, at random. It clears the bank it passes, in place of the
    /// bank sinking away.
    mutating func sendSleigh(in size: CGSize, using random: inout some RandomNumberGenerator) {
        guard weather == .snow, sleigh == nil, size.width > 0 else { return }
        let heading: CGFloat = Bool.random(using: &random) ? 1 : -1
        sleigh = Sleigh(heading: heading, in: size, petHeight: bedHeight * Self.bedsPerCat)
    }

    /// True while the sleigh is out: the bank changes on every frame it crosses.
    var isSleighOut: Bool { sleigh != nil }

    /// The sleigh moves on and hands back the stretch of bank its runner
    /// crosses this frame, nil when it is not out. It is done once it has left.
    private mutating func advanceSleigh(by dt: CGFloat, size: CGSize) -> CGRect? {
        guard var sleigh else { return nil }
        sleigh.advance(by: dt)
        let swept = sleigh.swept(by: dt, in: size)
        self.sleigh = sleigh.isGone(in: size) ? nil : sleigh
        return swept
    }

    /// True while the bank is sinking away.
    var isCollapsing: Bool { collapseLeft > 0 }

    private mutating func collapse(by dt: CGFloat) {
        guard collapseLeft > 0 else { return }
        collapseLeft = max(0, collapseLeft - dt)
        let factor = collapseLeft / Self.collapseDuration
        for column in drift.indices {
            let start = collapseFrom.indices.contains(column) ? collapseFrom[column] : 0
            // Snow that landed during the collapse rides on top of it.
            let landed = max(0, drift[column] - start)
            let before = drift[column]
            drift[column] = start * factor + landed
            if before > 0 {
                credit(Self.columnWidth * (before - drift[column]) / before, to: .automatic)
            }
        }
        if collapseLeft == 0 { collapseFrom = [] }
    }

    /// Snow globe: every particle still in the air is thrown sideways and up,
    /// then drifts back into its fall as the swirl dies out.
    mutating func shake(using random: inout some RandomNumberGenerator) {
        for index in particles.indices where particles[index].kind == .falling {
            particles[index].shakeX = CGFloat.random(in: Self.shakeSpread, using: &random)
            particles[index].shakeY = CGFloat.random(in: Self.shakeLift, using: &random)
            particles[index].swayPhase = CGFloat.random(in: 0...(2 * .pi), using: &random)
        }
    }

    /// Slow thaw of the bank, in points per second, down to a dusting.
    mutating func melt(by dt: CGFloat) {
        for index in drift.indices where drift[index] > Self.meltFloor {
            let before = drift[index]
            drift[index] = max(Self.meltFloor, before - Self.meltRate * dt)
            credit(Self.columnWidth * (before - drift[index]) / before, to: .automatic)
        }
    }
}

/// Turns screen geometry into the snow's own coordinates.
enum WeatherGeometry {
    /// A screen point in one display's view coordinates, y growing down, or
    /// nil when it lies on another display.
    static func viewPoint(_ screenPoint: CGPoint, displayFrame: CGRect) -> CGPoint? {
        guard displayFrame.contains(screenPoint) else { return nil }
        return CGPoint(x: screenPoint.x - displayFrame.minX,
                       y: displayFrame.height - (screenPoint.y - displayFrame.minY))
    }
}

/// Snow settings, read from the user defaults the settings pane writes.
enum SnowSettings {
    static let sleighEnabledKey = "snowSleighEnabled"
    static let defaultSleighEnabled = true

    static func enabled(_ defaults: UserDefaults) -> Bool {
        defaults.bool(forKey: "snowEnabled")
    }

    static func intensity(_ defaults: UserDefaults) -> EffectStep {
        EffectStep.stored(defaults.object(forKey: "snowIntensity"))
    }

    static func screens(_ defaults: UserDefaults) -> DesktopPetScreenMode {
        DesktopPetScreenMode.stored(defaults.string(forKey: "snowScreens"))
    }

    static func sleighEnabled(_ defaults: UserDefaults) -> Bool {
        defaults.object(forKey: sleighEnabledKey) as? Bool ?? defaultSleighEnabled
    }

    /// True when the effects stay up over a full-screen take over, the
    /// weather and the cat alike. Off by default: a display another app
    /// takes over reads as a film, and the decorations stand down on it.
    static func onFullScreen(_ defaults: UserDefaults) -> Bool {
        defaults.bool(forKey: "effectsOnFullScreen")
    }
}

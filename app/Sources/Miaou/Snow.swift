import CoreGraphics
import Foundation

/// How hard it snows: the five steps of the settings reglette, from a few
/// flakes to a wind-driven blizzard. Step 3 is the reference snowfall, the
/// one an untouched install gets. Ported from CadencR's season mode, where
/// each step is a superset of the one below: more flakes, falling faster,
/// swinging wider and drifting further, wind only once it reads as a storm.
enum SnowIntensity: Int, CaseIterable, Identifiable {
    case flurry = 1
    case light = 2
    case snow = 3
    case storm = 4
    case blizzard = 5

    static let `default` = SnowIntensity.snow

    var id: Int { rawValue }

    var label: String { L10n.t("snow.intensity.\(rawValue)") }

    var profile: SnowProfile {
        switch self {
        case .flurry: return SnowProfile(density: 0.30, fallSpeed: 0.80, sway: 0.80, wind: 0)
        case .light: return SnowProfile(density: 0.55, fallSpeed: 0.90, sway: 0.90, wind: 0)
        case .snow: return SnowProfile(density: 1.00, fallSpeed: 1.00, sway: 1.00, wind: 0)
        case .storm: return SnowProfile(density: 1.90, fallSpeed: 1.30, sway: 1.40, wind: 45)
        case .blizzard: return SnowProfile(density: 3.10, fallSpeed: 1.65, sway: 1.90, wind: 110)
        }
    }

    /// Reads the stored step. Anything the reglette could not have written
    /// falls back to the reference snowfall instead of an extreme.
    static func stored(_ value: Any?) -> SnowIntensity {
        guard let number = value as? Int, let step = SnowIntensity(rawValue: number) else {
            return .default
        }
        return step
    }
}

/// The four knobs one step drives.
struct SnowProfile {
    let density: CGFloat
    let fallSpeed: CGFloat
    let sway: CGFloat
    /// Horizontal push in points per second, on top of each flake's own
    /// drift; only the storm and blizzard steps use it.
    let wind: CGFloat
}

/// One falling flake. Every value is in view points, so a 2x screen gets the
/// same storm as a 1x one, just crisper.
struct Snowflake {
    var x: CGFloat
    var y: CGFloat
    var radius: CGFloat
    /// Terminal speed before the step multiplier.
    var fallSpeed: CGFloat
    var swayPhase: CGFloat
    var swaySpeed: CGFloat
    var swayAmplitude: CGFloat
    var alpha: CGFloat
    /// Vertical drift, eased toward `fallSpeed` so a flake accelerates
    /// instead of starting at full speed.
    var velocityY: CGFloat = 1.5
}

/// One screen's snowfall, and the drift it piles up along the bottom edge.
/// Pure: the view only draws what `advance` produced, so the whole motion
/// is testable without a window.
struct SnowField {
    /// Width of one drift column, in points. Small enough to read as a
    /// curve, wide enough to keep the array in the hundreds.
    static let columnWidth: CGFloat = 6
    /// Deepest drift, in points. A screen-wide snow bank thicker than this
    /// hides the Dock.
    static let deepestDrift: CGFloat = 26
    /// Flakes a calm screen holds, before the step multiplies them. A full
    /// screen needs far more than an app window to read as snow, hence the
    /// floor: below it the fall looks like dust.
    static let calmFlakes = 60
    static let flakeCap = 320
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

    private(set) var flakes: [Snowflake] = []
    private(set) var drift: [CGFloat] = []
    /// Refill credit, so flakes appear at a steady rate.
    private var spawnCredit: CGFloat = 0

    init() {}

    /// A field with an existing bank, so the melt can be exercised without
    /// waiting for minutes of snowfall.
    init(drift: [CGFloat]) {
        self.drift = drift
    }

    var isEmpty: Bool { flakes.isEmpty && drift.allSatisfy { $0 < 0.1 } }

    /// Flakes the step asks for on a screen of `size`.
    static func targetFlakes(size: CGSize, intensity: SnowIntensity) -> Int {
        let calm = (size.width * size.height / 9_000).rounded()
        let base = min(max(calm, CGFloat(calmFlakes)), 160)
        return min(flakeCap, max(8, Int((base * intensity.profile.density).rounded())))
    }

    /// Flakes still in the air, and those already on the ground: the view
    /// draws the drift, the flakes fall in front of it.
    mutating func advance<R: RandomNumberGenerator>(by elapsed: CGFloat,
                                                    size: CGSize,
                                                    intensity: SnowIntensity,
                                                    obstacles: [CGRect] = [],
                                                    using random: inout R) {
        let dt = min(max(elapsed, 0), 0.05)
        guard size.width > 0, size.height > 0 else { return }
        let profile = intensity.profile
        fitDrift(to: size)
        spawn(by: dt, size: size, intensity: intensity, using: &random)
        dispatchFalling(by: dt, size: size, profile: profile)
        clear(obstacles: obstacles, size: size)
        melt(by: dt)
    }

    /// The cat walks through the bank: it clears the snow under itself and
    /// leaves a slope on each side, so the trail reads as shoved aside.
    private mutating func clear(obstacles: [CGRect], size: CGSize) {
        guard !obstacles.isEmpty, !drift.isEmpty else { return }
        for obstacle in obstacles {
            // Only a footprint that reaches the bottom edge ploughs the bank.
            guard obstacle.maxY > size.height - Self.trailReach else { continue }
            for column in drift.indices {
                let x = (CGFloat(column) + 0.5) * Self.columnWidth
                let outside = max(obstacle.minX - x, x - obstacle.maxX, 0)
                guard outside < Self.trailRamp else { continue }
                drift[column] *= min(1, outside / Self.trailRamp)
            }
        }
    }

    /// The drift height under `x`, in points.
    func driftHeight(at x: CGFloat) -> CGFloat {
        guard !drift.isEmpty, SnowField.columnWidth > 0 else { return 0 }
        let index = min(drift.count - 1, max(0, Int(x / SnowField.columnWidth)))
        return drift[index]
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
    }

    private mutating func spawn<R: RandomNumberGenerator>(by dt: CGFloat,
                                                          size: CGSize,
                                                          intensity: SnowIntensity,
                                                          using random: inout R) {
        let target = Self.targetFlakes(size: size, intensity: intensity)
        guard flakes.count < target else { return }
        // Refill at a steady rate instead of all at once, so the first
        // second of a launch does not drop a wall of snow.
        spawnCredit += (CGFloat(target) / 6) * dt
        while spawnCredit >= 1, flakes.count < target {
            spawnCredit -= 1
            flakes.append(Snowflake(
                x: CGFloat.random(in: 0...size.width, using: &random),
                y: -8,
                radius: CGFloat.random(in: 1.4...3.4, using: &random),
                fallSpeed: CGFloat.random(in: 45...130, using: &random),
                swayPhase: CGFloat.random(in: 0...(2 * .pi), using: &random),
                swaySpeed: CGFloat.random(in: 1.2...3.6, using: &random),
                swayAmplitude: CGFloat.random(in: 8...30, using: &random),
                alpha: CGFloat.random(in: 0.55...1, using: &random)
            ))
        }
        if flakes.count >= target { spawnCredit = min(spawnCredit, 1) }
    }

    private mutating func dispatchFalling(by dt: CGFloat, size: CGSize, profile: SnowProfile) {
        var survivors: [Snowflake] = []
        survivors.reserveCapacity(flakes.count)
        for var flake in flakes {
            flake.swayPhase += flake.swaySpeed * dt
            let terminal = flake.fallSpeed * profile.fallSpeed
            // Ease toward the terminal speed, as CadencR does: a flake
            // leaving the top of the screen should not appear at full tilt.
            flake.velocityY += (terminal - flake.velocityY) * min(1, 4 * dt)
            flake.x += (profile.wind + sin(flake.swayPhase) * flake.swayAmplitude * profile.sway) * dt
            flake.y += flake.velocityY * dt
            if flake.x < -12 {
                flake.x = size.width + 10
            } else if flake.x > size.width + 12 {
                flake.x = -10
            }
            // A flake that reaches the snow bank joins it; one that falls
            // past the bottom is dropped.
            let ground = size.height - driftHeight(at: flake.x)
            if flake.y + flake.radius >= ground {
                bury(flake)
                continue
            }
            if flake.y > size.height + 24 { continue }
            survivors.append(flake)
        }
        flakes = survivors
    }

    /// Deposits one flake into the drift, spread over five columns so the
    /// bank grows in soft piles instead of spikes. A flake weighs more than
    /// its radius: a screen-wide bank would never show otherwise.
    private mutating func bury(_ flake: Snowflake) {
        let index = min(drift.count - 1, max(0, Int(flake.x / Self.columnWidth)))
        let mass = flake.radius * 1.6
        let weights: [CGFloat] = [0.15, 0.2, 0.3, 0.2, 0.15]
        for (offset, weight) in weights.enumerated() {
            let column = index + offset - 2
            guard drift.indices.contains(column) else { continue }
            drift[column] = min(Self.deepestDrift, drift[column] + mass * weight)
        }
    }

    /// Slow thaw of the bank, in points per second, down to a dusting.
    mutating func melt(by dt: CGFloat) {
        for index in drift.indices where drift[index] > Self.meltFloor {
            drift[index] = max(Self.meltFloor, drift[index] - Self.meltRate * dt)
        }
    }
}

/// Turns screen geometry into the snow's own coordinates.
enum SnowGeometry {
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
    static func enabled(_ defaults: UserDefaults) -> Bool {
        defaults.bool(forKey: "snowEnabled")
    }

    static func intensity(_ defaults: UserDefaults) -> SnowIntensity {
        SnowIntensity.stored(defaults.object(forKey: "snowIntensity"))
    }

    static func screens(_ defaults: UserDefaults) -> DesktopPetScreenMode {
        DesktopPetScreenMode(rawValue: defaults.string(forKey: "snowScreens") ?? "") ?? .primary
    }
}

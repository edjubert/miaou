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

/// A ledge the snow settles on, in view coordinates with y growing down:
/// the top edge of a window, or the top of the Dock. The snow piles *above*
/// `rect.minY`, so a pile of ten points covers `minY - 10 ... minY`.
struct SnowSurfaceFrame {
    let id: Int
    let rect: CGRect
    /// Deepest pile this ledge holds, in points.
    let maxHeight: CGFloat
}

/// What the snow sees around it. The panel refreshes it a few times per
/// second: windows move, the Dock hides, the cat walks.
struct SnowScene {
    var surfaces: [SnowSurfaceFrame] = []
    /// Footprints the snow is cleared from, in view coordinates: the cat.
    var obstacles: [CGRect] = []
    static let empty = SnowScene()
}

/// One ledge and the bank piled on it, column by column.
struct SnowSurface {
    let id: Int
    /// The ledge itself: the pile grows above `rect.minY`.
    var rect: CGRect
    var maxHeight: CGFloat
    var heights: [CGFloat]

    static func columnCount(width: CGFloat) -> Int {
        max(1, Int(ceil(width / SnowField.columnWidth)))
    }

    /// Pile height under `x`, in points.
    func height(at x: CGFloat) -> CGFloat {
        guard !heights.isEmpty else { return 0 }
        let index = min(heights.count - 1,
                        max(0, Int((x - rect.minX) / SnowField.columnWidth)))
        return heights[index]
    }

    /// Y of the top of the pile under `x`: where a flake comes to rest.
    func pileTop(at x: CGFloat) -> CGFloat {
        rect.minY - height(at: x)
    }

    /// Deposits `mass` at `x`, spread over five columns so the bank grows in
    /// soft piles instead of spikes.
    mutating func add(_ mass: CGFloat, at x: CGFloat) {
        let index = min(heights.count - 1,
                        max(0, Int((x - rect.minX) / SnowField.columnWidth)))
        let weights: [CGFloat] = [0.15, 0.2, 0.3, 0.2, 0.15]
        for (offset, weight) in weights.enumerated() {
            let column = index + offset - 2
            guard heights.indices.contains(column) else { continue }
            heights[column] = min(maxHeight, heights[column] + mass * weight)
        }
    }
}

/// One screen's snowfall, the banks it builds on the ledges around it, and
/// the trail the cat clears. Pure: the view only draws what `advance`
/// produced, so the whole motion is testable without a window.
struct SnowField {
    /// Width of one bank column, in points. Small enough to read as a curve,
    /// wide enough to keep the arrays in the hundreds.
    static let columnWidth: CGFloat = 6
    /// Deepest bank, in points. A screen-wide snow bank thicker than this
    /// hides the Dock.
    static let deepestDrift: CGFloat = 26
    /// Windows keep a thinner ledge than the screen: the pile sits on their
    /// title bar and must not cover the window below it.
    static let windowDrift: CGFloat = 10
    /// Flakes a calm screen holds, before the step multiplies them. A full
    /// screen needs far more than an app window to read as snow, hence the
    /// floor: below it the fall looks like dust.
    static let calmFlakes = 60
    static let flakeCap = 320
    /// Slow melt, in points per second, once the bank is deeper than a
    /// dusting: snow on a screen does not stay forever.
    static let meltRate: CGFloat = 0.08
    static let meltFloor: CGFloat = 0.8
    /// Half-width of the slope the cat leaves at the edge of its trail.
    static let trailRamp: CGFloat = 10

    static let floorID = 0

    private(set) var flakes: [Snowflake] = []
    private(set) var surfaces: [SnowSurface] = []
    /// Refill credit, so flakes appear at a steady rate.
    private var spawnCredit: CGFloat = 0

    init() {}

    /// A field with an existing bank, so the melt can be exercised without
    /// waiting for minutes of snowfall.
    init(drift: [CGFloat]) {
        surfaces = [SnowSurface(id: Self.floorID, rect: .zero,
                                maxHeight: Self.deepestDrift, heights: drift)]
    }

    /// The bank along the bottom edge of the screen.
    var drift: [CGFloat] {
        surfaces.first { $0.id == Self.floorID }?.heights ?? []
    }

    var isEmpty: Bool {
        flakes.isEmpty && surfaces.allSatisfy { surface in surface.heights.allSatisfy { $0 < 0.1 } }
    }

    /// Flakes the step asks for on a screen of `size`.
    static func targetFlakes(size: CGSize, intensity: SnowIntensity) -> Int {
        let calm = (size.width * size.height / 9_000).rounded()
        let base = min(max(calm, CGFloat(calmFlakes)), 160)
        return min(flakeCap, max(8, Int((base * intensity.profile.density).rounded())))
    }

    /// Flakes still in the air, the banks on the ledges around them, and the
    /// trail the cat cleared this frame.
    mutating func advance<R: RandomNumberGenerator>(by elapsed: CGFloat,
                                                    size: CGSize,
                                                    intensity: SnowIntensity,
                                                    scene: SnowScene = .empty,
                                                    using random: inout R) {
        let dt = min(max(elapsed, 0), 0.05)
        guard size.width > 0, size.height > 0 else { return }
        syncSurfaces(scene, size: size)
        spawn(by: dt, size: size, intensity: intensity, using: &random)
        dispatchFalling(by: dt, size: size, profile: intensity.profile)
        clear(obstacles: scene.obstacles)
        melt(by: dt)
    }

    /// The bank height under `x`, in points.
    func driftHeight(at x: CGFloat) -> CGFloat {
        surfaces.first { $0.id == Self.floorID }?.height(at: x) ?? 0
    }

    /// Keeps the known ledges in step with the screen: new ones start bare,
    /// moving ones carry their snow, gone ones are dropped.
    private mutating func syncSurfaces(_ scene: SnowScene, size: CGSize) {
        var wanted: [(id: Int, rect: CGRect, maxHeight: CGFloat)] = [
            (Self.floorID, CGRect(x: 0, y: size.height, width: size.width, height: 0),
             Self.deepestDrift),
        ]
        for frame in scene.surfaces where frame.rect.width > 0 {
            wanted.append((frame.id, frame.rect, frame.maxHeight))
        }
        var updated: [SnowSurface] = []
        updated.reserveCapacity(wanted.count)
        for item in wanted {
            let columns = SnowSurface.columnCount(width: item.rect.width)
            if var existing = surfaces.first(where: { $0.id == item.id }) {
                if existing.heights.count != columns {
                    existing.heights = Self.resized(existing.heights, to: columns)
                }
                if existing.maxHeight != item.maxHeight {
                    existing.heights = existing.heights.map { min($0, item.maxHeight) }
                }
                existing.rect = item.rect
                existing.maxHeight = item.maxHeight
                updated.append(existing)
            } else {
                updated.append(SnowSurface(id: item.id, rect: item.rect,
                                           maxHeight: item.maxHeight,
                                           heights: Array(repeating: 0, count: columns)))
            }
        }
        surfaces = updated
    }

    private static func resized(_ heights: [CGFloat], to count: Int) -> [CGFloat] {
        var resized = Array(repeating: CGFloat(0), count: count)
        for index in 0..<min(count, heights.count) {
            resized[index] = heights[index]
        }
        return resized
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
            let previousY = flake.y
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
            // A flake that reaches a ledge joins the bank on it; one that
            // falls past the bottom of the screen is dropped.
            if let ledge = landingSurface(for: flake, from: previousY) {
                surfaces[ledge].add(flake.radius * 1.6, at: flake.x)
                continue
            }
            if flake.y > size.height + 24 { continue }
            survivors.append(flake)
        }
        flakes = survivors
    }

    /// The first ledge the flake crossed this frame, if any: the highest one
    /// whose pile top lies between the previous and current position.
    private func landingSurface(for flake: Snowflake, from previousY: CGFloat) -> Int? {
        var best: Int?
        var bestTop = CGFloat.greatestFiniteMagnitude
        for (index, surface) in surfaces.enumerated() {
            guard flake.x >= surface.rect.minX, flake.x <= surface.rect.maxX else { continue }
            let top = surface.pileTop(at: flake.x)
            guard top >= previousY - 2, top <= flake.y + flake.radius else { continue }
            if top < bestTop {
                bestTop = top
                best = index
            }
        }
        return best
    }

    /// The cat walks through the banks: it clears the snow under itself and
    /// leaves a slope on each side, so the trail reads as shoved aside.
    private mutating func clear(obstacles: [CGRect]) {
        guard !obstacles.isEmpty else { return }
        for index in surfaces.indices {
            let surface = surfaces[index]
            let touched = obstacles.contains { obstacle in
                obstacle.maxY >= surface.rect.minY - 40 && obstacle.minY <= surface.rect.minY + 2
            }
            guard touched else { continue }
            var heights = surface.heights
            for obstacle in obstacles {
                for column in heights.indices {
                    let x = surface.rect.minX + (CGFloat(column) + 0.5) * Self.columnWidth
                    let outside = max(obstacle.minX - x, x - obstacle.maxX, 0)
                    guard outside < Self.trailRamp else { continue }
                    let factor = min(1, outside / Self.trailRamp)
                    heights[column] *= factor
                }
            }
            surfaces[index].heights = heights
        }
    }

    /// Slow thaw of every bank, in points per second, down to a dusting.
    mutating func melt(by dt: CGFloat) {
        for index in surfaces.indices {
            for column in surfaces[index].heights.indices
            where surfaces[index].heights[column] > Self.meltFloor {
                surfaces[index].heights[column] = max(
                    Self.meltFloor,
                    surfaces[index].heights[column] - Self.meltRate * dt
                )
            }
        }
    }
}

/// Turns what macOS reports into the snow's own coordinates.
enum SnowGeometry {
    /// Converts a window rect from Core Graphics screen coordinates (origin
    /// at the top-left of the main display, y down) to the view coordinates
    /// of one display.
    static func viewRect(_ cg: CGRect, displayFrame: CGRect, mainHeight: CGFloat) -> CGRect {
        let displayTop = mainHeight - displayFrame.maxY
        return CGRect(x: cg.minX - displayFrame.minX,
                      y: cg.minY - displayTop,
                      width: cg.width, height: cg.height)
    }

    /// Top of the Dock in view coordinates, or nil when it is hidden or
    /// docked on a side: only the bottom Dock makes a ledge.
    static func dockTop(displayFrame: CGRect, visibleFrame: CGRect) -> CGFloat? {
        let inset = visibleFrame.minY - displayFrame.minY
        guard inset > 1, visibleFrame.width >= displayFrame.width - 1 else { return nil }
        return displayFrame.height - inset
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

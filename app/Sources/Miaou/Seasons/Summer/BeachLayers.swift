import CoreGraphics
import QuartzCore

/// The Core Animation layers of the summer beach, back to front: the items
/// (castles in three tones, a layer per vivid colour, then pale pink and white
/// canvas, black for tyres and frames on a pale halo, the dark details on top
/// of those, and a shade over all of it), the strip of sand that plants them,
/// the crabs on the front of it, and over everything the five layers of the
/// wave that washes the beach. `WeatherView` owns one and keeps it empty under
/// any other weather.
///
/// The still things are redrawn when the beach says it changed; the crabs
/// walk and the wave crosses, so they are redrawn on every frame there is one.
final class BeachLayers {
    private let light = BeachLayers.layer(fill: BeachArt.lightSand, edge: BeachArt.outline)
    private let shade = BeachLayers.layer(fill: BeachArt.shadeSand)
    private let plastic = BeachArt.toyColours.map { BeachLayers.layer(fill: $0) }
    private let peach = BeachLayers.layer(fill: BeachArt.peach)
    private let canvas = BeachLayers.layer(fill: BeachArt.canvas, edge: BeachArt.outline)
    private let inkHalo = BeachLayers.layer(fill: BeachArt.halo, edge: BeachArt.halo, width: 1.4)
    private let ink = BeachLayers.layer(fill: BeachArt.ink)
    private let marks = BeachLayers.layer(fill: BeachArt.dampSand)
    private let tint = BeachLayers.layer(fill: BeachArt.shadow)
    private let floor = BeachLayers.layer(fill: BeachArt.floorSand)
    private let crabLimbs = BeachLayers.layer(fill: nil, edge: BeachArt.crabLimb, width: 1.1)
    private let crabShell = BeachLayers.layer(fill: BeachArt.crabShell)
    private let crabEyes = BeachLayers.layer(fill: BeachArt.crabEye)
    private let waveDeep = BeachLayers.layer(fill: BeachArt.seaDeep)
    private let waveWater = BeachLayers.layer(fill: BeachArt.seaWater, edge: BeachArt.seaEdge, width: 0.9)
    private let waveCrest = BeachLayers.layer(fill: BeachArt.seaCrest)
    private let waveFoam = BeachLayers.layer(fill: BeachArt.foam, edge: BeachArt.foamEdge, width: 0.6)
    private let waveSpray = BeachLayers.layer(fill: BeachArt.spray, edge: BeachArt.foamEdge, width: 0.5)
    /// The five layers of the wave, back to front.
    private var waveLayers: [CAShapeLayer] { [waveDeep, waveWater, waveCrest, waveFoam, waveSpray] }

    /// The beach version on screen, or -1 when there is none to compare with.
    private var shown = -1
    private var hasPaths = false
    private var hasCrabs = false
    private var hasWave = false

    /// Every layer, back to front.
    private var all: [CAShapeLayer] {
        [light, shade] + plastic
            + [peach, canvas, inkHalo, ink, marks, tint, floor, crabLimbs, crabShell, crabEyes]
            + waveLayers
    }

    /// The grains a fallen item throws up: one small disc per tone of sand.
    static let grainImages: [CGImage] = BeachArt.grainColours.compactMap { colour in
        let side = 32
        guard let context = CGContext(data: nil, width: side, height: side,
                                      bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        context.setFillColor(CGColor(red: colour.0, green: colour.1, blue: colour.2, alpha: 1))
        context.fillEllipse(in: CGRect(x: 0, y: 0, width: side, height: side))
        return context.makeImage()
    }

    /// Puts the layers on top of what `parent` already holds.
    func attach(to parent: CALayer?, frame: CGRect) {
        for shape in all {
            shape.frame = frame
            parent?.addSublayer(shape)
        }
    }

    /// The view changed size: the strip follows the width, so everything is
    /// drawn again on the next frame.
    func resize(to frame: CGRect) {
        all.forEach { $0.frame = frame }
        invalidate()
    }

    /// Forgets what is on screen, so the next `draw` starts over.
    func invalidate() {
        shown = -1
    }

    /// Draws the beach: the still things when their version moved, the crabs
    /// whenever there is one to show or one to take away.
    func draw(_ beach: Beach, in size: CGSize) {
        if beach.version != shown {
            let paths = BeachArt.paths(for: beach.items, ground: beach.groundLine(in: size))
            light.path = paths.light
            shade.path = paths.shade
            for (index, shape) in plastic.enumerated() { shape.path = paths.plastic[index] }
            peach.path = paths.peach
            canvas.path = paths.canvas
            inkHalo.path = paths.ink
            ink.path = paths.ink
            marks.path = paths.marks
            tint.path = paths.tint
            floor.path = BeachArt.floor(width: size.width, bottom: size.height, depth: beach.depth)
            shown = beach.version
            hasPaths = true
        }
        if beach.wave != nil || hasWave {
            let paths = beach.wave.map {
                BeachWave.paths(for: $0, in: size, ground: beach.groundLine(in: size),
                                height: beach.petHeight * Beach.waveHeight)
            }
            waveDeep.path = paths?.deep
            waveWater.path = paths?.water
            waveCrest.path = paths?.crest
            waveFoam.path = paths?.foam
            waveSpray.path = paths?.spray
            // It fades in as it comes onto the screen and out as it leaves.
            waveLayers.forEach { $0.opacity = Float(paths?.opacity ?? 0) }
            hasWave = beach.wave != nil
            hasPaths = true
        }
        if !beach.crabs.isEmpty || hasCrabs {
            let paths = BeachArt.crabPaths(for: beach.crabs, ground: beach.crabGround(in: size))
            crabLimbs.path = paths.limbs
            crabShell.path = paths.shell
            crabEyes.path = paths.eyes
            hasCrabs = !beach.crabs.isEmpty
            hasPaths = true
        }
    }

    /// Takes the beach off the screen, for a season that has none.
    func clear() {
        guard hasPaths else { return }
        all.forEach { $0.path = nil }
        hasPaths = false
        hasCrabs = false
        hasWave = false
        shown = -1
    }

    /// One layer of the beach: filled, edged when asked, since pale sand over
    /// a white window needs it.
    private static func layer(fill: CGColor?, edge: CGColor? = nil, width: CGFloat = 0.8) -> CAShapeLayer {
        let shape = CAShapeLayer()
        shape.fillColor = fill
        shape.strokeColor = edge
        shape.lineWidth = width
        shape.lineJoin = .round
        shape.lineCap = .round
        return shape
    }
}

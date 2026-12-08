import AppKit
import Combine

/// One transparent, click-through window per screen: the snow falls over
/// whatever is behind it, including other apps, and never steals a click.
/// Mirrors `DesktopPetController`: same screen selection, same settings
/// notifications, and no timer at all while the setting is off.
final class SnowController {
    /// Ledges the snow piles on, refreshed twice a second: windows move,
    /// appear and disappear, and the Dock hides.
    private struct Ledge {
        let id: Int
        let rect: CGRect
    }

    private static let surveyInterval: TimeInterval = 0.5
    private static let dockID = -1
    private static let ledgeCaps = 32

    private let defaults = UserDefaults.standard
    private let pets: DesktopPetController?
    private var observations: Set<AnyCancellable> = []
    private var panels: [CGDirectDisplayID: SnowPanel] = [:]
    private var displays: [CGDirectDisplayID: DesktopPetDisplay] = [:]
    private var ledges: [Ledge] = []
    private var nextSurvey: TimeInterval = 0
    private var timer: Timer?
    private var previousTime: TimeInterval = 0

    init(pets: DesktopPetController? = nil) {
        self.pets = pets
    }

    /// Reduced motion wins over the setting: a full screen of drifting
    /// flakes is exactly what the accessibility option asks us not to do.
    private static var reducedMotion: Bool {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    func start() {
        NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.updateSettings() }
            .store(in: &observations)
        NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.updateSettings() }
            .store(in: &observations)
        NSWorkspace.shared.notificationCenter.publisher(
            for: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification
        )
        .receive(on: RunLoop.main)
        .sink { [weak self] _ in self?.updateSettings() }
        .store(in: &observations)
        updateSettings()
    }

    func stop() {
        removePanels()
        observations.removeAll()
    }

    private func removePanels() {
        timer?.invalidate()
        timer = nil
        panels.values.forEach { $0.close() }
        panels.removeAll()
        displays.removeAll()
        ledges.removeAll()
    }

    private func updateSettings() {
        guard SnowSettings.enabled(defaults), !Self.reducedMotion else {
            removePanels()
            return
        }
        let intensity = SnowSettings.intensity(defaults)
        let mode = SnowSettings.screens(defaults)
        let selected = mode.displays(from: DesktopPetDisplay.available, primaryID: CGMainDisplayID())
        guard !selected.isEmpty else {
            removePanels()
            return
        }
        let keep = Set(selected.map(\.id))
        for id in Array(panels.keys) where !keep.contains(id) {
            panels.removeValue(forKey: id)?.close()
            displays.removeValue(forKey: id)
        }
        for display in selected {
            displays[display.id] = display
            if let panel = panels[display.id] {
                panel.configure(display: display, intensity: intensity)
            } else {
                panels[display.id] = SnowPanel(display: display, intensity: intensity)
            }
        }
        if timer == nil { previousTime = ProcessInfo.processInfo.systemUptime }
        tick()
        guard timer == nil else { return }
        let animation = Timer(timeInterval: 1 / 30, repeats: true) { [weak self] _ in self?.tick() }
        timer = animation
        RunLoop.main.add(animation, forMode: .common)
    }

    private func tick() {
        guard !panels.isEmpty else { return }
        let now = ProcessInfo.processInfo.systemUptime
        let elapsed = min(max(now - previousTime, 0), 0.1)
        previousTime = now
        refreshLedges(at: now)
        for (id, panel) in panels {
            panel.tick(elapsed: elapsed, scene: scene(for: displays[id]))
        }
    }

    /// Everything the flake can settle on, in view coordinates for one
    /// screen: the Dock, the top edge of each app window, and the cat as an
    /// obstacle that clears the snow.
    private func scene(for display: DesktopPetDisplay?) -> SnowScene {
        guard let display else { return .empty }
        var scene = SnowScene()
        if let dockTop = SnowGeometry.dockTop(displayFrame: display.frame,
                                              visibleFrame: display.visibleFrame) {
            scene.surfaces.append(SnowSurfaceFrame(
                id: Self.dockID,
                rect: CGRect(x: 0, y: dockTop, width: display.frame.width, height: 0),
                maxHeight: SnowField.deepestDrift
            ))
        }
        let mainHeight = Self.mainDisplayHeight
        let screen = CGRect(origin: .zero, size: display.frame.size)
        var windows: [SnowSurfaceFrame] = []
        for ledge in ledges {
            let rect = SnowGeometry.viewRect(ledge.rect, displayFrame: display.frame,
                                             mainHeight: mainHeight)
            guard rect.intersects(screen), rect.width >= 80, rect.height >= 60 else { continue }
            windows.append(SnowSurfaceFrame(id: ledge.id, rect: rect,
                                            maxHeight: SnowField.windowDrift))
        }
        // Snow on every off-screen window would cost a layer each for
        // something nobody sees: keep the largest ledges of the screen.
        windows.sort { $0.rect.width * $0.rect.height > $1.rect.width * $1.rect.height }
        scene.surfaces.append(contentsOf: windows.prefix(Self.ledgeCaps))
        if let pets {
            scene.obstacles = pets.petFrames.compactMap { frame in
                let local = CGRect(x: frame.minX - display.frame.minX,
                                   y: display.frame.height - (frame.maxY - display.frame.minY),
                                   width: frame.width, height: frame.height)
                return local.intersects(screen) ? local : nil
            }
        }
        return scene
    }

    private func refreshLedges(at now: TimeInterval) {
        guard now >= nextSurvey else { return }
        nextSurvey = now + Self.surveyInterval
        let ownPID = ProcessInfo.processInfo.processIdentifier
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements],
                                              kCGNullWindowID) as? [[String: Any]] ?? []
        ledges = list.compactMap { info in
            guard let pid = info[kCGWindowOwnerPID as String] as? Int32, pid != Int32(ownPID),
                  let layer = info[kCGWindowLayer as String] as? Int, layer == 0,
                  let number = info[kCGWindowNumber as String] as? Int,
                  let bounds = info[kCGWindowBounds as String] as? [String: Any],
                  let rect = CGRect(dictionaryRepresentation: bounds as CFDictionary),
                  rect.width >= 80, rect.height >= 60
            else { return nil }
            return Ledge(id: number, rect: rect)
        }
    }

    /// Core Graphics reports window bounds from the top-left of the main
    /// display, which is the screen with its origin at zero in Cocoa.
    private static var mainDisplayHeight: CGFloat {
        NSScreen.screens.first { $0.frame.origin == .zero }?.frame.maxY
            ?? NSScreen.screens.first?.frame.maxY ?? 0
    }
}

/// A borderless, non-activating panel covering one whole screen: the snow
/// must not take focus, join the window cycle or eat a click.
private final class SnowPanel: NSPanel {
    private let snowView: SnowView

    init(display: DesktopPetDisplay, intensity: SnowIntensity) {
        snowView = SnowView(frame: CGRect(origin: .zero, size: display.frame.size),
                            pixelScale: display.backingScaleFactor,
                            intensity: intensity)
        super.init(contentRect: display.frame, styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        identifier = NSUserInterfaceItemIdentifier("miaou-snow-\(display.id)")
        title = L10n.t("snow.headline")
        isReleasedWhenClosed = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        hidesOnDeactivate = false
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        animationBehavior = .none
        isMovable = false
        contentView = snowView
        setFrame(display.frame, display: false)
        orderFrontRegardless()
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    func configure(display: DesktopPetDisplay, intensity: SnowIntensity) {
        snowView.intensity = intensity
        guard frame != display.frame else { return }
        setFrame(display.frame, display: false)
        snowView.frame = CGRect(origin: .zero, size: display.frame.size)
        snowView.pixelScale = display.backingScaleFactor
    }

    func tick(elapsed: TimeInterval, scene: SnowScene) {
        snowView.scene = scene
        snowView.advance(by: CGFloat(elapsed))
    }
}

/// Draws the flakes and the banks as Core Animation layers: one sprite
/// layer per flake and one shape layer per ledge. A full-screen `draw(_:)`
/// would re-rasterize thirty megabytes every frame, which costs a quarter
/// of a core; moving layer positions is left to the GPU instead.
final class SnowView: NSView {
    var intensity: SnowIntensity
    var pixelScale: CGFloat
    /// Ledges and obstacles around this screen, refreshed by the controller.
    var scene = SnowScene()

    private var field = SnowField()
    private var random = SystemRandomNumberGenerator()
    /// One shared white disc, scaled by each flake layer.
    private static let flakeImage: CGImage? = {
        let side = 64
        guard let context = CGContext(data: nil, width: side, height: side,
                                      bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.fillEllipse(in: CGRect(x: 0, y: 0, width: side, height: side))
        return context.makeImage()
    }()

    private var bankLayers: [Int: CAShapeLayer] = [:]
    private var flakeLayers: [CALayer] = []
    private var sinceBankUpdate: CGFloat = 1

    init(frame: CGRect, pixelScale: CGFloat, intensity: SnowIntensity) {
        self.intensity = intensity
        self.pixelScale = pixelScale
        super.init(frame: frame)
        wantsLayer = true
        // No geometry flip: every layer is placed in the layer's own y-up
        // space, so what the headless render shows is what macOS composites.
        layerContentsRedrawPolicy = .never
    }

    required init?(coder: NSCoder) { return nil }

    override var isFlipped: Bool { true }
    override var isOpaque: Bool { return false }

    /// Number of sprite layers currently attached, for the tests.
    var flakeLayerCount: Int { flakeLayers.count }
    /// Number of bank layers currently attached, for the tests.
    var bankLayerCount: Int { bankLayers.count }

    func advance(by elapsed: CGFloat) {
        field.advance(by: elapsed, size: bounds.size, intensity: intensity,
                      scene: scene, using: &random)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        syncFlakeLayers()
        sinceBankUpdate += elapsed
        // Banks move a fraction of a point per second: redrawing them at the
        // frame rate would be wasted work.
        if sinceBankUpdate >= 0.25 {
            sinceBankUpdate = 0
            syncBankLayers()
        }
        CATransaction.commit()
    }

    private func syncFlakeLayers() {
        let flakes = field.flakes
        while flakeLayers.count < flakes.count {
            let sprite = CALayer()
            sprite.contents = Self.flakeImage
            sprite.magnificationFilter = .linear
            sprite.minificationFilter = .linear
            layer?.addSublayer(sprite)
            flakeLayers.append(sprite)
        }
        for (index, sprite) in flakeLayers.enumerated() {
            guard index < flakes.count else {
                sprite.isHidden = true
                continue
            }
            let flake = flakes[index]
            sprite.isHidden = false
            // The field measures y downward from the top; layers measure it
            // upward from the bottom.
            sprite.frame = CGRect(x: flake.x - flake.radius,
                                  y: bounds.height - (flake.y + flake.radius),
                                  width: flake.radius * 2, height: flake.radius * 2)
            sprite.opacity = Float(flake.alpha)
        }
    }

    /// One bank layer per ledge, behind the flakes: the top edge of each
    /// window, the Dock, and the bottom of the screen.
    private func syncBankLayers() {
        let wanted = Set(field.surfaces.map(\.id))
        for (id, bank) in bankLayers where !wanted.contains(id) {
            bank.removeFromSuperlayer()
            bankLayers.removeValue(forKey: id)
        }
        for surface in field.surfaces {
            let bank: CAShapeLayer
            if let existing = bankLayers[surface.id] {
                bank = existing
            } else {
                bank = CAShapeLayer()
                bank.fillColor = CGColor(red: 0.988, green: 0.992, blue: 1, alpha: 0.95)
                bank.strokeColor = CGColor(red: 1, green: 1, blue: 1, alpha: 0.9)
                bank.lineWidth = 1 / max(pixelScale, 1)
                // Banks sit under the flakes.
                layer?.insertSublayer(bank, at: 0)
                bankLayers[surface.id] = bank
            }
            bank.frame = bounds
            bank.path = bankPath(for: surface)
        }
    }

    /// The bank silhouette on a ledge, in the layer's y-up space: the pile
    /// grows from the ledge, which sits at `bounds.height - rect.minY`.
    private func bankPath(for surface: SnowSurface) -> CGPath? {
        let heights = smoothed(surface.heights)
        // Under a point the bank would read as a stray line on the ledge.
        guard heights.count > 1, (heights.max() ?? 0) > 1.2 else { return nil }
        let ledge = bounds.height - surface.rect.minY
        let path = CGMutablePath()
        path.move(to: CGPoint(x: surface.rect.minX, y: ledge))
        for (index, column) in heights.enumerated() {
            let x = surface.rect.minX + CGFloat(index) * SnowField.columnWidth
            path.addLine(to: CGPoint(x: x, y: ledge + column))
        }
        path.addLine(to: CGPoint(x: surface.rect.maxX, y: ledge + (heights.last ?? 0)))
        path.addLine(to: CGPoint(x: surface.rect.maxX, y: ledge))
        path.closeSubpath()
        return path
    }

    /// Neighbouring columns averaged, so the crest curves instead of
    /// stepping one column at a time.
    private func smoothed(_ raw: [CGFloat]) -> [CGFloat] {
        guard raw.count > 2 else { return raw }
        var smoothed = raw
        for index in 1..<(raw.count - 1) {
            smoothed[index] = (raw[index - 1] + 2 * raw[index] + raw[index + 1]) / 4
        }
        return smoothed
    }
}

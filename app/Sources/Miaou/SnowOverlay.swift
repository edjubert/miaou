import AppKit
import Combine

/// One transparent, click-through window per screen: the snow falls over
/// whatever is behind it, including other apps, and never steals a click.
/// Mirrors `DesktopPetController`: same screen selection, same settings
/// notifications, and no timer at all while the setting is off.
final class SnowController {
    private let defaults = UserDefaults.standard
    private var observations: Set<AnyCancellable> = []
    private var panels: [CGDirectDisplayID: SnowPanel] = [:]
    private var timer: Timer?
    private var previousTime: TimeInterval = 0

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
    }

    private func updateSettings() {
        guard SnowSettings.enabled(defaults), !Self.reducedMotion else {
            removePanels()
            return
        }
        let intensity = SnowSettings.intensity(defaults)
        let mode = SnowSettings.screens(defaults)
        let displays = mode.displays(from: DesktopPetDisplay.available, primaryID: CGMainDisplayID())
        guard !displays.isEmpty else {
            removePanels()
            return
        }
        let selected = Set(displays.map(\.id))
        for id in Array(panels.keys) where !selected.contains(id) {
            panels.removeValue(forKey: id)?.close()
        }
        for display in displays {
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
        for panel in panels.values {
            panel.tick(elapsed: elapsed)
        }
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

    func tick(elapsed: TimeInterval) {
        snowView.advance(by: CGFloat(elapsed))
        snowView.needsDisplay = true
    }
}

/// Draws the flakes and the drift as Core Animation layers: one sprite
/// layer per flake and one shape layer for the bank. A full-screen
/// `draw(_:)` would re-rasterize thirty megabytes every frame, which costs
/// a quarter of a core; moving layer positions is left to the GPU instead.
final class SnowView: NSView {
    var intensity: SnowIntensity
    var pixelScale: CGFloat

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

    private let bankLayer = CAShapeLayer()
    private var flakeLayers: [CALayer] = []
    private var sinceBankUpdate: CGFloat = 1

    init(frame: CGRect, pixelScale: CGFloat, intensity: SnowIntensity) {
        self.intensity = intensity
        self.pixelScale = pixelScale
        super.init(frame: frame)
        wantsLayer = true
        layer?.isGeometryFlipped = true
        layerContentsRedrawPolicy = .never
        bankLayer.fillColor = CGColor(red: 0.988, green: 0.992, blue: 1, alpha: 0.95)
        bankLayer.strokeColor = CGColor(red: 1, green: 1, blue: 1, alpha: 0.9)
        bankLayer.lineWidth = 1 / max(pixelScale, 1)
        bankLayer.frame = bounds
        layer?.addSublayer(bankLayer)
    }

    required init?(coder: NSCoder) { return nil }

    override var isFlipped: Bool { true }
    override var isOpaque: Bool { return false }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        bankLayer.frame = bounds
        CATransaction.commit()
    }

    /// Number of sprite layers currently attached, for the tests.
    var flakeLayerCount: Int { flakeLayers.count }

    func advance(by elapsed: CGFloat) {
        field.advance(by: elapsed, size: bounds.size, intensity: intensity, using: &random)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        syncFlakeLayers()
        sinceBankUpdate += elapsed
        // The bank moves a fraction of a point per second: redrawing it at
        // the frame rate would be wasted work.
        if sinceBankUpdate >= 0.25 {
            sinceBankUpdate = 0
            updateBank()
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
            sprite.frame = CGRect(x: flake.x - flake.radius, y: flake.y - flake.radius,
                                  width: flake.radius * 2, height: flake.radius * 2)
            sprite.opacity = Float(flake.alpha)
        }
    }

    /// The bank along the bottom edge: a filled silhouette of the height
    /// field, with a lighter crest so it reads as snow and not as a bar.
    private func updateBank() {
        let heights = smoothedDrift()
        guard heights.count > 1, heights.contains(where: { $0 > 1.2 }) else {
            bankLayer.path = nil
            return
        }
        // The backing layer of a flipped view draws with y growing down, the
        // same space the flake sprites use: the bank hangs on the bottom
        // edge, at y = bounds.height.
        let bottom = bounds.height
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 0, y: bottom))
        for (index, column) in heights.enumerated() {
            let x = CGFloat(index) * SnowField.columnWidth
            path.addLine(to: CGPoint(x: x, y: bottom - column))
        }
        path.addLine(to: CGPoint(x: bounds.width, y: bottom - (heights.last ?? 0)))
        path.addLine(to: CGPoint(x: bounds.width, y: bottom))
        path.closeSubpath()
        bankLayer.path = path
    }

    /// Neighbouring columns averaged, so the crest curves instead of
    /// stepping one column at a time.
    private func smoothedDrift() -> [CGFloat] {
        let raw = field.drift
        guard raw.count > 2 else { return raw }
        var smoothed = raw
        for index in 1..<(raw.count - 1) {
            smoothed[index] = (raw[index - 1] + 2 * raw[index] + raw[index + 1]) / 4
        }
        return smoothed
    }
}

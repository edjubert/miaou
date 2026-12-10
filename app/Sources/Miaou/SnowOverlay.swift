import AppKit
import Combine
import QuartzCore

/// One transparent, click-through window per screen: the snow falls over
/// whatever is behind it, including other apps, and never steals a click.
/// Mirrors `DesktopPetController`: same screen selection, same settings
/// notifications, and no timer at all while the setting is off.
final class SnowController {
    private let defaults = UserDefaults.standard
    private let pets: DesktopPetController?
    private var observations: Set<AnyCancellable> = []
    private var panels: [CGDirectDisplayID: SnowPanel] = [:]
    private var timer: Timer?
    /// Display-linked driver on macOS 14 and later: frames land on a screen
    /// refresh instead of wherever a free timer happens to fall.
    private var displayLink: AnyObject?
    /// Set while the link has not proved it delivers frames.
    private var linkWatchdog: Timer?
    /// Retries the link after a fallback: one created before the app has its
    /// display connection never delivers a frame.
    private var linkRetry: Timer?
    /// App Nap throttles the display link to nothing, which freezes the snow.
    private var activity: NSObjectProtocol?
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
        // No point simulating a decoration nobody can see.
        NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.screensDidSleepNotification)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.pauseDriver() }
            .store(in: &observations)
        NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.screensDidWakeNotification)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.resumeDriver() }
            .store(in: &observations)
        // A desktop switch takes the accumulated snow with it, on the screen
        // that switched only.
        NSWorkspace.shared.notificationCenter.publisher(
            for: NSWorkspace.activeSpaceDidChangeNotification
        )
        .receive(on: RunLoop.main)
        .sink { [weak self] _ in self?.applySpaceChange() }
        .store(in: &observations)
        updateSettings()
    }

    func stop() {
        removePanels()
        observations.removeAll()
    }

    /// macOS switches the desktop of one display, and the notification does
    /// not say which. With separate spaces the switch follows the pointer, so
    /// its display is the one whose space moved; keyboard focus can sit on
    /// another display, so it is only a fallback.
    private func applySpaceChange() {
        guard !panels.isEmpty else { return }
        let pointer = NSEvent.mouseLocation
        let panel = panels.values.first { $0.display.frame.contains(pointer) }
            ?? panels.values.first { $0.display.frame == NSScreen.main?.frame }
        panel?.spaceChanged()
    }

    private func removePanels() {
        timer?.invalidate()
        timer = nil
        if #available(macOS 14.0, *) { (displayLink as? CADisplayLink)?.invalidate() }
        displayLink = nil
        linkWatchdog?.invalidate()
        linkWatchdog = nil
        linkRetry?.invalidate()
        linkRetry = nil
        if let activity { ProcessInfo.processInfo.endActivity(activity) }
        activity = nil
        panels.values.forEach { $0.close() }
        panels.removeAll()
    }

    private func updateSettings() {
        // The season decides whether there is anything to fall at all: the
        // setting is the user's wish, the calendar has the final word.
        let weather = Season.effective().effects.weather
        guard SnowSettings.enabled(defaults),
              weather != .none,
              !Self.reducedMotion else {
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
                panel.configure(display: display, intensity: intensity, weather: weather)
            } else {
                panels[display.id] = SnowPanel(display: display, intensity: intensity,
                                               weather: weather)
            }
        }
        guard timer == nil, displayLink == nil else { return tick() }
        previousTime = ProcessInfo.processInfo.systemUptime
        tick()
        startDriver()
    }

    /// Advances the snow on the screen refresh when macOS offers a display
    /// link, and on a 30 Hz timer otherwise. A late main thread then costs a
    /// frame instead of leaving the motion off cadence.
    private func startDriver() {
        if activity == nil {
            activity = ProcessInfo.processInfo.beginActivity(
                options: [.userInitiatedAllowingIdleSystemSleep],
                reason: "Snow overlay")
        }
        if #available(macOS 14.0, *), let screen = NSScreen.main {
            let link = screen.displayLink(target: self, selector: #selector(displayLinkFired))
            link.add(to: .main, forMode: .common)
            displayLink = link
            // The link is not guaranteed to deliver: on some machines it
            // never calls back, which would freeze the snow outright. If no
            // frame arrives shortly, drop it for a timer at the screen rate.
            linkWatchdog = Timer.scheduledTimer(withTimeInterval: Self.linkWatchdogDelay,
                                                repeats: false) { [weak self] _ in
                self?.fallBackToTimer()
            }
            return
        }
        startTimer()
    }

    private func startTimer() {
        guard timer == nil else { return }
        let animation = Timer(timeInterval: 1 / 60, repeats: true) { [weak self] _ in self?.tick() }
        timer = animation
        RunLoop.main.add(animation, forMode: .common)
    }

    /// Screens asleep: stop driving the snow until they come back.
    private func pauseDriver() {
        timer?.invalidate()
        timer = nil
        linkWatchdog?.invalidate()
        linkWatchdog = nil
        if #available(macOS 14.0, *) { (displayLink as? CADisplayLink)?.invalidate() }
        displayLink = nil
    }

    private func resumeDriver() {
        guard !panels.isEmpty, timer == nil, displayLink == nil else { return }
        previousTime = ProcessInfo.processInfo.systemUptime
        startDriver()
    }

    /// No frame from the display link: keep the snow moving on a timer, and
    /// try the link again later rather than downgrading for good.
    private func fallBackToTimer() {
        guard displayLink != nil else { return }
        if #available(macOS 14.0, *) { (displayLink as? CADisplayLink)?.invalidate() }
        displayLink = nil
        startTimer()
        tick()
        scheduleLinkRetry()
    }

    private func scheduleLinkRetry() {
        linkRetry?.invalidate()
        linkRetry = Timer.scheduledTimer(withTimeInterval: Self.linkRetryInterval,
                                         repeats: false) { [weak self] _ in
            self?.retryLink()
        }
    }

    private func retryLink() {
        guard !panels.isEmpty, displayLink == nil else { return }
        guard #available(macOS 14.0, *), let screen = NSScreen.main else {
            return scheduleLinkRetry()
        }
        let link = screen.displayLink(target: self, selector: #selector(displayLinkFired))
        link.add(to: .main, forMode: .common)
        displayLink = link
        linkWatchdog = Timer.scheduledTimer(withTimeInterval: Self.linkWatchdogDelay,
                                            repeats: false) { [weak self] _ in
            self?.fallBackToTimer()
        }
    }

    /// The snow advances on every callback of the link, so it runs at the
    /// screen's own refresh rate. The field integrates the real elapsed time,
    /// so a late frame costs one frame instead of drifting.
    @objc private func displayLinkFired() {
        if let linkWatchdog {
            linkWatchdog.invalidate()
            self.linkWatchdog = nil
        }
        // The link delivers: the timer was only a stand-in.
        if timer != nil {
            timer?.invalidate()
            timer = nil
        }
        linkRetry?.invalidate()
        linkRetry = nil
        tick()
    }

    /// How long a fresh link has to deliver before it is dropped, and how
    /// long to wait before trying again.
    static let linkWatchdogDelay: TimeInterval = 1.5
    static let linkRetryInterval: TimeInterval = 15

    private func tick() {
        guard !panels.isEmpty else { return }
        let now = ProcessInfo.processInfo.systemUptime
        let elapsed = min(max(now - previousTime, 0), 0.1)
        previousTime = now
        let feet = pets?.petFrames ?? []
        let pointer = NSEvent.mouseLocation
        for panel in panels.values {
            let events = panel.pointerEvents(to: pointer)
            panel.tick(elapsed: elapsed,
                       obstacles: panel.localFrames(feet) + events.stroke,
                       touch: events.touch)
        }
    }
}

/// A borderless, non-activating panel covering one whole screen: the snow
/// must not take focus, join the window cycle or eat a click.
private final class SnowPanel: NSPanel {
    private let snowView: SnowView
    private(set) var display: DesktopPetDisplay

    init(display: DesktopPetDisplay, intensity: SnowIntensity, weather: Weather) {
        self.display = display
        snowView = SnowView(frame: CGRect(origin: .zero, size: display.frame.size),
                            intensity: intensity, weather: weather)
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

    func configure(display: DesktopPetDisplay, intensity: SnowIntensity, weather: Weather) {
        self.display = display
        snowView.intensity = intensity
        snowView.weather = weather
        guard frame != display.frame else { return }
        setFrame(display.frame, display: false)
        snowView.frame = CGRect(origin: .zero, size: display.frame.size)
    }

    private var lastPointer: CGPoint?

    /// What the pointer did on this display since the last tick: the stroke
    /// it drew, as a box wide enough to wipe the bank it crossed, and the
    /// point where it touched the ground. Both stay empty when the pointer
    /// is elsewhere or has not moved: a resting cursor should not dig a hole
    /// in the snow nor splash all night.
    func pointerEvents(to screenPoint: CGPoint) -> (stroke: [CGRect], touch: CGPoint?) {
        guard let local = SnowGeometry.viewPoint(screenPoint, displayFrame: display.frame) else {
            lastPointer = nil
            return ([], nil)
        }
        let previous = lastPointer ?? local
        lastPointer = local
        guard local != previous else { return ([], nil) }
        let radius = SnowField.pointerRadius
        let stroke = CGRect(x: min(previous.x, local.x) - radius,
                            y: min(previous.y, local.y) - radius,
                            width: abs(local.x - previous.x) + radius * 2,
                            height: abs(local.y - previous.y) + radius * 2)
        // A pointer that reaches the bottom edge touches the ground there.
        let touch = local.y >= display.frame.height - SnowField.splashBand
            ? CGPoint(x: local.x, y: display.frame.height) : nil
        return ([stroke], touch)
    }

    /// Screen frames translated into this panel's own coordinates, where y
    /// grows down from the top of its display.
    func localFrames(_ frames: [CGRect]) -> [CGRect] {
        let screen = CGRect(origin: .zero, size: display.frame.size)
        return frames.compactMap { frame in
            let local = CGRect(x: frame.minX - display.frame.minX,
                               y: display.frame.height - (frame.maxY - display.frame.minY),
                               width: frame.width, height: frame.height)
            return local.intersects(screen) ? local : nil
        }
    }

    /// The desktop of this screen changed.
    func spaceChanged() {
        snowView.spaceChanged()
    }

    func tick(elapsed: TimeInterval, obstacles: [CGRect], touch: CGPoint?) {
        snowView.obstacles = obstacles
        snowView.pointerTouch = touch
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
    /// What falls. Switching it throws the particles away: a season change
    /// must not leave a half-fallen snowfield drifting as rain.
    var weather: Weather {
        didSet {
            guard weather != oldValue else { return }
            reset()
        }
    }
    /// Footprints the snow is cleared from, in view coordinates: the cat.
    var obstacles: [CGRect] = []
    /// Where the pointer touched the ground since the last frame, in view
    /// coordinates. Rain splashes there, once.
    var pointerTouch: CGPoint?

    private var field: SnowField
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

    /// One shared streak, stretched by each drop layer.
    private static let streakImage: CGImage? = {
        let width: CGFloat = 8, height: CGFloat = 32
        guard let context = CGContext(data: nil, width: Int(width), height: Int(height),
                                      bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        context.setFillColor(CGColor(red: 0.85, green: 0.91, blue: 1, alpha: 1))
        let capsule = CGRect(x: 0, y: 0, width: width, height: height)
        context.addPath(CGPath(roundedRect: capsule, cornerWidth: width / 2,
                               cornerHeight: width / 2, transform: nil))
        context.fillPath()
        return context.makeImage()
    }()

    private let bankLayer = CAShapeLayer()
    private var flakeLayers: [CALayer] = []
    private var sinceBankUpdate: CGFloat = 1

    init(frame: CGRect, intensity: SnowIntensity, weather: Weather = .snow) {
        self.intensity = intensity
        self.weather = weather
        self.field = SnowField(weather: weather)
        super.init(frame: frame)
        wantsLayer = true
        layer?.isGeometryFlipped = true
        layerContentsRedrawPolicy = .never
        bankLayer.fillColor = CGColor(red: 0.988, green: 0.992, blue: 1, alpha: 0.95)
        // No stroke: the outline would trace the bottom and the sides of
        // the screen as well as the crest.
        bankLayer.strokeColor = nil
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

    /// Throws the particles away and starts the new weather on a clean field.
    private func reset() {
        field = SnowField(weather: weather)
        for sprite in flakeLayers { sprite.removeFromSuperlayer() }
        flakeLayers.removeAll()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        updateBank()
        CATransaction.commit()
    }

    func advance(by elapsed: CGFloat) {
        if weather == .rain, let touch = pointerTouch {
            field.splash(at: touch, using: &random)
        }
        pointerTouch = nil
        field.advance(by: elapsed, size: bounds.size, intensity: intensity,
                      obstacles: obstacles, using: &random)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        syncFlakeLayers()
        sinceBankUpdate += elapsed
        // The bank moves a fraction of a point per second: redrawing it at
        // the frame rate would be wasted work, except while it sinks away.
        // Rain leaves nothing on the ground, so it never redraws it.
        if weather == .snow, sinceBankUpdate >= 0.25 || field.isCollapsing {
            sinceBankUpdate = 0
            updateBank()
        }
        CATransaction.commit()
    }

    /// The desktop changed: the bank leaves the ground at once, so the next
    /// space never shows snow it did not earn, and the snow still in the air
    /// is shaken like a snow globe.
    func spaceChanged() {
        guard weather == .snow else { return }
        field.dropBank()
        field.shake(using: &random)
        // The bank now sinks over a third of a second: let the next frame
        // draw it as it goes.
        sinceBankUpdate = 1
    }

    private func syncFlakeLayers() {
        let flakes = field.flakes
        while flakeLayers.count < flakes.count {
            let sprite = CALayer()
            sprite.contents = weather == .rain ? Self.streakImage : Self.flakeImage
            sprite.magnificationFilter = .linear
            sprite.minificationFilter = .linear
            // Without these, every frame resolves an implicit animation for
            // each property of each flake, which is the bulk of the cost.
            sprite.actions = ["position": NSNull(), "bounds": NSNull(),
                              "opacity": NSNull(), "contents": NSNull(),
                              "hidden": NSNull()]
            layer?.addSublayer(sprite)
            flakeLayers.append(sprite)
        }
        for (index, sprite) in flakeLayers.enumerated() {
            guard index < flakes.count else {
                if !sprite.isHidden { sprite.isHidden = true }
                continue
            }
            let flake = flakes[index]
            if sprite.isHidden { sprite.isHidden = false }
            // A particle never changes size: bounds are set once, the frame
            // only moves it. A drop is a streak, so it is taller than wide.
            let size = weather == .rain
                ? CGSize(width: max(1, flake.radius * 0.9), height: max(6, flake.radius * 7))
                : CGSize(width: flake.radius * 2, height: flake.radius * 2)
            if sprite.bounds.size != size {
                sprite.bounds = CGRect(origin: .zero, size: size)
            }
            sprite.position = CGPoint(x: flake.x, y: flake.y)
            let alpha = Float(flake.alpha)
            if sprite.opacity != alpha { sprite.opacity = alpha }
        }
    }

    /// The bank along the bottom edge: a filled silhouette of the height
    /// field, restricted to the columns that hold snow. A path across the
    /// whole width would draw a hairline over the entire screen as soon as
    /// one flake lands.
    private func updateBank() {
        // Rain never piles up: the bank layer stays empty.
        guard weather == .snow else {
            bankLayer.path = nil
            return
        }
        bankLayer.path = Self.bankPath(heights: smoothedDrift(),
                                       columnWidth: SnowField.columnWidth,
                                       bottom: bounds.height)
    }

    /// Silhouette of a bank, in the layer's y-down space: from the bottom
    /// edge of the screen up to each column height, over the snow only.
    static func bankPath(heights: [CGFloat], columnWidth: CGFloat,
                         bottom: CGFloat) -> CGPath? {
        guard columnWidth > 0, heights.count > 1,
              let first = heights.firstIndex(where: { $0 > 0.6 }),
              let last = heights.lastIndex(where: { $0 > 0.6 })
        else { return nil }
        let path = CGMutablePath()
        path.move(to: CGPoint(x: CGFloat(first) * columnWidth, y: bottom))
        for index in first...last {
            path.addLine(to: CGPoint(x: CGFloat(index) * columnWidth,
                                     y: bottom - heights[index]))
        }
        // One column past the last one, so its snow reaches its full width.
        path.addLine(to: CGPoint(x: CGFloat(last + 1) * columnWidth,
                                 y: bottom - heights[last]))
        path.addLine(to: CGPoint(x: CGFloat(last + 1) * columnWidth, y: bottom))
        path.closeSubpath()
        return path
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

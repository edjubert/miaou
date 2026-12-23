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
    /// Time of the last frame, to notice a driver that stopped delivering.
    private var lastTick = ProcessInfo.processInfo.systemUptime
    /// Checks that the overlay is still driven, whatever the notifications did.
    private var driverWatchdog: Timer?
    /// The cat's frames at the last tick, to know whether it moved at all.
    private var lastFeet: [CGRect] = []
    /// The other apps' windows, polled twice per second and shared with the
    /// cat's controller (see MiaouApp): one observer means one window server
    /// round trip per poll. The staged thumbnails and the overlays that hug
    /// the top of a screen are kept out by geometry, not by title: window
    /// names only come with the screen recording permission, and the
    /// exclusions must hold without it.
    private let windows: WindowObserver
    /// The full-screen takeover, smoothed so it does not flash.
    private var fullScreen = FullScreenWatch()
    private var observesWindows = false

    init(pets: DesktopPetController? = nil, windows: WindowObserver = WindowObserver()) {
        self.pets = pets
        self.windows = windows
        // The roofs follow the windows the shared observer sees. The cat
        // reads the same snapshot for its full-screen stand-down.
        windows.subscribe { [weak self] poll in
            guard let self, self.observesWindows else { return }
            self.panels.values.forEach { $0.updateRoofs(poll.standing) }
        }
    }

    /// Reduced motion wins over the setting: a full screen of drifting
    /// particles is exactly what the accessibility option asks us not to do.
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
            .sink { [weak self] _ in self?.updateDisplays() }
            .store(in: &observations)
        NotificationCenter.default.publisher(for: .NSCalendarDayChanged)
            .merge(with: NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange),
                   NotificationCenter.default.publisher(for: .NSSystemClockDidChange))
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
        // Sleep and wake notifications are the only path back to a running
        // driver, and one that never arrives leaves the panels showing their
        // last frame: weather that stays frozen for good. Do not rely on them.
        driverWatchdog = Timer.scheduledTimer(withTimeInterval: Self.driverCheckInterval,
                                              repeats: true) { [weak self] _ in
            self?.verifyDriver()
        }
        updateSettings()
    }

    func stop() {
        removePanels()
        driverWatchdog?.invalidate()
        driverWatchdog = nil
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
        if observesWindows {
            windows.reset()
            panel?.updateRoofs([])
        }
    }

    private func updateDisplays() {
        windows.reset()
        panels.values.forEach { $0.updateRoofs([]) }
        updateSettings()
    }

    private func removePanels() {
        observesWindows = false
        windows.reset()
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
        let effects = Season.effective().effects
        let weather = effects.weather
        guard SnowSettings.enabled(defaults),
              weather != .none,
              !Self.reducedMotion else {
            removePanels()
            return
        }
        let intensity = SnowSettings.intensity(defaults)
        let sleigh = effects.sleigh && SnowSettings.sleighEnabled(defaults)
        // The bed follows the cat: a third of the height it stands at,
        // measured without its decoration, so a hat never deepens the snow.
        let petSize = DesktopPetSize(rawValue: defaults.string(forKey: "desktopPetSize") ?? "")
            ?? .medium
        let pet = BarPet(rawValue: defaults.string(forKey: "desktopPetPet") ?? "") ?? .chonk
        let bedHeight = petSize.dimensions(for: pet, decoration: .none).height / WeatherField.bedsPerCat
        let mode = SnowSettings.screens(defaults)
        let displays = mode.displays(from: DesktopPetDisplay.available, primaryID: CGMainDisplayID())
        guard !displays.isEmpty else {
            removePanels()
            return
        }
        let usesWindows = effects.settlesOnWindows || effects.rainsOnWindows
        if observesWindows != usesWindows {
            observesWindows = usesWindows
            windows.reset()
        }
        let selected = Set(displays.map(\.id))
        for id in Array(panels.keys) where !selected.contains(id) {
            panels.removeValue(forKey: id)?.close()
        }
        for display in displays {
            if let panel = panels[display.id] {
                panel.configure(display: display, intensity: intensity, weather: weather,
                                bedHeight: bedHeight, sleigh: sleigh)
            } else {
                panels[display.id] = SnowPanel(display: display, intensity: intensity,
                                               weather: weather, bedHeight: bedHeight,
                                               sleigh: sleigh)
            }
        }
        if !observesWindows {
            panels.values.forEach { $0.updateRoofs([]) }
        } else if let standing = windows.standing {
            panels.values.forEach { $0.updateRoofs(standing) }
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
        windows.reset()
        timer?.invalidate()
        timer = nil
        linkWatchdog?.invalidate()
        linkWatchdog = nil
        if #available(macOS 14.0, *) { (displayLink as? CADisplayLink)?.invalidate() }
        displayLink = nil
    }

    private func resumeDriver() {
        guard !panels.isEmpty, timer == nil, displayLink == nil else { return }
        updateSettings()
    }

    /// Re-arm the driver when no frame landed for longer than a link gets to
    /// prove itself, so a missed wake notification cannot freeze the weather.
    private func verifyDriver() {
        guard !panels.isEmpty else { return }
        // A sleeping display is meant to have no driver at all.
        let awake = panels.keys.contains { CGDisplayIsAsleep($0) == 0 }
        let now = ProcessInfo.processInfo.systemUptime
        guard Self.driverIsStalled(lastTick: lastTick, now: now,
                                   screensAwake: awake, hasPanels: true) else { return }
        if displayLink != nil {
            fallBackToTimer()
            return
        }
        // A timer that exists but no longer fires.
        timer?.invalidate()
        timer = nil
        previousTime = now
        resumeDriver()
    }

    /// Whether frames stopped while the overlay is still on screen and the
    /// display is awake.
    static func driverIsStalled(lastTick: TimeInterval, now: TimeInterval,
                                screensAwake: Bool, hasPanels: Bool) -> Bool {
        hasPanels && screensAwake && now - lastTick > driverStallDelay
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
    /// How long without a frame counts as a stalled driver, and how often the
    /// overlay checks that it is still driven. The check must not race with
    /// `linkWatchdogDelay`.
    static let driverStallDelay: TimeInterval = 3
    static let driverCheckInterval: TimeInterval = 2

    private func tick() {
        guard !panels.isEmpty else { return }
        let now = ProcessInfo.processInfo.systemUptime
        lastTick = now
        // Cap catch-up after a late frame so fast rain does not jump
        // across the screen when the main thread resumes.
        let elapsed = min(max(now - previousTime, 0), 1 / 30)
        previousTime = now
        let feet = pets?.petFrames ?? []
        // A sleeping cat neither ploughs nor mows: its frames only count as
        // obstacles while they move. Otherwise the bed grew back under it and
        // was cut again, over and over.
        let moved = feet != lastFeet
        lastFeet = feet
        let pointer = NSEvent.mouseLocation
        // The observer runs whatever the season: the full-screen takeover
        // is watched always, the roofs only while a season uses them.
        windows.poll(now: now)
        let covered = SnowSettings.onFullScreen(defaults) ? [] : fullScreenDisplayIDs()
        // Submit both displays' layer updates in one Core Animation transaction.
        CATransaction.begin()
        for panel in panels.values {
            let events = panel.pointerEvents(to: pointer)
            panel.tick(elapsed: elapsed,
                       obstacles: moved ? panel.localFrames(feet) : [],
                       pointerObstacles: events.stroke,
                       touch: events.touch,
                       visible: !covered.contains(panel.display.id))
        }
        CATransaction.commit()
    }

    /// The displays under a full-screen takeover right now: a video or a
    /// whole app covering one end to end. The decorations stand down on
    /// those displays alone; the others keep their weather.
    private func fullScreenDisplayIDs() -> Set<CGDirectDisplayID> {
        guard let standing = windows.standing else { return [] }
        var detected: Set<CGDirectDisplayID> = []
        for panel in panels.values {
            let takenOver = standing.contains {
                WindowObserver.isFullScreenTakeover($0.frame, covering: panel.display.frame,
                                                    visibleFrame: panel.display.visibleFrame)
            }
            if takenOver { detected.insert(panel.display.id) }
        }
        return fullScreen.update(detected: detected, all: Set(panels.keys))
    }
}

/// A borderless, non-activating panel covering one whole screen: the snow
/// must not take focus, join the window cycle or eat a click.
private final class SnowPanel: NSPanel {
    private let snowView: WeatherView
    private(set) var display: DesktopPetDisplay

    init(display: DesktopPetDisplay, intensity: EffectStep, weather: Weather,
         bedHeight: CGFloat, sleigh: Bool) {
        self.display = display
        snowView = WeatherView(frame: CGRect(origin: .zero, size: display.frame.size),
                            intensity: intensity, weather: weather, bedHeight: bedHeight)
        snowView.sleighOnSpaceChange = sleigh
        snowView.statsScale = SnowStats.scale(for: display.id,
                                              frameWidthPoints: Double(display.frame.width))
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
        // No fullScreenAuxiliary: a window that joins the full-screen spaces
        // floats over a film, and the window server puts it back there at
        // every space change whatever we do with orderOut. Without the flag
        // the system keeps the decorations out of a full-screen takeover on
        // its own.
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        animationBehavior = .none
        isMovable = false
        contentView = snowView
        setFrame(display.frame, display: false)
        orderFrontRegardless()
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    func configure(display: DesktopPetDisplay, intensity: EffectStep, weather: Weather,
                   bedHeight: CGFloat, sleigh: Bool) {
        self.display = display
        snowView.intensity = intensity
        snowView.weather = weather
        snowView.bedHeight = bedHeight
        snowView.sleighOnSpaceChange = sleigh
        snowView.statsScale = SnowStats.scale(for: display.id,
                                              frameWidthPoints: Double(display.frame.width))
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
        guard let local = WeatherGeometry.viewPoint(screenPoint, displayFrame: display.frame) else {
            lastPointer = nil
            return ([], nil)
        }
        let previous = lastPointer ?? local
        lastPointer = local
        guard local != previous else { return ([], nil) }
        let radius = WeatherField.pointerRadius
        let stroke = CGRect(x: min(previous.x, local.x) - radius,
                            y: min(previous.y, local.y) - radius,
                            width: abs(local.x - previous.x) + radius * 2,
                            height: abs(local.y - previous.y) + radius * 2)
        // A pointer that reaches the bottom edge touches the ground there.
        let touch = local.y >= display.frame.height - WeatherField.splashBand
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

    /// Cache the window edges in the panel's coordinate system. A window
    /// whose top is off-screen can still expose one of its sides to rain.
    func updateRoofs(_ surfaces: [WindowSurface]) {
        let frame = display.frame
        let inset = WindowSurface.roofInset
        snowView.roofs = surfaces.compactMap { surface in
            guard surface.frame.intersects(frame) else { return nil }
            let left = surface.frame.minX - frame.minX
            return WeatherField.Roof(
                id: surface.id,
                x: left + inset,
                y: frame.maxY - surface.frame.maxY,
                width: max(0, surface.frame.width - inset * 2),
                left: left,
                right: left + surface.frame.width,
                height: surface.frame.height)
        }
    }

    /// The desktop of this screen changed.
    func spaceChanged() {
        snowView.spaceChanged()
    }

    /// True while a full-screen app or video covers this display: the panel
    /// stands down, frozen, and comes back where it stood once the take
    /// over ends.
    private var stoodDown = false

    func tick(elapsed: TimeInterval, obstacles: [CGRect], pointerObstacles: [CGRect],
              touch: CGPoint?, visible: Bool) {
        if !visible {
            if !stoodDown {
                stoodDown = true
                orderOut(nil)
            }
            return
        }
        if stoodDown {
            stoodDown = false
            // The pointer moved while nobody watched: its last known place
            // would dig a hole across the bank on the first tick back.
            lastPointer = nil
            orderFrontRegardless()
        }
        snowView.obstacles = obstacles
        snowView.pointerObstacles = pointerObstacles
        snowView.pointerTouch = touch
        snowView.advance(by: CGFloat(elapsed))
    }
}

/// Draws the particles and the drift as Core Animation layers: one sprite
/// layer per particle and one shape layer for the bank. A full-screen
/// `draw(_:)` would re-rasterize thirty megabytes every frame, which costs
/// a quarter of a core; moving layer positions is left to the GPU instead.
final class WeatherView: NSView {
    var intensity: EffectStep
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
    /// The stroke the pointer drew since the last frame, in view
    /// coordinates. Kept apart from the cat's footprints so the counters
    /// know who cleared what.
    var pointerObstacles: [CGRect] = []
    /// Real meters one point of bank is worth on this screen, calibrated on
    /// the display's physical width by the panel that owns the view. The
    /// fallback reads one point as one millimeter.
    var statsScale: Double = SnowStats.fallbackMetersPerPoint
    /// Window edges in view coordinates, for snow banks and rain impacts.
    var roofs: [WeatherField.Roof] = []
    /// Where the pointer touched the ground since the last frame, in view
    /// coordinates. Rain splashes there, once.
    var pointerTouch: CGPoint?

    /// Tallest the bed may grow, in points: the pet size sets it.
    var bedHeight: CGFloat
    /// True when Santa's sleigh clears the snow bank on a desktop switch.
    var sleighOnSpaceChange = false {
        didSet {
            guard !sleighOnSpaceChange, field.isSleighOut else { return }
            sinkSnowBank()
            sleighLayers.clear()
        }
    }
    private var field: WeatherField
    private var random = SystemRandomNumberGenerator()
    /// One shared white disc, scaled by each particle layer.
    private static let particleImage: CGImage? = {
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

    /// The head is defined and the tail fades in the direction the drop came from.
    private static let streakImage: CGImage? = {
        let width: CGFloat = 8, height: CGFloat = 48
        let space = CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(data: nil, width: Int(width), height: Int(height),
                                      bitsPerComponent: 8, bytesPerRow: 0,
                                      space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let gradient = CGGradient(colorsSpace: space, colors: [
                CGColor(red: 0.89, green: 0.95, blue: 1, alpha: 1),
                CGColor(red: 0.74, green: 0.87, blue: 1, alpha: 0.60),
                CGColor(red: 0.68, green: 0.82, blue: 1, alpha: 0)
              ] as CFArray, locations: [0, 0.32, 1])
        else { return nil }
        let capsule = CGRect(x: 0, y: 0, width: width, height: height)
        context.addPath(CGPath(roundedRect: capsule, cornerWidth: width / 2,
                               cornerHeight: width / 2, transform: nil))
        context.clip()
        context.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: height), options: [])
        return context.makeImage()
    }()

    private static let rippleImage: CGImage? = {
        guard let context = CGContext(data: nil, width: 96, height: 28,
                                      bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        context.setStrokeColor(CGColor(red: 0.28, green: 0.52, blue: 0.72, alpha: 0.65))
        context.setLineWidth(3.5)
        context.strokeEllipse(in: CGRect(x: 3, y: 3, width: 90, height: 22))
        context.setStrokeColor(CGColor(red: 0.91, green: 0.97, blue: 1, alpha: 1))
        context.setLineWidth(2.5)
        context.strokeEllipse(in: CGRect(x: 5, y: 5, width: 86, height: 18))
        return context.makeImage()
    }()

    /// Leaves come in five colours, from gold to red through the oranges, and
    /// two shapes: one shared sprite per pair like the petals.
    static let leafVariants = 10
    private static let leafImages: [CGImage] = {
        let side: CGFloat = 32
        var images: [CGImage] = []
        for colour in WeatherView.leafColours {
            for shape in 0..<2 {
                guard let context = CGContext(data: nil, width: Int(side), height: Int(side),
                                              bitsPerComponent: 8, bytesPerRow: 0,
                                              space: CGColorSpaceCreateDeviceRGB(),
                                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
                else { continue }
                context.setFillColor(CGColor(red: colour.0, green: colour.1,
                                             blue: colour.2, alpha: 1))
                let box = CGRect(x: 0, y: 0, width: side, height: side)
                switch shape {
                case 0:   // a broad leaf, pointed at one end
                    context.fillEllipse(in: box.insetBy(dx: 4, dy: 9))
                    context.move(to: CGPoint(x: 14, y: 22))
                    context.addLine(to: CGPoint(x: 30, y: 8))
                    context.addLine(to: CGPoint(x: 16, y: 9))
                    context.closePath()
                    context.fillPath()
                default:  // a slim leaf, on its stalk
                    context.fillEllipse(in: box.insetBy(dx: 11, dy: 4))
                    context.fill(CGRect(x: 14, y: 22, width: 3, height: 8))
                }
                if let image = context.makeImage() { images.append(image) }
            }
        }
        return images
    }()

    /// Petals come in four colours and three shapes: one shared sprite per
    /// pair, so a layer only ever points at an existing bitmap.
    static let petalVariants = 12
    /// A cut tuft throws green, not blossom: three more sprites, past the
    /// petals' own range.
    static let clippingVariants = 3
    private static let petalImages: [CGImage] = {
        let side: CGFloat = 32
        let colours = WeatherView.petalColours
        var images: [CGImage] = []
        for colour in colours {
            for shape in 0..<3 {
                guard let context = CGContext(data: nil, width: Int(side), height: Int(side),
                                              bitsPerComponent: 8, bytesPerRow: 0,
                                              space: CGColorSpaceCreateDeviceRGB(),
                                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
                else { continue }
                context.setFillColor(CGColor(red: colour.0, green: colour.1,
                                             blue: colour.2, alpha: 1))
                let box = CGRect(x: 0, y: 0, width: side, height: side)
                switch shape {
                case 0:   // a wide petal
                    context.fillEllipse(in: box.insetBy(dx: 1, dy: 8))
                case 1:   // a slim petal
                    context.fillEllipse(in: box.insetBy(dx: 9, dy: 1))
                default:  // a teardrop: a round head and a pointed tail
                    context.fillEllipse(in: CGRect(x: 2, y: 10, width: 22, height: 20))
                    context.move(to: CGPoint(x: 20, y: 16))
                    context.addLine(to: CGPoint(x: 31, y: 2))
                    context.addLine(to: CGPoint(x: 13, y: 6))
                    context.closePath()
                    context.fillPath()
                }
                if let image = context.makeImage() { images.append(image) }
            }
        }
        // The clippings a cut tuft throws: young, lawn and deep green.
        let greens: [(CGFloat, CGFloat, CGFloat)] = [
            (0.58, 0.82, 0.36), (0.35, 0.64, 0.30), (0.24, 0.48, 0.26),
        ]
        for colour in greens {
            guard let context = CGContext(data: nil, width: Int(side), height: Int(side),
                                          bitsPerComponent: 8, bytesPerRow: 0,
                                          space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            else { continue }
            context.setFillColor(CGColor(red: colour.0, green: colour.1,
                                         blue: colour.2, alpha: 1))
            context.fillEllipse(in: CGRect(x: 8, y: 6, width: 16, height: 20))
            if let image = context.makeImage() { images.append(image) }
        }
        return images
    }()

    /// Colours of the bed: three greens for the grass, four blooms above it.
    /// One shape layer per colour, since a layer holds a single fill.
    private static let grassColours: [CGColor] = [
        CGColor(red: 0.55, green: 0.78, blue: 0.35, alpha: 0.9),   // young green
        CGColor(red: 0.33, green: 0.62, blue: 0.30, alpha: 0.9),   // lawn
        CGColor(red: 0.20, green: 0.45, blue: 0.24, alpha: 0.9),   // deep shade
        CGColor(red: 0.62, green: 0.72, blue: 0.40, alpha: 0.9),   // sun-bleached
    ]
    /// The four petal colours, in the order a petal's variant reads them.
    private static let petalColours: [(CGFloat, CGFloat, CGFloat)] = [
        (0.98, 0.74, 0.82),   // blossom pink
        (0.94, 0.52, 0.66),   // rose
        (0.99, 0.96, 0.94),   // white
        (0.99, 0.89, 0.60),   // pale butter
    ]

    /// The same four colours as the petals, in the same order: a flower is
    /// planted by a petal and takes its colour, so the two lists must agree.
    private static let bloomColours: [CGColor] = {
        let colours: [(CGFloat, CGFloat, CGFloat)] = [
            (0.98, 0.74, 0.82),   // blossom pink
            (0.94, 0.52, 0.66),   // rose
            (0.99, 0.96, 0.94),   // white
            (0.99, 0.89, 0.60),   // pale butter
        ]
        return colours.map { CGColor(red: $0.0, green: $0.1, blue: $0.2, alpha: 0.95) }
    }()

    /// Which petal sprite each particle layer currently holds, so a swap only
    /// happens when the variant really changes.
    private var spriteVariants: [Int] = []
    private let bankLayer = CAShapeLayer()
    /// One bank layer per roof that holds snow, keyed by window: the layers
    /// come and go with the piles.
    private var roofLayers: [CGWindowID: CAShapeLayer] = [:]
    /// The snow bank is snow white. The leaf bed has no base of its own: the
    /// leaves drawn over it are the bed.
    private static let snowBed = CGColor(red: 0.988, green: 0.992, blue: 1, alpha: 0.95)
    /// The colours the leaves come in, gold to red through the oranges: the
    /// falling sprites draw with it, and the bed takes the colour of the leaf
    /// that landed. `WeatherField.leafColours` counts the same palette.
    static let leafColours: [(CGFloat, CGFloat, CGFloat)] = [
        (0.94, 0.76, 0.18),   // gold
        (0.93, 0.60, 0.12),   // amber
        (0.88, 0.42, 0.10),   // orange
        (0.76, 0.26, 0.10),   // burnt orange
        (0.66, 0.13, 0.11),   // red
    ]
    private static let leafBands: [CGColor] = leafColours.map {
        CGColor(red: $0.0, green: $0.1, blue: $0.2, alpha: 0.95)
    }
    /// One layer per colour of leaf, painted over the base.
    private var leafBandLayers: [CAShapeLayer] = []
    /// The bed the petals grow: grass blades in three greens, and a flower on
    /// some of them in four colours.
    private var growthLayers: [CAShapeLayer] = []
    private var bloomLayers: [CAShapeLayer] = []
    /// The stems: thin, green, and drawn before the grass so the blades pass
    /// in front of them.
    private let stemLayer = CAShapeLayer()
    /// The summer beach, which has its own layers and draws itself.
    private let beachLayers = BeachLayers()
    /// The graves, the bats and what a touch leaves behind.
    private let halloweenLayers = HalloweenLayers()
    /// Santa's sleigh, while it crosses the snow.
    private let sleighLayers = SleighLayers()
    private var particleLayers: [CALayer] = []
    private var rippleLayers: [CALayer] = []
    private var sinceBankUpdate: CGFloat = 1
    /// Seconds between two flushes of the snow counters to the store: the
    /// field counts every frame, the store is written far less often.
    private static let statsFlushInterval: CGFloat = 2
    private var sinceStatsFlush: CGFloat = 0

    init(frame: CGRect, intensity: EffectStep, weather: Weather = .snow,
         bedHeight: CGFloat = WeatherField.deepestDrift) {
        self.intensity = intensity
        self.weather = weather
        self.bedHeight = bedHeight
        self.field = WeatherField(weather: weather, bedHeight: bedHeight)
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
        // The bands of the leaf bed, over the base.
        for colour in Self.leafBands {
            let band = CAShapeLayer()
            band.fillColor = colour
            band.strokeColor = nil
            band.frame = bounds
            layer?.addSublayer(band)
            leafBandLayers.append(band)
        }
        stemLayer.fillColor = nil
        stemLayer.strokeColor = CGColor(red: 0.45, green: 0.72, blue: 0.34, alpha: 0.95)
        stemLayer.lineWidth = 1
        stemLayer.lineCap = .round
        stemLayer.frame = bounds
        layer?.addSublayer(stemLayer)
        let grass = Self.grassColours.map(Self.grassLayer)
        let blooms = Self.bloomColours.map(Self.bloomLayer)
        growthLayers = grass
        bloomLayers = blooms
        for shape in grass + blooms {
            shape.frame = bounds
            layer?.addSublayer(shape)
        }
        beachLayers.attach(to: layer, frame: bounds)
        halloweenLayers.attach(to: layer, frame: bounds)
        sleighLayers.attach(to: layer, frame: bounds)
    }

    /// One colour of grass: stroked, so a blade reads as a line rather than
    /// as a block.
    private static func grassLayer(_ colour: CGColor) -> CAShapeLayer {
        let shape = CAShapeLayer()
        shape.fillColor = colour
        shape.strokeColor = colour
        shape.lineWidth = 1.2
        shape.lineCap = .round
        return shape
    }

    /// One colour of flower: filled, since a head is a small shape.
    private static func bloomLayer(_ colour: CGColor) -> CAShapeLayer {
        let shape = CAShapeLayer()
        shape.fillColor = colour
        shape.strokeColor = nil
        return shape
    }

    required init?(coder: NSCoder) { return nil }

    /// A panel that closes takes its uncounted snow with it: persist what
    /// the field accumulated since the last flush.
    deinit { flushStats() }

    /// Writes what the field counted since the last flush to the store.
    private func flushStats() {
        SnowStatsStore.shared.add(field.collectStats(), scale: statsScale)
    }

    override var isFlipped: Bool { true }
    override var isOpaque: Bool { return false }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        bankLayer.frame = bounds
        roofLayers.values.forEach { $0.frame = bounds }
        leafBandLayers.forEach { $0.frame = bounds }
        stemLayer.frame = bounds
        growthLayers.forEach { $0.frame = bounds }
        bloomLayers.forEach { $0.frame = bounds }
        beachLayers.resize(to: bounds)
        halloweenLayers.resize(to: bounds)
        sleighLayers.resize(to: bounds)
        CATransaction.commit()
    }

    /// Number of sprite layers currently attached, for the tests.
    var flakeLayerCount: Int { particleLayers.count }

    /// Throws the particles away and starts the new weather on a clean field.
    private func reset() {
        flushStats()
        field = WeatherField(weather: weather, bedHeight: bedHeight)
        for sprite in particleLayers { sprite.removeFromSuperlayer() }
        particleLayers.removeAll()
        spriteVariants.removeAll()
        for ripple in rippleLayers { ripple.removeFromSuperlayer() }
        rippleLayers.removeAll()
        for layer in roofLayers.values { layer.removeFromSuperlayer() }
        roofLayers.removeAll()
        beachLayers.invalidate()
        sleighLayers.clear()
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
                      obstacles: obstacles, pointerObstacles: pointerObstacles,
                      roofs: roofs, using: &random)
        sinceStatsFlush += elapsed
        if sinceStatsFlush >= Self.statsFlushInterval {
            sinceStatsFlush = 0
            flushStats()
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        syncParticleLayers()
        if weather == .rain || weather == .leaves { syncRippleLayers() }
        sinceBankUpdate += elapsed
        // The bank moves a fraction of a point per second: redrawing it at
        // the frame rate would be wasted work, except while it sinks away or
        // the sleigh ploughs it. A roof that just gave its snow back redraws
        // at once, before the pile looks like it followed its window. Rain
        // leaves nothing on the ground, so it never redraws it.
        if weather.settles, sinceBankUpdate >= 0.25 || field.isCollapsing
            || field.isSleighOut || field.roofsChanged {
            sinceBankUpdate = 0
            updateBank()
        }
        // The beach redraws what changed, and the crabs on every frame.
        if weather == .beach { beachLayers.draw(field.beach, in: bounds.size) }
        if weather == .halloween { halloweenLayers.draw(field.halloween, in: bounds.size) }
        if weather == .snow { sleighLayers.draw(field.sleigh, in: bounds.size) }
        CATransaction.commit()
    }

    /// The desktop changed: the bank leaves the ground at once, so the next
    /// space never shows snow it did not earn, and the snow still in the air
    /// is shaken like a snow globe. On the beach, a wave comes in from one
    /// edge and takes with it everything it passes. When enabled, Santa's
    /// sleigh clears the snow bank as it crosses.
    func spaceChanged() {
        switch weather {
        case .halloween:
            // Nothing of the old desktop follows the cat onto the new one.
            field.clearHalloween()
            halloweenLayers.clear()
        case .snow where sleighOnSpaceChange:
            field.sendSleigh(in: bounds.size, using: &random)
        case .snow:
            sinkSnowBank()
        case .beach:
            field.wash(in: bounds.size, using: &random)
        case .leaves:
            field.dropBank()
            sinceBankUpdate = 1
        case .none, .rain, .petals:
            break
        }
    }

    private func sinkSnowBank() {
        field.dropBank()
        field.shake(using: &random)
        // The bank sinks over a third of a second. Let the next frame draw it.
        sinceBankUpdate = 1
    }

    /// The sprites the weather's particles choose from, when they choose.
    private var variantImages: [CGImage] {
        switch weather {
        case .petals: return Self.petalImages
        case .leaves: return Self.leafImages
        case .beach: return BeachLayers.grainImages
        case .none, .snow, .rain, .halloween: return []
        }
    }

    private func syncParticleLayers() {
        let particles = field.particles
        let images = variantImages
        while particleLayers.count < particles.count {
            let sprite = CALayer()
            sprite.contents = Self.particleImage
            sprite.magnificationFilter = .linear
            sprite.minificationFilter = .linear
            // Without these, every frame resolves an implicit animation for
            // each property of each particle, which is the bulk of the cost.
            sprite.actions = ["position": NSNull(), "bounds": NSNull(),
                              "opacity": NSNull(), "contents": NSNull(),
                              "hidden": NSNull(), "transform": NSNull()]
            layer?.addSublayer(sprite)
            particleLayers.append(sprite)
            spriteVariants.append(images.isEmpty ? 0 : -1)
        }
        for (index, sprite) in particleLayers.enumerated() {
            guard index < particles.count else {
                if !sprite.isHidden { sprite.isHidden = true }
                continue
            }
            let particle = particles[index]
            if sprite.isHidden { sprite.isHidden = false }
            // The streak trails the simulated tip, even when the wind tilts it.
            if particle.kind == .drop {
                if spriteVariants[index] != -2 {
                    spriteVariants[index] = -2
                    sprite.contents = Self.streakImage
                }
                let vertical = max(1, particle.velocityY)
                let speed = hypot(particle.velocityX, vertical)
                let dx = particle.velocityX / speed
                let dy = vertical / speed
                let length = min(18, max(6, (speed * 0.064).rounded() / 2))
                let streak = CGSize(width: max(0.8, particle.radius * 0.9), height: length)
                if sprite.bounds.size != streak {
                    sprite.bounds = CGRect(origin: .zero, size: streak)
                }
                sprite.position = CGPoint(x: particle.x - dx * length / 2,
                                          y: particle.y - dy * length / 2)
                sprite.setAffineTransform(CGAffineTransform(a: dy, b: -dx, c: dx, d: dy, tx: 0, ty: 0))
                let dropAlpha = Float(particle.alpha)
                if sprite.opacity != dropAlpha { sprite.opacity = dropAlpha }
                continue
            }
            // A petal picks its own shape and colour, a grain its tone of
            // sand; the sprite under the layer only changes when its variant
            // does.
            // A droplet thrown up by a splash is water, not a leaf: it keeps
            // the plain disc even when it reuses a streak's layer.
            if particle.water {
                if spriteVariants[index] != -3 {
                    spriteVariants[index] = -3
                    sprite.contents = Self.particleImage
                    sprite.transform = CATransform3DIdentity
                }
            } else if !images.isEmpty {
                let variant = abs(particle.variant) % images.count
                if spriteVariants[index] != variant {
                    spriteVariants[index] = variant
                    sprite.contents = images[variant]
                }
            }
            let size = CGSize(width: particle.radius * 2, height: particle.radius * 2)
            if sprite.bounds.size != size {
                sprite.bounds = CGRect(origin: .zero, size: size)
            }
            sprite.position = CGPoint(x: particle.x, y: particle.y)
            // A petal and a leaf turn and tumble on their own; snow and rain
            // do not.
            if !particle.water, weather == .petals || weather == .leaves {
                let edge = max(0.25, abs(cos(particle.tumble)))
                sprite.transform = CATransform3DConcat(
                    CATransform3DMakeRotation(particle.spin, 0, 0, 1),
                    CATransform3DMakeScale(edge, 1, 1))
            }
            let alpha = Float(particle.alpha)
            if sprite.opacity != alpha { sprite.opacity = alpha }
        }
    }

    private func syncRippleLayers() {
        let ripples = field.rainRipples
        while rippleLayers.count < ripples.count {
            let ripple = CALayer()
            ripple.contents = Self.rippleImage
            layer?.insertSublayer(ripple, above: bankLayer)
            rippleLayers.append(ripple)
        }
        for (index, layer) in rippleLayers.enumerated() {
            guard index < ripples.count else {
                if !layer.isHidden { layer.isHidden = true }
                continue
            }
            let ripple = ripples[index]
            let progress = ripple.age / WeatherField.RainRipple.lifetime
            let spread = 1 - (1 - progress) * (1 - progress)
            if layer.isHidden { layer.isHidden = false }
            layer.position = ripple.center
            layer.bounds = CGRect(x: 0, y: 0, width: 5 + 18 * spread, height: 1.5 + 3.5 * spread)
            layer.opacity = Float(0.72 * (1 - progress) * (1 - progress))
        }
    }

    /// One leaf of the bed, drawn with the two shapes the fall uses: a broad
    /// leaf pointed at one end, and a slim one on its stalk. The drawing is
    /// made on the sprites' own 32-point grid, then scaled to the leaf and
    /// turned a little so a heap of them never lines up.
    static func leafBlade(in rect: CGRect, shape: Int, tilt: CGFloat) -> CGPath {
        let grid: CGFloat = 32
        let leaf = CGMutablePath()
        switch shape {
        case 0:   // a broad leaf, pointed at one end
            leaf.addEllipse(in: CGRect(x: 4, y: 9, width: 20, height: 14))
            leaf.move(to: CGPoint(x: 14, y: 22))
            leaf.addLine(to: CGPoint(x: 30, y: 8))
            leaf.addLine(to: CGPoint(x: 16, y: 9))
            leaf.closeSubpath()
        default:  // a slim leaf, on its stalk
            leaf.addEllipse(in: CGRect(x: 11, y: 4, width: 10, height: 24))
            leaf.addRect(CGRect(x: 14, y: 22, width: 3, height: 8))
        }
        let place = CGAffineTransform(translationX: rect.minX, y: rect.minY)
            .scaledBy(x: rect.width / grid, y: rect.height / grid)
        guard tilt != 0 else {
            let placed = CGMutablePath()
            placed.addPath(leaf, transform: place)
            return placed
        }
        let centre = CGPoint(x: rect.midX, y: rect.midY)
        let spin = CGAffineTransform(translationX: centre.x, y: centre.y)
            .rotated(by: tilt)
            .translatedBy(x: -centre.x, y: -centre.y)
        let turned = CGMutablePath()
        turned.addPath(leaf, transform: place.concatenating(spin))
        return turned
    }

    /// The bank along the bottom edge: a filled silhouette of the height
    /// field, restricted to the columns that hold snow. A path across the
    /// whole width would draw a hairline over the entire screen as soon as
    /// one particle lands.
    private func updateBank() {
        // A bed of leaves lies in soft mounds, not in the columns it was built
        // from: its crest takes three rounds of the average, the snow one.
        let heights = smoothedDrift(passes: weather == .leaves ? 3 : 1)
        let column = WeatherField.columnWidth
        let bottom = bounds.height
        if weather != .beach { beachLayers.clear() }
        if weather != .halloween { halloweenLayers.clear() }
        if weather != .snow { sleighLayers.clear() }
        // Only the snow settles on the roofs: every other weather takes the
        // layers down, whatever they held before the season turned.
        if weather == .snow {
            updateRoofBanks()
        } else {
            for shape in roofLayers.values { shape.removeFromSuperlayer() }
            roofLayers.removeAll()
            field.roofsRedrawn()
        }
        switch weather {
        case .halloween:
            stemLayer.path = nil
            growthLayers.forEach { $0.path = nil }
            bloomLayers.forEach { $0.path = nil }
            leafBandLayers.forEach { $0.path = nil }
            bankLayer.path = nil
        case .snow:
            stemLayer.path = nil
            growthLayers.forEach { $0.path = nil }
            bloomLayers.forEach { $0.path = nil }
            leafBandLayers.forEach { $0.path = nil }
            bankLayer.fillColor = Self.snowBed
            bankLayer.path = Self.bankPath(heights: heights, columnWidth: column,
                                           bottom: bottom)
        case .leaves:
            stemLayer.path = nil
            growthLayers.forEach { $0.path = nil }
            bloomLayers.forEach { $0.path = nil }
            // No bed underneath: the leaves are the bed, and they are cut by
            // the smooth heaped profile the snow uses so the heap keeps one
            // crest instead of a row of spikes.
            bankLayer.path = nil
            let rows = field.rows
            for (index, shape) in leafBandLayers.enumerated() {
                let path = CGMutablePath()
                for (slot, columnRows) in rows.enumerated() {
                    let x = CGFloat(slot) * column
                    let crest = bottom - (slot < heights.count ? heights[slot] : 0)
                    var y = bottom
                    for (depth, row) in columnRows.enumerated() {
                        let top = y - row.height
                        if y <= crest { break }
                        if row.height > 0, row.tint == index {
                            // Three leaves for the one that fell, all in the
                            // colour it fell in, about the size of a leaf in the
                            // air: they spill over the column and over each
                            // other, the way a heap lies, and what is under
                            // them still shows.
                            let visible = max(top, crest)
                            let centre = (visible + y) / 2
                            let size = CGSize(width: (column + 3.2) * 1.5,
                                              height: (y - visible + 1.6) * 1.5)
                            for blade in 0..<3 {
                                let spread = CGFloat((slot &* 13 &+ depth &* 7
                                                      &+ blade &* 5) % 7) * 0.4 - 1.2
                                let frame = CGRect(
                                    x: x + column / 2 - size.width / 2
                                        + CGFloat(blade - 1) * 3.6 + spread,
                                    y: centre - size.height / 2
                                        + CGFloat(blade % 3 - 1) * 0.8 + spread * 0.5,
                                    width: size.width, height: size.height)
                                let tilt = CGFloat((slot &* 7 &+ depth &* 5
                                                    &+ blade &* 3) % 9 - 4) * 0.1
                                path.addPath(Self.leafBlade(in: frame,
                                                            shape: (row.shape + blade) % 2,
                                                            tilt: tilt))
                            }
                        }
                        y = top
                    }
                }
                shape.path = path
            }
        case .petals:
            bankLayer.path = nil
            leafBandLayers.forEach { $0.path = nil }
            let tall = field.grass
            for (index, shape) in growthLayers.enumerated() {
                shape.path = Self.grassPath(height: tall, width: bounds.width,
                                            bottom: bottom, step: growthLayers.count,
                                            offset: index,
                                            left: { field.grassLeft(at: $0) })
            }
            // A flower rides on the grass around it: over a mown patch it
            // shrinks with the lawn, and comes back at the same pace.
            let bed = field
            let left: (CGFloat) -> CGFloat = { bed.grassLeft(at: $0) }
            stemLayer.path = Self.stemPath(blooms: field.blooms, tall: tall,
                                           bottom: bottom, left: left)
            for (index, shape) in bloomLayers.enumerated() {
                shape.path = Self.flowerPath(blooms: field.blooms, tall: tall,
                                             bottom: bottom, colour: index,
                                             of: bloomLayers.count, left: left)
            }
        case .beach:
            bankLayer.path = nil
            leafBandLayers.forEach { $0.path = nil }
            stemLayer.path = nil
            growthLayers.forEach { $0.path = nil }
            bloomLayers.forEach { $0.path = nil }
            beachLayers.draw(field.beach, in: bounds.size)
        case .none, .rain:
            bankLayer.path = nil
            stemLayer.path = nil
            growthLayers.forEach { $0.path = nil }
            bloomLayers.forEach { $0.path = nil }
        }
    }

    /// One tuft of grass: where it stands, how tall, and its slot index, which
    /// decides whether it flowers.
    struct Tuft {
        let x: CGFloat
        let height: CGFloat
        let slot: Int
    }

    /// Columns of one tuft.
    static let tuftColumns = 4

    /// True for the slots that carry flowers. A hash scatters them, so the
    /// groves land at uneven intervals instead of every third tuft.
    static func isGrove(_ slot: Int) -> Bool {
        abs(Self.mix(slot)) % 100 < 12
    }

    /// Spreads the slots: a plain modulo repeated the groves at a readable
    /// pitch, which is exactly what a lawn must not do.
    static func mix(_ value: Int) -> Int {
        var x = value &* 2_654_435_761
        x ^= x >> 15
        x = x &* 2_246_822_519
        x ^= x >> 13
        return x
    }

    /// The bed, slot by slot: a tuft wherever the petals have grown, and bare
    /// screen between them. The snow's continuous bank is exactly what this
    /// must not look like.
    static func tufts(heights: [CGFloat], columnWidth: CGFloat) -> [Tuft] {
        var tufts: [Tuft] = []
        var index = 0
        while index < heights.count {
            let end = min(index + tuftColumns, heights.count)
            let tallest = heights[index..<end].max() ?? 0
            if tallest > 0.8 {
                let slot = index / tuftColumns
                // Each tuft leans off the slot's middle, so the bed never
                // lines up into a row.
                let drift = CGFloat(slot % 3) * columnWidth / 3
                let x = (CGFloat(index) + CGFloat(tuftColumns) / 2) * columnWidth + drift
                tufts.append(Tuft(x: x, height: tallest, slot: slot))
            }
            index += tuftColumns
        }
        return tufts
    }

    /// The grass runs the whole width at the height it has grown to on its
    /// own: one thin blade every two points, each with its own lean and reach.
    static func grassPath(height: CGFloat, width: CGFloat, bottom: CGFloat,
                          step: Int = 1, offset: Int = 0,
                          left: (CGFloat) -> CGFloat = { _ in 1 }) -> CGPath {
        let path = CGMutablePath()
        guard height > 0.5, width > 0 else { return path }
        let spacing: CGFloat = 1
        for (index, _) in stride(from: 0, to: width, by: spacing).enumerated()
        where index % max(1, step) == offset {
            let seed = abs(Self.mix(index)) & 0xFFFF
            let x = CGFloat(index) * spacing
            let reach = height * (0.55 + CGFloat(seed % 9) / 12) * left(x)
            let lean = CGFloat((seed / 9) % 19) / 3 - 3
            path.move(to: CGPoint(x: x, y: bottom))
            path.addLine(to: CGPoint(x: x + lean, y: bottom - reach))
        }
        return path
    }

    /// The flowers the petals planted: one head where each petal landed, in
    /// the colour of that petal, on a stem that reaches the ground.
    static func flowerPath(blooms: [WeatherField.Bloom], tall: CGFloat, bottom: CGFloat,
                           colour: Int, of count: Int,
                           left: (CGFloat) -> CGFloat = { _ in 1 }) -> CGPath {
        let path = CGMutablePath()
        let palette = max(1, count)
        for bloom in blooms where (bloom.variant / 3) % palette == colour {
            let shape = bloom.variant % 4
            let kept = left(bloom.x)
            let grown = min(1, bloom.age / 1.2)
            let size = (4 + 4 * grown) * max(0.45, kept)
            // Where the head meets its stem: the stem stops there, and the
            // head is centred half its size above.
            let head = bottom - Self.stemHeight(bloom: bloom, tall: tall) * kept
            let y = head - size / 2
            path.addPath(Self.flower(shape: shape, at: CGPoint(x: bloom.x, y: y), size: size))
        }
        return path
    }

    /// How tall a flower stands: anywhere in the grass's own range, and no
    /// two of them at the same height.
    static func stemHeight(bloom: WeatherField.Bloom, tall: CGFloat) -> CGFloat {
        // Above the grass on purpose: a flower grows on a stem, and a head
        // buried in the lawn has none. Every flower keeps its own height.
        // From just inside the grass to half again its height, so the lawn
        // has low blooms and tall ones.
        let lift = 0.90 + CGFloat(abs(Self.mix(bloom.variant &+ Int(bloom.x))) % 71) / 100
        return tall * lift
    }

    /// The stems: one thin line per flower, from the ground up to its head,
    /// on the same height the head is drawn at.
    static func stemPath(blooms: [WeatherField.Bloom], tall: CGFloat, bottom: CGFloat,
                         left: (CGFloat) -> CGFloat = { _ in 1 }) -> CGPath {
        let path = CGMutablePath()
        for bloom in blooms {
            let height = Self.stemHeight(bloom: bloom, tall: tall) * left(bloom.x)
            guard height > 0.5 else { continue }
            path.move(to: CGPoint(x: bloom.x, y: bottom))
            path.addLine(to: CGPoint(x: bloom.x, y: bottom - height))
        }
        return path
    }

    /// One flower head: a buttercup, four petals, a star, or a tulip cup.
    static func flower(shape: Int, at point: CGPoint, size: CGFloat) -> CGPath {
        let path = CGMutablePath()
        let radius = size / 2
        switch shape % 4 {
        case 0:
            path.addEllipse(in: CGRect(x: point.x - radius, y: point.y - radius,
                                       width: size, height: size))
        case 1:
            for step in 0..<4 {
                let angle = CGFloat(step) * .pi / 2 + .pi / 4
                let centre = CGPoint(x: point.x + cos(angle) * radius * 0.62,
                                     y: point.y + sin(angle) * radius * 0.62)
                let petal = radius * 0.52
                path.addEllipse(in: CGRect(x: centre.x - petal, y: centre.y - petal,
                                           width: petal * 2, height: petal * 2))
            }
        case 2:
            for step in 0..<10 {
                let angle = CGFloat(step) * .pi / 5 - .pi / 2
                let reach = step % 2 == 0 ? radius : radius * 0.44
                let tip = CGPoint(x: point.x + cos(angle) * reach,
                                  y: point.y + sin(angle) * reach)
                if step == 0 { path.move(to: tip) } else { path.addLine(to: tip) }
            }
            path.closeSubpath()
        default:
            path.move(to: CGPoint(x: point.x - radius, y: point.y - radius))
            path.addLine(to: CGPoint(x: point.x + radius, y: point.y - radius))
            path.addLine(to: CGPoint(x: point.x + radius * 0.55, y: point.y + radius))
            path.addLine(to: CGPoint(x: point.x - radius * 0.55, y: point.y + radius))
            path.closeSubpath()
        }
        return path
    }

    /// The banks along the roofs, one layer per window that holds snow: the
    /// layers follow the piles, and a roof that dropped its snow loses its
    /// layer at once.
    private func updateRoofBanks() {
        let snowy = field.roofSnow
        for (id, layer) in roofLayers where snowy[id] == nil {
            layer.removeFromSuperlayer()
            roofLayers.removeValue(forKey: id)
        }
        for (id, snow) in snowy {
            guard let heights = smoothedHeights(snow.drift),
                  let path = Self.roofBankPath(heights: heights,
                                               columnWidth: WeatherField.columnWidth,
                                               x: snow.x, y: snow.y, width: snow.width)
            else {
                roofLayers[id]?.path = nil
                continue
            }
            let shape: CAShapeLayer
            if let existing = roofLayers[id] {
                shape = existing
            } else {
                shape = CAShapeLayer()
                shape.strokeColor = nil
                shape.frame = bounds
                layer?.addSublayer(shape)
                roofLayers[id] = shape
            }
            shape.fillColor = Self.snowBed
            shape.path = path
        }
        field.roofsRedrawn()
    }

    /// The snow thins along the last few columns and meets the roof
    /// tangentially at both ends of its flat ledge.
    static func roofBankPath(heights: [CGFloat], columnWidth: CGFloat,
                             x: CGFloat, y: CGFloat, width: CGFloat) -> CGPath? {
        guard columnWidth > 0, width > 0, heights.count > 1,
              heights.contains(where: { $0 > 0.6 })
        else { return nil }
        let path = CGMutablePath()
        var previous = CGPoint(x: x, y: y)
        path.move(to: previous)

        func addCrestPoint(_ point: CGPoint) {
            let handle = (point.x - previous.x) / 3
            path.addCurve(to: point,
                          control1: CGPoint(x: previous.x + handle, y: previous.y),
                          control2: CGPoint(x: point.x - handle, y: point.y))
            previous = point
        }

        let taperWidth = min(36, width / 3)
        for (index, height) in heights.enumerated() {
            let left = CGFloat(index) * columnWidth
            guard left < width else { break }
            // The last column can be narrower than the others.
            let center = (left + min(left + columnWidth, width)) / 2
            let fraction = min(1, min(center, width - center) / taperWidth)
            let taper = fraction * fraction * (3 - 2 * fraction)
            addCrestPoint(CGPoint(x: x + center, y: y - height * taper))
        }
        addCrestPoint(CGPoint(x: x + width, y: y))
        path.closeSubpath()
        return path
    }

    /// Neighbouring columns averaged, so the crest curves instead of
    /// stepping one column at a time.
    private func smoothedHeights(_ raw: [CGFloat]) -> [CGFloat]? {
        guard raw.count > 2 else { return nil }
        var smoothed = raw
        for index in 1..<(raw.count - 1) {
            smoothed[index] = (raw[index - 1] + 2 * raw[index] + raw[index + 1]) / 4
        }
        return smoothed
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
    private func smoothedDrift(passes: Int = 1) -> [CGFloat] {
        var smoothed = field.drift
        guard smoothed.count > 2 else { return smoothed }
        for _ in 0..<passes {
            let raw = smoothed
            for index in 1..<(raw.count - 1) {
                smoothed[index] = (raw[index - 1] + 2 * raw[index] + raw[index + 1]) / 4
            }
        }
        return smoothed
    }
}

import AppKit
import Combine

enum DesktopPetScreenMode: String, CaseIterable {
    case primary
    case builtIn = "built-in"
    case all

    var label: String {
        switch self {
        case .primary: return L10n.t("desktopPet.screen.primary")
        case .builtIn: return L10n.t("desktopPet.screen.builtIn")
        case .all: return L10n.t("desktopPet.screen.all")
        }
    }

    /// Reads the stored choice. The picker wrote `both` before the option
    /// grew to every display: it keeps its multi-screen meaning.
    static func stored(_ raw: String?) -> DesktopPetScreenMode {
        guard let raw, !raw.isEmpty else { return .primary }
        return Self(rawValue: raw) ?? (raw == "both" ? .all : .primary)
    }

    func displays(from available: [DesktopPetDisplay],
                  primaryID: CGDirectDisplayID) -> [DesktopPetDisplay] {
        guard let primary = available.first(where: { $0.id == primaryID }) ?? available.first else {
            return []
        }
        let builtIn = available.first(where: \.isBuiltIn) ?? primary
        switch self {
        case .primary: return [primary]
        case .builtIn: return [builtIn]
        case .all: return available
        }
    }
}

/// Snapshot screen geometry so each companion keeps its own coordinate space.
struct DesktopPetDisplay {
    let id: CGDirectDisplayID
    let isBuiltIn: Bool
    /// Physical screen frame: the cat walks along its bottom edge, so its
    /// position is identical on every screen regardless of Dock or DPI.
    let frame: CGRect
    /// Visible frame (excludes menu bar and Dock): used for the speech bubble.
    let visibleFrame: CGRect
    let backingScaleFactor: CGFloat

    /// The strip along the physical bottom edge the cat walks on. Uses the
    /// physical frame, not the visible one, so the cat sits at the same
    /// edge on every screen regardless of Dock or DPI.
    var walkArea: CGRect { frame.insetBy(dx: 8, dy: 0) }

    static var available: [Self] {
        NSScreen.screens.compactMap { screen in
            guard let number = screen.deviceDescription[
                NSDeviceDescriptionKey("NSScreenNumber")
            ] as? NSNumber else { return nil }
            let id = number.uint32Value
            return Self(id: id, isBuiltIn: CGDisplayIsBuiltin(id) != 0,
                        frame: screen.frame,
                        visibleFrame: screen.visibleFrame,
                        backingScaleFactor: screen.backingScaleFactor)
        }
    }
}

enum DesktopPetSize: String, CaseIterable {
    case small = "S"
    case medium = "M"
    case large = "L"

    var width: CGFloat {
        switch self {
        case .small: return 140
        case .medium: return 200
        case .large: return 280
        }
    }

    var label: String {
        switch self {
        case .small: return L10n.t("desktopPet.size.small")
        case .medium: return L10n.t("desktopPet.size.medium")
        case .large: return L10n.t("desktopPet.size.large")
        }
    }

    /// Height follows the pet's proportions, with the extra headroom the
    /// decoration needs when it is on.
    func dimensions(for pet: BarPet, decoration: PetDecoration = .none) -> CGSize {
        let window = pet.window(for: decoration)
        return CGSize(width: width, height: width * window.height / window.width)
    }

    /// Keep the coarser grid of the two cats at the selected size.
    func valentineDimensions(for primary: BarPet, decoration: PetDecoration, guest: BarPet,
                             scale: CGFloat) -> (primary: CGSize, guest: CGSize) {
        let primarySize = dimensions(for: primary, decoration: decoration)
        let guestSize = dimensions(for: guest)
        let primaryWindow = primary.window(for: decoration)
        let guestWindow = guest.window(for: .none)
        let primaryCell = primary.dotMetrics(size: primarySize, scale: scale, window: primaryWindow).cell
        let guestCell = guest.dotMetrics(size: guestSize, scale: scale, window: guestWindow).cell
        let cell = max(primaryCell, guestCell)

        func fit(_ window: CGRect) -> CGSize {
            CGSize(width: (window.width * cell * scale).rounded(.up) / scale,
                   height: (window.height * cell * scale).rounded(.up) / scale)
        }

        return (primaryCell == cell ? primarySize : fit(primaryWindow),
                guestCell == cell ? guestSize : fit(guestWindow))
    }
}

/// What the cat does when the last session ends.
enum DesktopPetSleepMode: String, CaseIterable {
    /// Walk to a screen edge, then sleep (default).
    case edge
    /// Sleep immediately, where the cat stands.
    case immediate

    var label: String {
        switch self {
        case .edge: return L10n.t("desktopPet.sleepMode.edge")
        case .immediate: return L10n.t("desktopPet.sleepMode.immediate")
        }
    }
}

/// Movement uses a monotonic clock, independently of drawing and mouse events.
struct DesktopPetMotion {
    /// Default walking speed, in points per second.
    static let walkingSpeed: CGFloat = 42
    static let hopDuration: TimeInterval = 0.3
    private static let gravity: CGFloat = 2_400

    /// Current walking speed, in points per second; set from the user
    /// setting before each advance.
    var speed: CGFloat = Self.walkingSpeed

    private struct Hop {
        var startedAt: TimeInterval
        let startX: CGFloat
        let endX: CGFloat
        let height: CGFloat
    }

    private enum Pickup {
        case held(offset: CGPoint)
        case falling(from: CGFloat, since: TimeInterval)
    }

    private(set) var x: CGFloat = 0
    private(set) var direction: CGFloat = 1
    private(set) var verticalOffset: CGFloat = 0
    private(set) var isResting = true
    private var hop: Hop?
    private var pickup: Pickup?
    private var wasHovered = false
    private var wasAutonomous = false
    private var seekNearestEdge = false

    var isHopping: Bool { hop != nil }
    var isHeld: Bool {
        if case .held = pickup { return true }
        return false
    }
    var isFalling: Bool {
        if case .falling = pickup { return true }
        return false
    }

    mutating func place(at x: CGFloat, direction: CGFloat = 1) {
        self.x = x
        self.direction = direction
        hop = nil
        pickup = nil
        verticalOffset = 0
        isResting = true
        wasHovered = false
        wasAutonomous = false
        seekNearestEdge = false
    }

    mutating func translate(by offset: CGFloat) {
        x += offset
        if let hop {
            self.hop = Hop(startedAt: hop.startedAt, startX: hop.startX + offset,
                           endX: hop.endX + offset, height: hop.height)
        }
    }

    mutating func face(_ direction: CGFloat, hovered: Bool) {
        self.direction = direction
        wasHovered = hovered
    }

    mutating func grab(at pointer: CGPoint, origin: CGPoint, ground: CGFloat) {
        pickup = .held(offset: CGPoint(x: pointer.x - origin.x, y: pointer.y - origin.y))
        x = origin.x
        verticalOffset = max(0, origin.y - ground)
        hop = nil
    }

    mutating func drag(to pointer: CGPoint, within limits: ClosedRange<CGFloat>,
                       ground: CGFloat, ceiling: CGFloat) {
        guard case .held(let offset) = pickup else { return }
        x = min(max(pointer.x - offset.x, limits.lowerBound), limits.upperBound)
        verticalOffset = min(max(0, pointer.y - offset.y - ground), max(0, ceiling - ground))
    }

    mutating func release(at time: TimeInterval) {
        guard isHeld else { return }
        pickup = verticalOffset > 0 ? .falling(from: verticalOffset, since: time) : nil
    }

    mutating func advance(at time: TimeInterval, elapsed: TimeInterval,
                          within limits: ClosedRange<CGFloat>, pointerOnLeft: Bool?,
                          petSize: CGSize, autonomous: Bool = false,
                          sleepMode: DesktopPetSleepMode = .edge, paused: Bool = false) {
        x = min(max(x, limits.lowerBound), limits.upperBound)
        let sessionEnded = wasAutonomous && !autonomous
        wasAutonomous = autonomous
        // Set before the hop branch, which returns early while hopping.
        if sessionEnded && sleepMode == .edge {
            seekNearestEdge = true
        }
        let hovered = pointerOnLeft != nil
        let entered = hovered && !wasHovered
        defer { wasHovered = hovered }
        if isHeld { return }
        if case .falling(let height, let startedAt) = pickup {
            let seconds = CGFloat(max(time - startedAt, 0))
            verticalOffset = max(0, height - Self.gravity * seconds * seconds / 2)
            if verticalOffset == 0 { pickup = nil }
            return
        }
        if paused {
            hop?.startedAt += max(elapsed, 0)
            return
        }
        if entered, hop == nil, let pointerOnLeft {
            direction = pointerOnLeft ? 1 : -1
            let room = direction > 0 ? limits.upperBound - x : x - limits.lowerBound
            let otherRoom = limits.upperBound - limits.lowerBound - room
            // Near an edge, land inward instead of attempting a hop off-screen.
            if room < petSize.width && otherRoom > room { direction *= -1 }
            let target = min(max(x + direction * petSize.width, limits.lowerBound),
                             limits.upperBound)
            isResting = false
            hop = Hop(startedAt: time, startX: x, endX: target, height: petSize.height * 0.5)
        }
        if let hop {
            let progress = CGFloat(min(max((time - hop.startedAt) / Self.hopDuration, 0), 1))
            x = min(max(hop.startX + (hop.endX - hop.startX) * progress,
                        limits.lowerBound), limits.upperBound)
            verticalOffset = 4 * hop.height * progress * (1 - progress)
            guard time >= hop.startedAt + Self.hopDuration else { return }
            self.hop = nil
            verticalOffset = 0
            // Finish at the landing position, then resume walking on the next tick.
            return
        }
        if isResting && autonomous {
            isResting = false
        }
        // No session and the cat is still moving: in immediate mode it
        // sleeps where it stands instead of walking to an edge.
        if !autonomous && !isResting && sleepMode == .immediate {
            isResting = true
        }
        // In edge mode, when a session just ended, head for the nearest
        // edge, turning around if it is behind the cat.
        if !autonomous && !isResting && sleepMode == .edge && seekNearestEdge {
            let toLower = x - limits.lowerBound
            let toUpper = limits.upperBound - x
            direction = toLower <= toUpper ? -1 : 1
            seekNearestEdge = false
        }
        guard !isResting else { return }
        guard limits.lowerBound < limits.upperBound else {
            isResting = true
            return
        }
        let next = x + direction * speed * min(max(elapsed, 0), 0.1)
        x = min(max(next, limits.lowerBound), limits.upperBound)
        if (direction < 0 && next <= limits.lowerBound) ||
            (direction > 0 && next >= limits.upperBound) {
            direction *= -1
            // Sleep at an edge only when no task is in progress; otherwise
            // turn around and keep walking.
            isResting = !autonomous
        }
    }
}

struct DesktopPetStroke {
    private static let distance: CGFloat = 12
    private static let interval: TimeInterval = 0.25
    private var lastPoint: CGPoint?
    private var travel: CGFloat = 0
    private var lastHeart = -TimeInterval.infinity

    mutating func update(at point: CGPoint?, time: TimeInterval) -> Bool {
        defer { lastPoint = point }
        guard let point, let lastPoint else {
            travel = 0
            return false
        }
        let step = hypot(point.x - lastPoint.x, point.y - lastPoint.y)
        guard step > 0 else { return false }
        travel = min(travel + step, Self.distance)
        guard travel >= Self.distance, time - lastHeart >= Self.interval else { return false }
        travel = 0
        lastHeart = time
        return true
    }
}

/// A separate, non-activating window lets the pet cross the desktop
/// without a widget background or an invisible rectangle eating clicks.
final class DesktopPetController {
    private let defaults = UserDefaults.standard
    private let love = DesktopPetLove(defaults: .standard)
    private var observations: Set<AnyCancellable> = []
    private var companions: [CGDirectDisplayID: DesktopPetCompanion] = [:]
    private var valentinePairs: [CGDirectDisplayID: DesktopPetValentine] = [:]
    private let speechSource = DesktopPetSpeechSource()
    private var speechPresentation = DesktopPetSpeechPresentation()
    private var speechSessions = DesktopPetSpeechSessions()
    private var nextSpeechPoll: TimeInterval = 0
    private var pettingReminder: (display: CGDirectDisplayID, expiresAt: TimeInterval)?
    private var nextReminderPoll: TimeInterval = 0
    /// The other apps' windows, watched for a full-screen takeover of the
    /// displays the cat walks on. Shared with the snow controller (see
    /// MiaouApp): one observer means one window server round trip per poll.
    private let windows: WindowObserver
    /// The full-screen takeover, smoothed so it does not flash.
    private var fullScreen = FullScreenWatch()
    private var timer: Timer?
    private var previousTime: TimeInterval = 0
    /// App Nap throttles a background app's timers to nothing, which freezes
    /// a decoration that is supposed to move. An activity assertion keeps the
    /// app out of it while a companion exists.
    private var activity: NSObjectProtocol?

    init(windows: WindowObserver = WindowObserver()) {
        self.windows = windows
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
        Season.calendarChanges
            .sink { [weak self] _ in self?.updateSettings() }
            .store(in: &observations)
        AppModel.shared.$dashboard
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.updateSettings() }
            .store(in: &observations)
        updateSettings()
    }

    func stop() {
        removeCompanions()
        observations.removeAll()
    }

    private func removeCompanions() {
        timer?.invalidate()
        timer = nil
        if let activity { ProcessInfo.processInfo.endActivity(activity) }
        activity = nil
        companions.values.forEach { $0.close() }
        companions.removeAll()
        valentinePairs.values.forEach { $0.close() }
        valentinePairs.removeAll()
        speechPresentation.hide()
        speechSessions.reset()
        nextSpeechPoll = 0
        pettingReminder = nil
        nextReminderPoll = 0
    }

    /// The desktop pet has its own chaton/chonk choice, independent of the
    /// menu bar icon.
    static func pet(_ defaults: UserDefaults) -> BarPet {
        BarPet(rawValue: defaults.string(forKey: "desktopPetPet") ?? "") ?? .chaton
    }

    private var selectedPet: BarPet { Self.pet(defaults) }

    /// Frames of the companion panels, in screen coordinates: the snow
    /// clears itself along the cat's path.
    var petFrames: [CGRect] {
        companions.values.map(\.frame) + valentinePairs.values.map(\.guest.frame)
    }

    /// The decoration the cat wears: the season's accessory when the setting
    /// allows it, and only if that accessory is drawn.
    static func decoration(_ defaults: UserDefaults, season: Season) -> PetDecoration {
        guard defaults.bool(forKey: "desktopPetSantaHat") else { return .none }
        switch season.effects.accessory.available {
        case .santaHat: return .santaHat
        case .skiMask: return .skiGear
        case .umbrella: return .umbrella
        case .flowers: return .flowerCrown
        case .sunglasses: return .sunglasses
        case .cupid: return .cupid
        default: return .none
        }
    }

    private func updateSettings() {
        guard defaults.bool(forKey: "desktopPetEnabled") else {
            removeCompanions()
            return
        }
        let selection = selectedPet
        let season = Season.effective()
        let decoration = Self.decoration(defaults, season: season)
        let zombie = season == .halloween
        let valentine = season == .valentine
        let selectedSize = DesktopPetSize(
            rawValue: defaults.string(forKey: "desktopPetSize") ?? ""
        ) ?? .medium
        let guestPet: BarPet = selection == .chaton ? .chonk : .chaton
        let mode = DesktopPetScreenMode.stored(defaults.string(forKey: "desktopPetScreens"))
        // NSScreen.main follows keyboard focus; CGMainDisplayID identifies
        // the primary display chosen in macOS display settings.
        let displays = mode.displays(from: DesktopPetDisplay.available, primaryID: CGMainDisplayID())
        guard !displays.isEmpty else {
            removeCompanions()
            return
        }
        let selectedIDs = Set(displays.map(\.id))
        for id in Array(companions.keys) where !selectedIDs.contains(id) {
            companions.removeValue(forKey: id)?.close()
        }
        for id in Array(valentinePairs.keys) where !valentine || !selectedIDs.contains(id) {
            valentinePairs.removeValue(forKey: id)?.close()
        }
        for display in displays {
            let pairSizes = valentine ? selectedSize.valentineDimensions(
                for: selection, decoration: decoration, guest: guestPet, scale: display.backingScaleFactor
            ) : nil
            let dimensions = pairSizes?.primary ?? selectedSize.dimensions(for: selection, decoration: decoration)
            let companion: DesktopPetCompanion
            if let existing = companions[display.id] {
                companion = existing
                companion.configure(display: display, pet: selection, dimensions: dimensions,
                                    decoration: decoration, zombie: zombie, valentine: valentine)
            } else {
                companion = DesktopPetCompanion(
                    display: display, pet: selection, dimensions: dimensions, decoration: decoration,
                    zombie: zombie, valentine: valentine,
                    startingFraction: displays.count > 1 ? .random(in: 0.2...0.8) : 0.2,
                    direction: displays.count > 1 && Bool.random() ? -1 : 1
                )
                companions[display.id] = companion
            }
            if let pairSizes {
                if let pair = valentinePairs[display.id] {
                    pair.configureGuest(display: display, pet: guestPet, dimensions: pairSizes.guest)
                } else {
                    valentinePairs[display.id] = DesktopPetValentine(
                        primary: companion, display: display, pet: guestPet, dimensions: pairSizes.guest
                    )
                }
            }
        }
        if timer == nil {
            previousTime = ProcessInfo.processInfo.systemUptime
            if activity == nil {
                activity = ProcessInfo.processInfo.beginActivity(
                    options: [.userInitiatedAllowingIdleSystemSleep],
                    reason: "Desktop cat walks")
            }
        }
        tick()
        guard timer == nil else { return }
        let animation = Timer(timeInterval: 1 / 30, repeats: true) { [weak self] _ in self?.tick() }
        timer = animation
        RunLoop.main.add(animation, forMode: .common)
    }

    private func tick() {
        guard !companions.isEmpty else { return }
        let now = ProcessInfo.processInfo.systemUptime
        let elapsed = max(now - previousTime, 0)
        previousTime = now
        // Polling also sees Command while another app has keyboard focus.
        let pointer = NSEvent.mouseLocation
        let commandDown = NSEvent.modifierFlags.contains(.command)
        let leftMouseDown = NSEvent.pressedMouseButtons & 1 != 0
        let animationMode = ChatonAnimationMode(
            rawValue: defaults.string(forKey: "desktopPetAnimation") ?? ""
        ) ?? .session
        let autonomous = Self.autonomous(animationMode: animationMode,
                                          live: AppModel.shared.hasLiveSessions)
        let colorMode = Self.colorMode(defaults)
        let live = AppModel.shared.hasLiveSessions
        let speed = Self.speed(defaults)
        let sleepMode = Self.sleepMode(defaults)
        let glassTransparency = defaults.object(forKey: "desktopPetGlassTransparency") as? Double ?? 0
        // The speech bubble has its own glass intensity, full glass by default.
        let speechGlassTransparency = defaults.object(forKey: "desktopPetSpeechGlassTransparency") as? Double ?? 0
        let message = updateSpeech(at: now)
        // A full-screen app or video covering a display sends the cat away
        // from that display alone: it does not walk over a film.
        windows.poll(now: now)
        let standing = windows.standing ?? []
        var detected: Set<CGDirectDisplayID> = []
        for (id, companion) in companions {
            let takenOver = standing.contains {
                WindowObserver.isFullScreenTakeover($0.frame, covering: companion.displayFrame,
                                                    visibleFrame: companion.visibleFrame)
            }
            if takenOver { detected.insert(id) }
        }
        var covered = fullScreen.update(detected: detected, all: Set(companions.keys))
        if SnowSettings.onFullScreen(defaults) { covered = [] }

        var quietDisplays = covered
        for (id, companion) in companions {
            let visible = !covered.contains(id)
            let pair = valentinePairs[id]
            let poses = pair?.advance(primary: companion, at: now, elapsed: elapsed, speed: speed,
                                      pointer: pointer, commandDown: commandDown, visible: visible)
            if poses != nil { quietDisplays.insert(id) }
            // The silhouettes can overlap while one cat is being carried.
            // A stroke belongs to just one cat, with the guest in front.
            let guest = pair?.guest
            let handlesGuest = guest?.isHeld == true
                || (!companion.isHeld && guest?.containsPet(at: pointer) == true)
            let commandTarget = handlesGuest ? guest : companion
            func tick(_ cat: DesktopPetCompanion, kiss: DesktopPetKiss?) {
                cat.tick(at: now, elapsed: elapsed, pointer: pointer,
                         commandDown: commandDown && cat === commandTarget,
                         leftMouseDown: leftMouseDown,
                         autonomous: autonomous || pair != nil, colorMode: colorMode, live: live,
                         speed: speed, sleepMode: sleepMode,
                         glassTransparency: glassTransparency, visible: visible, kiss: kiss,
                         arrowReleased: cat === companion && pair?.arrowReleased == true) {
                    pettingReminder = nil
                    return love.recordStroke()
                }
            }
            tick(companion, kiss: poses?.primary)
            if let guest { tick(guest, kiss: poses?.guest) }
        }
        let reminderDisplay = message == nil
            ? updatePettingReminder(at: now, pointer: pointer, covered: quietDisplays) : nil
        for (id, companion) in companions {
            companion.showSpeech(message, asksForPetting: id == reminderDisplay,
                                  glassTransparency: speechGlassTransparency, visible: !quietDisplays.contains(id))
        }
    }

    private func updatePettingReminder(at now: TimeInterval, pointer: CGPoint,
                                       covered: Set<CGDirectDisplayID>) -> CGDirectDisplayID? {
        if let reminder = pettingReminder {
            if now < reminder.expiresAt, love.frequency != .off,
               companions[reminder.display] != nil, !covered.contains(reminder.display),
               CGDisplayIsAsleep(reminder.display) == 0 {
                return reminder.display
            }
            pettingReminder = nil
        }
        guard now >= nextReminderPoll else { return nil }
        nextReminderPoll = now + 1
        guard !companions.values.contains(where: \.isBeingHandled),
              !valentinePairs.values.contains(where: \.guest.isBeingHandled),
              let slot = love.dueReminder(at: Date()) else { return nil }
        let available = companions.keys.filter { !covered.contains($0) && CGDisplayIsAsleep($0) == 0 }
        guard let display = available.first(where: { companions[$0]?.displayFrame.contains(pointer) == true })
                ?? available.first(where: { $0 == CGMainDisplayID() }) ?? available.min() else { return nil }
        pettingReminder = (display, now + 12)
        love.markReminderShown(slot)
        return display
    }

    /// Whether the cat walks on its own: in "always" animation mode, or
    /// while a session is live.
    static func autonomous(animationMode: ChatonAnimationMode, live: Bool) -> Bool {
        animationMode == .always || live
    }

    /// Vertical offset of the cat from the screen's bottom edge, in points,
    /// per screen kind: the built-in and external displays can need
    /// different corrections. Negative values sink the cat below the edge.
    /// Falls back to the legacy global key when the per-kind key is absent.
    static func bottomOffset(_ defaults: UserDefaults, isBuiltIn: Bool) -> CGFloat {
        let key = isBuiltIn ? "desktopPetBottomOffsetBuiltIn" : "desktopPetBottomOffsetExternal"
        return CGFloat(defaults.object(forKey: key) as? Double
                       ?? defaults.object(forKey: "desktopPetBottomOffset") as? Double
                       ?? 0)
    }

    /// Offset actually applied to the panel. A decoration that hangs under
    /// the paws is the ground contact, so the pet rests on it instead of
    /// sinking the gear out of sight.
    static func panelOffset(_ offset: CGFloat, decoration: PetDecoration) -> CGFloat {
        decoration.drop > 0 ? max(offset, 0) : offset
    }

    /// Walking speed in points per second, clamped to a sane range.
    static func speed(_ defaults: UserDefaults) -> CGFloat {
        let raw = defaults.object(forKey: "desktopPetSpeed") as? Double
            ?? Double(DesktopPetMotion.walkingSpeed)
        return CGFloat(min(max(raw, 1), 500))
    }

    /// What the cat does when the last session ends.
    static func sleepMode(_ defaults: UserDefaults) -> DesktopPetSleepMode {
        DesktopPetSleepMode(rawValue: defaults.string(forKey: "desktopPetSleepMode") ?? "") ?? .edge
    }

    /// The cat's color mode, migrating the legacy "color while moving"
    /// boolean: true meant brand colors, false meant grayscale.
    static func colorMode(_ defaults: UserDefaults) -> ChatonColorMode {
        if let raw = defaults.string(forKey: "desktopPetColorMode") {
            return ChatonColorMode(rawValue: raw) ?? .session
        }
        if let legacy = defaults.object(forKey: "desktopPetColorDuringSession") as? Bool {
            return legacy ? .color : .grayscale
        }
        return .session
    }

    /// Whether the cat renders in brand colors for this mode. In session
    /// mode the cat is colored while a session is live, and also while it
    /// moves (a hover-triggered hop and walk) even without a session.
    static func colored(mode: ChatonColorMode, live: Bool, resting: Bool) -> Bool {
        switch mode {
        case .color: return true
        case .grayscale: return false
        case .session: return live || !resting
        }
    }

    private func updateSpeech(at now: TimeInterval) -> DesktopPetMessage? {
        guard defaults.bool(forKey: "desktopPetSpeechEnabled") else {
            speechPresentation.hide()
            speechSessions.reset()
            nextSpeechPoll = 0
            return nil
        }
        let sessions = speechSessions.sessionsToRead(
            active: AppModel.shared.dashboard?.liveSessions ?? [], at: now
        )
        if now >= nextSpeechPoll {
            nextSpeechPoll = now + 2
            speechSource.refresh(sessions: sessions) { [weak self] messages in
                guard let self, !self.companions.isEmpty,
                      self.defaults.bool(forKey: "desktopPetSpeechEnabled") else { return }
                let time = ProcessInfo.processInfo.systemUptime
                let eligible = messages.filter { self.speechSessions.contains($0.sessionID, at: time) }
                self.speechPresentation.receive(eligible, at: time)
            }
        }
        return speechPresentation.visibleMessage(at: now)
    }
}

private struct DesktopPetKiss {
    let lift: CGFloat
    let puckered: Bool
}

/// The Valentine's guest and the encounter clock for one display.
private final class DesktopPetValentine {
    let guest: DesktopPetCompanion
    private var meeting = ValentineMeeting()
    private let hearts = DesktopPetHearts()
    private var arrow: CupidArrow?
    var arrowReleased: Bool { meeting.hasShot }

    init(primary: DesktopPetCompanion, display: DesktopPetDisplay, pet: BarPet, dimensions: CGSize) {
        let primaryOnLeft = primary.frame.midX <= display.walkArea.midX
        guest = DesktopPetCompanion(display: display, pet: pet, dimensions: dimensions, decoration: .none,
                                    zombie: false, valentine: true,
                                    startingFraction: primaryOnLeft ? 0.85 : 0.15,
                                    direction: primaryOnLeft ? -1 : 1, isGuest: true)
        if primary.canMeet { primary.face(primaryOnLeft ? 1 : -1) }
    }

    func configureGuest(display: DesktopPetDisplay, pet: BarPet, dimensions: CGSize) {
        guest.configure(display: display, pet: pet, dimensions: dimensions,
                        decoration: .none, zombie: false, valentine: true)
    }

    func close() {
        hearts.hide()
        guest.close()
    }

    func advance(primary: DesktopPetCompanion, at now: TimeInterval, elapsed: TimeInterval,
                 speed: CGFloat, pointer: CGPoint, commandDown: Bool, visible: Bool)
        -> (primary: DesktopPetKiss, guest: DesktopPetKiss)? {
        let primaryOnLeft = primary.frame.midX <= guest.frame.midX
        let left = primaryOnLeft ? primary : guest
        let right = primaryOnLeft ? guest : primary
        let leftMouth = left.kissPoint(mirrored: false)
        let rightMouth = right.kissPoint(mirrored: true)
        let gap = rightMouth.x - leftMouth.x
        let cell = primary.pixelPitch
        let contactGap = cell * 0.9
        let approach = left.facesRight && !right.facesRight
        // Include the distance this tick would cover so a fast cat cannot
        // step past the other one's muzzle between frames.
        let reach = contactGap + speed * 2 * min(elapsed, 0.1)
        let didMeet = approach && gap >= -cell && gap <= reach
        let handling = commandDown && (left.containsPet(at: pointer) || right.containsPet(at: pointer))
        let available = visible && left.canMeet && right.canMeet && !handling
        let guestMouth = primaryOnLeft ? rightMouth : leftMouth
        let direction: CGFloat = primaryOnLeft ? 1 : -1
        let target = CGPoint(x: guestMouth.x + direction * cell, y: guestMouth.y)
        let arrowOrigin = primary.cupidArrowTip
        let shotRange = max(9 * cell, reach + 2 * speed * (CupidArrow.duration + 0.05)) + 12 * cell
        let inArrowRange = approach && gap >= -cell && gap <= shotRange && arrowOrigin != nil
        defer {
            updateEffects(at: now, target: target, visible: visible,
                          canFinishShot: available && inArrowRange)
        }
        let action = meeting.update(at: now, isAvailable: available, didMeet: didMeet,
                                    isSeparated: gap >= max(4 * cell, 28), isInArrowRange: inArrowRange)
        switch action {
        case .walk:
            return nil
        case .shoot:
            if let arrowOrigin {
                arrow = CupidArrow(from: arrowOrigin, toward: target, cell: cell,
                                   within: primary.displayFrame, at: now)
            }
            return nil
        case .depart:
            // A pointer that entered during the pause must not turn the cats
            // back toward each other on the first frame of their departure.
            left.face(-1, hovered: left.containsPet(at: pointer))
            right.face(1, hovered: right.containsPet(at: pointer))
            return nil
        case let .kiss(progress, emitHearts):
            let shift = (gap - contactGap) / 2
            left.moveForKiss(by: shift)
            right.moveForKiss(by: -shift)
            let mouthHeight = max(leftMouth.y, rightMouth.y)
            let liftFraction = ValentineMeeting.liftFraction(at: progress)
            let leftLift = (mouthHeight - leftMouth.y) * liftFraction
            let rightLift = (mouthHeight - rightMouth.y) * liftFraction
            if emitHearts {
                hearts.emitKiss(from: CGPoint(x: (leftMouth.x + rightMouth.x) / 2,
                                              y: (leftMouth.y + leftLift + rightMouth.y + rightLift) / 2 + cell),
                                at: now)
            }
            let puckered = progress.truncatingRemainder(dividingBy: 1) < 0.36
            let leftPose = DesktopPetKiss(lift: leftLift, puckered: puckered)
            let rightPose = DesktopPetKiss(lift: rightLift, puckered: puckered)
            return primaryOnLeft ? (leftPose, rightPose) : (rightPose, leftPose)
        }
    }

    private func updateEffects(at now: TimeInterval, target: CGPoint, visible: Bool, canFinishShot: Bool) {
        if !canFinishShot { arrow = nil }
        guard visible else {
            hearts.hide()
            return
        }
        let sprite = arrow?.sprite(at: now, aimedAt: target)
        if arrow != nil, sprite == nil {
            meeting.recordArrowHit(at: now)
            arrow = nil
        }
        if meeting.shouldEmitGuestHeart(at: now) {
            hearts.emit(from: guest.headOnScreen, at: now)
        }
        hearts.update(at: now, arrow: sprite)
    }
}

/// Each companion has independent movement, hover detection and windows.
private final class DesktopPetCompanion {
    private var display: DesktopPetDisplay
    /// The display the cat walks on, for whoever needs to know what covers
    /// it.
    var displayFrame: CGRect { display.frame }
    /// The working area of the display, menu bar and Dock excluded.
    var visibleFrame: CGRect { display.visibleFrame }
    private var pet: BarPet
    private var dimensions: CGSize
    private var decoration: PetDecoration
    /// Halloween paints the cat green, whatever it wears.
    private var zombie: Bool
    private var valentine: Bool
    private let panel: DesktopPetPanel
    private var artwork: DesktopPetView
    private var motion = DesktopPetMotion()
    private var stroke = DesktopPetStroke()
    private let hearts = DesktopPetHearts()
    private var speechPanel: DesktopPetPanel?
    private var speechView: DesktopPetSpeechView?

    private var groundY: CGFloat {
        let offset = DesktopPetController.bottomOffset(UserDefaults.standard, isBuiltIn: display.isBuiltIn)
        return display.frame.minY + DesktopPetController.panelOffset(offset, decoration: decoration)
    }

    private var horizontalLimits: ClosedRange<CGFloat> {
        let area = display.walkArea
        return area.minX...max(area.minX, area.maxX - dimensions.width)
    }

    init(display: DesktopPetDisplay, pet: BarPet, dimensions: CGSize,
         decoration: PetDecoration, zombie: Bool, valentine: Bool,
         startingFraction: CGFloat, direction: CGFloat, isGuest: Bool = false) {
        self.display = display
        self.pet = pet
        self.decoration = decoration
        self.zombie = zombie
        self.valentine = valentine
        self.dimensions = dimensions
        artwork = DesktopPetView(pet: pet, size: dimensions,
                                 backingScaleFactor: display.backingScaleFactor,
                                 decoration: decoration, zombie: zombie, valentine: valentine)
        let identifier = "miaou-desktop-pet-\(display.id)"
        panel = DesktopPetPanel(contentRect: CGRect(origin: .zero, size: dimensions),
                                identifier: isGuest ? identifier + "-guest" : identifier,
                                title: L10n.t("desktopPet.headline"))
        panel.contentView = NSView(frame: artwork.frame)
        panel.contentView?.addSubview(artwork)
        panel.handleMouseEvent = { [weak self] event in self?.handleMouse(event) ?? false }
        let limits = horizontalLimits
        let startX = limits.lowerBound + (limits.upperBound - limits.lowerBound) * startingFraction
        motion.place(at: startX, direction: direction)
        positionPanel(elevation: 0)
        panel.orderFrontRegardless()
    }

    func configure(display: DesktopPetDisplay, pet: BarPet, dimensions: CGSize,
                   decoration: PetDecoration, zombie: Bool, valentine: Bool) {
        // A display can move in global coordinates when another is connected.
        // Preserve the current hop/walk on that display.
        motion.translate(by: display.frame.minX - self.display.frame.minX)
        let scaleChanged = self.display.backingScaleFactor != display.backingScaleFactor
        self.display = display
        guard scaleChanged || self.pet != pet || self.dimensions != dimensions || self.decoration != decoration
                || self.zombie != zombie || self.valentine != valentine else { return }
        self.pet = pet
        self.decoration = decoration
        self.zombie = zombie
        self.valentine = valentine
        self.dimensions = dimensions
        artwork.removeFromSuperview()
        artwork = DesktopPetView(pet: pet, size: dimensions,
                                 backingScaleFactor: display.backingScaleFactor,
                                 decoration: decoration, zombie: zombie, valentine: valentine)
        panel.contentView?.addSubview(artwork)
        positionPanel(elevation: motion.verticalOffset)
    }

    /// Frame of the companion panel, in screen coordinates.
    var frame: CGRect { panel.frame }
    private var artworkScreenOrigin: CGPoint {
        CGPoint(x: frame.minX, y: frame.minY + artwork.frame.minY)
    }
    var headOnScreen: CGPoint {
        let head = artwork.headPosition
        return CGPoint(x: artworkScreenOrigin.x + head.x, y: artworkScreenOrigin.y + head.y)
    }
    var isBeingHandled: Bool { motion.isHeld || motion.isFalling || !panel.ignoresMouseEvents }
    var isHeld: Bool { motion.isHeld }
    var canMeet: Bool { !motion.isHeld && !motion.isFalling && !motion.isHopping }
    var facesRight: Bool { motion.direction > 0 }
    var pixelPitch: CGFloat { artwork.cell }

    var cupidArrowTip: CGPoint? {
        guard decoration == .cupid else { return nil }
        let tip = artwork.cupidArrowTip(mirrored: !facesRight)
        return CGPoint(x: artworkScreenOrigin.x + tip.x, y: artworkScreenOrigin.y + tip.y)
    }

    func kissPoint(mirrored: Bool) -> CGPoint {
        let point = artwork.kissPoint(mirrored: mirrored)
        return CGPoint(x: motion.x + point.x, y: groundY + point.y)
    }

    func face(_ direction: CGFloat, hovered: Bool = false) {
        motion.face(direction, hovered: hovered)
    }

    func moveForKiss(by offset: CGFloat) {
        let limits = horizontalLimits
        let target = min(max(motion.x + offset, limits.lowerBound), limits.upperBound)
        motion.translate(by: target - motion.x)
    }

    func close() {
        hearts.hide()
        panel.close()
        speechPanel?.close()
    }

    /// True while a full-screen app or video covers the display: the cat
    /// stands down, frozen, and comes back where it stood.
    private var stoodDown = false

    func tick(at now: TimeInterval, elapsed: TimeInterval, pointer: CGPoint,
              commandDown: Bool, leftMouseDown: Bool,
              autonomous: Bool, colorMode: ChatonColorMode, live: Bool,
              speed: CGFloat, sleepMode: DesktopPetSleepMode,
              glassTransparency: Double, visible: Bool, kiss: DesktopPetKiss?,
              arrowReleased: Bool = false,
              recordStroke: () -> Int) {
        if !visible {
            if !stoodDown {
                stoodDown = true
                motion.release(at: now)
                stroke = DesktopPetStroke()
                hearts.hide()
                panel.ignoresMouseEvents = true
                panel.orderOut(nil)
                speechPanel?.orderOut(nil)
            }
            return
        }
        if stoodDown {
            stoodDown = false
            panel.orderFrontRegardless()
        }
        if let kiss {
            _ = stroke.update(at: nil, time: now)
            hearts.update(at: now)
            positionPanel(elevation: kiss.lift)
            artwork.show(frame: artwork.kissFrame, mirrored: !facesRight, colored: true,
                         glassTransparency: glassTransparency, kiss: kiss.puckered)
            updateMouseCapture(at: pointer, commandDown: commandDown)
            return
        }
        if motion.isHeld {
            drag(to: pointer)
            // Recover the release even if AppKit loses the mouse sequence.
            if !leftMouseDown { motion.release(at: now) }
        }
        let hovered = containsPet(at: pointer)
        let pickedUp = motion.isHeld || motion.isFalling
        let paused = commandDown && hovered && !pickedUp
        if stroke.update(at: paused && !leftMouseDown ? pointer : nil, time: now) {
            if DesktopPetLove.isMilestone(recordStroke(), season: Season.effective()) {
                hearts.celebrate(from: headOnScreen, within: display.frame, at: now)
            } else {
                hearts.emit(from: headOnScreen, at: now)
            }
        }
        hearts.update(at: now)
        motion.speed = speed
        motion.advance(at: now, elapsed: elapsed, within: horizontalLimits,
                       pointerOnLeft: hovered ? pointer.x < panel.frame.midX : nil,
                       petSize: dimensions, autonomous: autonomous, sleepMode: sleepMode,
                       paused: paused)
        let frame: Int
        var elevation = motion.verticalOffset
        if paused || pickedUp {
            frame = artwork.currentFrame ?? pet.restFrame
        } else if motion.isResting {
            frame = pet.restFrame
        } else {
            frame = artwork.walkFrame(at: now)
            if !motion.isHopping { elevation += pet.bobOffset(at: now) }
        }
        if !paused { positionPanel(elevation: elevation) }
        artwork.show(frame: frame, mirrored: motion.direction < 0,
                     colored: DesktopPetController.colored(mode: colorMode, live: live,
                                                           resting: motion.isResting),
                     glassTransparency: glassTransparency, arrowReleased: arrowReleased)
        updateMouseCapture(at: pointer, commandDown: commandDown)
    }

    func containsPet(at point: CGPoint) -> Bool {
        guard panel.frame.contains(point) else { return false }
        return artwork.containsPet(at: artwork.convert(panel.convertPoint(fromScreen: point), from: nil))
    }

    private func updateMouseCapture(at pointer: CGPoint, commandDown: Bool) {
        let capture = motion.isHeld || (commandDown && containsPet(at: pointer))
        if panel.ignoresMouseEvents == capture { panel.ignoresMouseEvents = !capture }
    }

    private func positionPanel(elevation: CGFloat) {
        let scale = display.backingScaleFactor
        let x = (motion.x * scale).rounded() / scale
        let y = ((groundY + elevation) * scale).rounded() / scale
        // Keep the window on its own display even when the artwork sinks below
        // the edge. A panel straddling displays can jump to the adjacent screen.
        let clipped = max(0, display.frame.minY - y)
        let artworkOrigin = CGPoint(x: 0, y: -clipped)
        if artwork.frame.origin != artworkOrigin { artwork.setFrameOrigin(artworkOrigin) }
        let height = (dimensions.height * scale).rounded() / scale
        let frame = CGRect(x: x, y: y + clipped, width: dimensions.width,
                           height: max(1 / scale, height - clipped))
        if frame != panel.frame { panel.setFrame(frame, display: false) }
    }

    private func drag(to pointer: CGPoint) {
        motion.drag(to: pointer, within: horizontalLimits, ground: groundY,
                    ceiling: display.frame.maxY - dimensions.height)
        positionPanel(elevation: motion.verticalOffset)
    }

    private func handleMouse(_ event: NSEvent) -> Bool {
        guard !stoodDown else { return false }
        switch event.type {
        case .leftMouseDown:
            let pointer = panel.convertPoint(toScreen: event.locationInWindow)
            guard event.modifierFlags.contains(.command), containsPet(at: pointer) else { return false }
            motion.grab(at: pointer, origin: artworkScreenOrigin, ground: groundY)
        case .leftMouseDragged:
            guard motion.isHeld else { return false }
            drag(to: NSEvent.mouseLocation)
        case .leftMouseUp:
            guard motion.isHeld else { return false }
            let pointer = NSEvent.mouseLocation
            drag(to: pointer)
            motion.release(at: ProcessInfo.processInfo.systemUptime)
            updateMouseCapture(at: pointer, commandDown: event.modifierFlags.contains(.command))
        default:
            return false
        }
        return true
    }

    func showSpeech(_ message: DesktopPetMessage?, asksForPetting: Bool, glassTransparency: Double,
                    visible: Bool = true) {
        if !visible {
            speechPanel?.orderOut(nil)
            return
        }
        guard message != nil || asksForPetting else {
            if let speechPanel, speechPanel.isVisible { speechPanel.orderOut(nil) }
            return
        }
        let frame = DesktopPetSpeechView.frame(above: panel.frame, within: display.visibleFrame,
                                               reminder: asksForPetting)
        if speechPanel == nil {
            let bubble = DesktopPetPanel(contentRect: frame,
                                         identifier: "miaou-desktop-speech-\(display.id)",
                                         title: L10n.t("desktopPet.speech"))
            bubble.hasShadow = true
            let view = DesktopPetSpeechView()
            bubble.contentView = view
            speechPanel = bubble
            speechView = view
        }
        // The bubble's border dots match the cat's pixels.
        let metrics = pet.dotMetrics(size: dimensions, scale: display.backingScaleFactor)
        if let view = speechView {
            view.dotPitch = metrics.cell
            view.dotGap = metrics.gap
            view.backingScaleFactor = display.backingScaleFactor
        }
        if let speechPanel, speechPanel.frame != frame { speechPanel.setFrame(frame, display: false) }
        speechView?.tailX = panel.frame.midX - frame.minX
        if let message {
            speechView?.show(message, glassTransparency: glassTransparency)
        } else {
            speechView?.showReminder(L10n.t("desktopPet.love.reminder.message"),
                                     glassTransparency: glassTransparency)
        }
        if speechPanel?.isVisible == false { speechPanel?.orderFrontRegardless() }
    }
}

final class DesktopPetPanel: NSPanel {
    var handleMouseEvent: ((NSEvent) -> Bool)?

    init(contentRect: CGRect, identifier: String, title: String) {
        super.init(contentRect: contentRect, styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        self.identifier = NSUserInterfaceItemIdentifier(identifier)
        self.title = title
        isReleasedWhenClosed = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        hidesOnDeactivate = false
        level = .floating
        // No fullScreenAuxiliary: the cat does not walk over a full-screen
        // film. The window server keeps it out of those spaces on its own.
        collectionBehavior = [.canJoinAllSpaces, .ignoresCycle]
        animationBehavior = .none
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    override func sendEvent(_ event: NSEvent) {
        // The desktop cat receives its grab before AppKit's first-click handling.
        if handleMouseEvent?(event) != true { super.sendEvent(event) }
    }
}

/// The companion and its speech bubble use the same native backdrop.
enum DesktopPetGlass {
    static func makeView() -> NSView {
        if #available(macOS 26.0, *) {
            let effect = NSGlassEffectView()
            effect.style = .clear
            effect.cornerRadius = 0
            return effect
        } else {
            let effect = NSVisualEffectView()
            effect.material = .hudWindow
            effect.blendingMode = .behindWindow
            effect.state = .active
            return effect
        }
    }

    static func apply(transparency: Double, to view: NSView) {
        let value = transparency.isFinite ? min(max(transparency, 0), 1) : 0
        let alpha = CGFloat(1 - value)
        if view.alphaValue != alpha { view.alphaValue = alpha }
        view.isHidden = value == 1
    }
}

/// Cache every pose once. Only window position updates at 30 fps;
/// the colored dots and glass mask change at the pet's 0.16 s cadence.
final class DesktopPetView: NSView {
    private struct Pose {
        let dots: [(rect: CGRect, tone: Int)]
        let decoration: [(rect: CGRect, tone: DecorationTone)]
        let glass: CGPath
        let crown: CGRect
    }

    private let pet: BarPet
    private let selected: PetDecoration
    /// Whether the cat wears the Halloween ramp.
    private let zombie: Bool
    private let poses: [Pose]
    private let walking: [Int]
    private let muzzle: CGPoint
    private let dots: DesktopPetDots
    private let glass: NSView
    private let mask = CAShapeLayer()
    private var shownFrame = -1
    private var shownMirrored = false

    var currentFrame: Int? { shownFrame >= 0 ? shownFrame : nil }
    var kissFrame: Int { walking.first ?? pet.restFrame }
    var cell: CGFloat { dots.cell }

    func kissPoint(mirrored: Bool) -> CGPoint {
        CGPoint(x: mirrored ? bounds.width - muzzle.x : muzzle.x, y: muzzle.y)
    }

    func cupidArrowTip(mirrored: Bool) -> CGPoint {
        let crown = poses[currentFrame ?? pet.restFrame].crown
        let tip = CupidArt.arrowTip(relativeTo: CGPoint(x: crown.midX, y: crown.midY), cell: cell)
        return CGPoint(x: mirrored ? bounds.width - tip.x : tip.x, y: tip.y)
    }

    var headPosition: CGPoint {
        let crown = poses[currentFrame ?? pet.restFrame].crown
        return CGPoint(x: shownMirrored ? bounds.width - crown.midX : crown.midX, y: crown.maxY)
    }

    init(pet: BarPet, size: CGSize, backingScaleFactor: CGFloat = 0,
         decoration selected: PetDecoration = .none, zombie: Bool = false,
         valentine: Bool = false) {
        self.pet = pet
        self.selected = selected
        self.zombie = zombie
        let frames = pet.frames
        // A decoration hangs above the crown and under the paws, so its crop
        // grows on both sides and the cat keeps its dot size.
        let window = pet.window(for: selected)
        // Snap the vertical flip to the device grid so dot rows land on
        // whole device pixels like the columns do.
        let pixelHeight = backingScaleFactor > 0
            ? round(size.height * backingScaleFactor) / backingScaleFactor
            : size.height
        func native(_ rect: CGRect) -> CGRect {
            CGRect(x: rect.minX, y: pixelHeight - rect.maxY, width: rect.width, height: rect.height)
        }
        poses = frames.indices.map { index in
            let geometry = pet.dotRects(frame: index, size: size,
                                        scale: backingScaleFactor, window: window)
            let dots = zip(geometry, frames[index]).map { dot, cell in
                // Use row tones for the whole pet, including the nemochonk's fins.
                let tone = valentine ? cell.row * CupidArt.palette.count / pet.gridHeight : dot.tone
                return (native(dot.rect), tone)
            }
            // Glass backdrop on the same snapped grid as the dots, clipped
            // to the dot outline so it never sticks out past the pet.
            let glass = pet.glassRects(frame: index, size: size,
                                       scale: backingScaleFactor, window: window)
            let path = CGMutablePath()
            for rect in glass {
                path.addRect(native(rect))
            }
            // Accessories sit above the glass, which only follows the pet.
            let decorationDots = selected == .none || selected == .cupid
                ? [] : pet.decorationDots(for: frames[index], decoration: selected)
            let decorationRects = pet.cellRects(decorationDots.map { (col: $0.col, row: $0.row) },
                                                size: size, scale: backingScaleFactor,
                                                window: window)
            let head = pet.decorationAnchor(for: frames[index])
            let headRect = pet.cellRects([(col: head.headCol, row: head.headRow)], size: size,
                                         scale: backingScaleFactor, window: window)[0]
            return Pose(dots: dots,
                        decoration: zip(decorationRects, decorationDots).map {
                            (native($0), $1.tone)
                        },
                        glass: path, crown: native(headRect))
        }
        // Awake poses only: raised ears for the cats, open eyes for the fish.
        let walking = pet.walkingFrames
        self.walking = walking
        let kissHead = pet.decorationAnchor(for: frames[walking.first ?? pet.restFrame])
        let muzzleRect = pet.cellRects([(col: kissHead.headCol + 4, row: kissHead.headRow + 5)],
                                      size: size, scale: backingScaleFactor, window: window)[0]
        let muzzle = CGPoint(x: muzzleRect.maxX, y: native(muzzleRect).midY)
        self.muzzle = muzzle
        let dotView = DesktopPetDots()
        dots = dotView
        glass = DesktopPetGlass.makeView()
        super.init(frame: CGRect(origin: .zero, size: size))
        wantsLayer = true
        glass.frame = bounds
        glass.autoresizingMask = [.width, .height]
        glass.wantsLayer = true
        mask.frame = bounds
        glass.layer?.mask = mask
        dots.frame = bounds
        dots.autoresizingMask = [.width, .height]
        dots.pet = pet
        dots.valentine = valentine
        dots.muzzle = muzzle
        dots.cell = pet.dotMetrics(size: size, scale: backingScaleFactor, window: window).cell
        addSubview(glass)
        // Keep colored dots outside the glass view so hiding the backdrop
        // never makes the outline disappear.
        addSubview(dots)
    }

    required init?(coder: NSCoder) { return nil }

    func walkFrame(at time: TimeInterval) -> Int {
        guard !walking.isEmpty else { return pet.restFrame }
        return walking[Int(time / pet.walkFrameInterval) % walking.count]
    }

    func containsPet(at point: CGPoint) -> Bool {
        mask.path?.contains(point) ?? false
    }

    func show(frame: Int, mirrored: Bool, colored: Bool = false,
              glassTransparency: Double = 0, kiss: Bool? = nil, arrowReleased: Bool = false) {
        DesktopPetGlass.apply(transparency: glassTransparency, to: glass)
        dots.colored = colored
        dots.zombie = zombie
        dots.kiss = kiss
        dots.arrowReleased = arrowReleased
        let frame = min(max(frame, 0), poses.count - 1)
        guard frame != shownFrame || mirrored != shownMirrored else { return }
        shownFrame = frame
        shownMirrored = mirrored
        let pose = poses[frame]
        var transform = CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: bounds.width, ty: 0)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        mask.path = mirrored ? pose.glass.copy(using: &transform) : pose.glass
        CATransaction.commit()
        dots.dots = pose.dots
        dots.decoration = pose.decoration
        dots.paint = selected
        dots.crown = CGPoint(x: pose.crown.midX, y: pose.crown.midY)
        dots.mirrored = mirrored
        dots.needsDisplay = true
    }
}

private final class DesktopPetDots: NSView {
    var dots: [(rect: CGRect, tone: Int)] = []
    var decoration: [(rect: CGRect, tone: DecorationTone)] = []
    var paint: PetDecoration = .none
    var crown = CGPoint.zero
    var muzzle = CGPoint.zero
    var cell: CGFloat = 0
    var kiss: Bool? {
        didSet { if kiss != oldValue { needsDisplay = true } }
    }
    var arrowReleased = false {
        didSet { if arrowReleased != oldValue { needsDisplay = true } }
    }
    var pet: BarPet = .chaton
    var mirrored = false
    var colored = false {
        didSet {
            if colored != oldValue { needsDisplay = true }
        }
    }
    var valentine = false
    /// The cat on Halloween: the dots take the zombie ramp instead of the
    /// brand or the grayscale one.
    var zombie = false {
        didSet {
            if zombie != oldValue { needsDisplay = true }
        }
    }
    override var isOpaque: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        context.setShouldAntialias(false)
        if mirrored {
            context.translateBy(x: bounds.width, y: 0)
            context.scaleBy(x: -1, y: 1)
        }
        let palette = valentine ? CupidArt.palette : pet.palette(colored: colored, zombie: zombie)
        for dot in dots {
            context.setFillColor(palette[dot.tone].cgColor)
            context.fill(dot.rect)
        }
        // The dot accessories follow the cat's color mode.
        for dot in decoration {
            context.setFillColor(paint.color(dot.tone, colored: colored).cgColor)
            context.fill(dot.rect)
        }
        if paint == .cupid {
            CupidArt.draw(in: context, crown: crown, cell: cell,
                          showsBow: kiss == nil, showsArrow: !arrowReleased)
        }
        if kiss == true {
            CupidArt.drawKiss(in: context, mouth: muzzle, cell: cell)
        }
    }
}

import CoreGraphics
import Foundation

/// One other app's window on screen: where it stands and what it calls
/// itself. The window number stays the same for the life of the window, so
/// anything heaped on its roof can be told apart from the window that
/// replaced it.
struct WindowSurface: Equatable {
    let id: CGWindowID
    /// The window's frame, in AppKit global coordinates: origin at the
    /// bottom-left corner of the primary display, y growing up, like
    /// `NSScreen.frame` and `NSEvent.mouseLocation`.
    let frame: CGRect
    /// The app the window belongs to, as the window server spells it.
    let owner: String
    /// The window's own title, nil when the app has not been granted screen
    /// recording: macOS hides window names from a process without it.
    let title: String?

    /// How far a window's roof sits in from its sides, in points: the
    /// rounded corners of the chrome. Snow piles on the flat of the edge,
    /// not on the curve, where it would hang over the corner.
    static let roofInset: CGFloat = 11
}

/// Smooths the full-screen signal: the takeover is only announced after
/// the raw detection has been stable for a poll, and only lifts once it
/// has been gone for several polls in a row. A signal that flaps between
/// two reads would flash the decorations over the film it watches.
struct FullScreenWatch {
    /// Polls a display stays covered after the detection lifts, so a
    /// read that misses the window for a moment does not bring the
    /// decorations back in the middle of a take over.
    static let grace = 3

    private var covered: Set<CGDirectDisplayID> = []
    private var graceLeft: [CGDirectDisplayID: Int] = [:]

    /// The displays under a takeover, with the grace applied. `all` is every
    /// display the caller watches, so the ones that leave the watch are
    /// forgotten.
    mutating func update(detected: Set<CGDirectDisplayID>,
                         all: Set<CGDirectDisplayID>) -> Set<CGDirectDisplayID> {
        covered.formIntersection(all)
        for id in all {
            if detected.contains(id) {
                graceLeft[id] = Self.grace
                covered.insert(id)
            } else if covered.contains(id), let left = graceLeft[id], left > 1 {
                graceLeft[id] = left - 1
            } else {
                graceLeft[id] = nil
                covered.remove(id)
            }
        }
        return covered
    }
}

/// True when a window takes a display over: covering it end to end, or
/// covering the whole working area the menu bar and the Dock leave free.
/// A whole app under its own custom full screen settles as the second
/// kind, and a video or a native full screen as the first: the
/// decorations stand down on that display either way.
extension WindowObserver {
    static func isFullScreenTakeover(_ frame: CGRect, covering displayFrame: CGRect,
                                     visibleFrame: CGRect) -> Bool {
        Self.covers(frame, displayFrame) || Self.covers(frame, visibleFrame)
    }

    /// True when a frame reaches past every edge of another, give or take
    /// the rounding of a zoom animation.
    static func covers(_ frame: CGRect, _ area: CGRect) -> Bool {
        frame.minX <= area.minX + 2
            && frame.minY <= area.minY + 2
            && frame.maxX >= area.maxX - 2
            && frame.maxY >= area.maxY - 2
    }
}

/// What one poll saw: the windows standing now, and what changed since the
/// previous one. A window that appeared counts as moved, with no previous
/// frame to leave anything on.
struct WindowPoll {
    /// The order from the window server, frontmost first.
    let standing: [WindowSurface]
    let moved: [(surface: WindowSurface, previous: CGRect?)]
    let gone: [WindowSurface]
}

/// Diffs two lists of windows, newest wins: the pure half of the observer,
/// so the change detection can be tested without a window server.
enum WindowDiff {
    static func poll(previous: [WindowSurface], current: [WindowSurface]) -> WindowPoll {
        let before = Dictionary(uniqueKeysWithValues: previous.map { ($0.id, $0) })
        let after = Dictionary(uniqueKeysWithValues: current.map { ($0.id, $0) })
        var moved: [(WindowSurface, CGRect?)] = []
        for surface in current {
            guard let old = before[surface.id] else {
                moved.append((surface, nil))
                continue
            }
            if old.frame != surface.frame { moved.append((surface, old.frame)) }
        }
        let gone = previous.filter { after[$0.id] == nil }
        return WindowPoll(standing: current, moved: moved, gone: gone)
    }
}

/// Keeps one window-server read in flight while the overlay uses the last
/// snapshot. The public methods and change callbacks run on the main queue.
final class WindowObserver {
    /// One read every half second. The window server round trip holds the
    /// connection lock that the animation's Core Animation commits need,
    /// and a sample of the running app showed the main thread queued
    /// behind the pollers for a fifth of its time: that is what stuttered
    /// the snow. Half a second still lets a roof follow a dragged window
    /// closely, and the decorations share one observer (see MiaouApp), so
    /// a poll costs one round trip instead of one per client.
    static let pollInterval: TimeInterval = 0.5

    private(set) var standing: [WindowSurface]?
    /// Utility, not user initiated: a read parses a whole window list, and
    /// that parsing must not compete with the animation's frames.
    private let reader = DispatchQueue(label: "miaou.window-observer", qos: .utility)
    private var nextPoll: TimeInterval = 0
    private var isReading = false
    private var generation = 0
    private let read: () -> [WindowSurface]?
    /// Everyone who wants the changes, notified on the main queue.
    private var subscribers: [(WindowPoll) -> Void] = []

    init(read: @escaping () -> [WindowSurface]? = WindowObserver.read) {
        self.read = read
    }

    func subscribe(_ onChange: @escaping (WindowPoll) -> Void) {
        subscribers.append(onChange)
    }

    func poll(now: TimeInterval) {
        guard !isReading, now >= nextPoll else { return }
        isReading = true
        nextPoll = now + Self.pollInterval
        let requestGeneration = generation
        reader.async { [weak self, read] in
            let current = read()
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.isReading = false
                guard self.generation == requestGeneration, let current,
                      self.standing != current else { return }
                let changes = WindowDiff.poll(previous: self.standing ?? [], current: current)
                self.standing = current
                for subscriber in self.subscribers { subscriber(changes) }
            }
        }
    }

    /// Discard the current snapshot and any read made for the previous Space
    /// or display arrangement. A read already in flight still finishes first.
    func reset() {
        generation &+= 1
        standing = nil
        nextPoll = 0
    }

    /// The windows of every other app that are on screen now, in AppKit
    /// global coordinates. The desktop and the menu bar are excluded, and
    /// so is anything too small to carry anything on its roof: the window
    /// list is full of zero-size helper windows.
    ///
    /// The exclusions use geometry and ownership, which are available even
    /// when macOS withholds window titles from this process.
    static func read() -> [WindowSurface]? {
        let ownPID = ProcessInfo.processInfo.processIdentifier
        // The window server measures from the top-left corner of the primary
        // display, AppKit from its bottom-left: one flip converts between
        // the two, across every display of the layout.
        let flip = CGDisplayBounds(CGMainDisplayID()).height
        // Keep each display's horizontal span as well as its top edge:
        // neighboring displays can have the same top but different widths.
        var displayCount: UInt32 = 0
        CGGetActiveDisplayList(0, nil, &displayCount)
        var displayIDs = [CGDirectDisplayID](repeating: 0, count: Int(displayCount))
        CGGetActiveDisplayList(displayCount, &displayIDs, &displayCount)
        let displays = displayIDs.prefix(Int(displayCount)).map(CGDisplayBounds)
        guard let list = CGWindowListCopyWindowInfo(
            [.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID
        ) as? [[String: Any]] else { return nil }
        var surfaces: [WindowSurface] = []
        var overlays: [CGRect] = []
        var candidates: [(info: [String: Any], frame: CGRect, number: Int)] = []
        for info in list {
            guard let number = info[kCGWindowNumber as String] as? Int,
                  let layer = info[kCGWindowLayer as String] as? Int, layer == 0,
                  let pid = info[kCGWindowOwnerPID as String] as? Int, pid != ownPID,
                  let bounds = info[kCGWindowBounds as String] as? [String: Any],
                  let x = bounds["X"] as? CGFloat, let y = bounds["Y"] as? CGFloat,
                  let width = bounds["Width"] as? CGFloat,
                  let height = bounds["Height"] as? CGFloat,
                  width > 0, height > 0
            else { continue }
            let frame = CGRect(x: x, y: y, width: width, height: height)
            // Stage Manager is run by the window manager itself: it pins a
            // blocking window over each staged app, whatever that window is
            // called. Anything it covers exactly is a tilted thumbnail, not
            // a surface at the frame it reports.
            if info[kCGWindowOwnerName as String] as? String == "WindowManager" {
                overlays.append(frame)
                continue
            }
            let alpha = info[kCGWindowAlpha as String] as? CGFloat ?? 1
            guard alpha > 0, frame.width >= 20, frame.height >= 20 else { continue }
            candidates.append((info, frame, number))
        }
        // The on-screen list is front-to-back. Keep that order for clients
        // that need to tell whether an edge is hidden behind another window.
        for (info, frame, number) in candidates {
            guard !Self.isStaged(frame, overlays: overlays),
                  !Self.isTopOverlay(frame, on: displays) else { continue }
            let surface = WindowSurface(
                id: CGWindowID(number),
                frame: CGRect(x: frame.minX, y: flip - frame.maxY,
                              width: frame.width, height: frame.height),
                owner: info[kCGWindowOwnerName as String] as? String ?? "",
                title: info[kCGWindowName as String] as? String
            )
            surfaces.append(surface)
        }
        return surfaces
    }

    /// True when the window server covers this frame with a Stage Manager
    /// blocking window: the window is a staged thumbnail, not a surface at
    /// the frame it reports.
    static func isStaged(_ frame: CGRect, overlays: [CGRect]) -> Bool {
        overlays.contains(frame)
    }

    /// True when a window hugs the top edge of a display without spanning
    /// it: a document window cannot sit there, the menu bar would swallow
    /// its title bar. What sits there is an overlay, like the notch
    /// companion, and snow on it would read as snow on the menu bar.
    static func isTopOverlay(_ frame: CGRect, on displays: [CGRect]) -> Bool {
        for display in displays where abs(frame.minY - display.minY) < 0.5 {
            if frame.minX >= display.minX, frame.maxX <= display.maxX,
               frame.width < display.width * 0.9 {
                return true
            }
        }
        return false
    }
}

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

/// What one poll saw: the windows standing now, and what changed since the
/// previous one. A window that appeared counts as moved, with no previous
/// frame to leave anything on.
struct WindowPoll {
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

/// Reads the windows of other apps a few times per second. Polling, not
/// events: a drag is only visible while it happens, and the accessibility
/// notifications arrive once it is over anyway.
final class WindowObserver {
    /// Seconds between two reads. A window drag reads as movement at this
    /// rate, and the read costs well under a millisecond.
    static let pollInterval: TimeInterval = 0.2

    private(set) var standing: [WindowSurface] = []
    private var nextPoll: TimeInterval = 0
    private let excludes: (WindowSurface) -> Bool

    /// The windows this observer must ignore, beyond the observer's own
    /// process: overlays that must not read as roofs, for instance.
    init(excludes: @escaping (WindowSurface) -> Bool = { _ in false }) {
        self.excludes = excludes
    }

    /// The changes since the previous poll, nil when the interval has not
    /// elapsed yet and the answer would be the same.
    func poll(now: TimeInterval = ProcessInfo.processInfo.systemUptime) -> WindowPoll? {
        guard now >= nextPoll else { return nil }
        nextPoll = now + Self.pollInterval
        let current = Self.read(excluding: excludes)
        let changes = WindowDiff.poll(previous: standing, current: current)
        standing = current
        return changes
    }

    /// The windows of every other app that are on screen now, in AppKit
    /// global coordinates. The desktop and the menu bar are excluded, and
    /// so is anything too small to carry anything on its roof: the window
    /// list is full of zero-size helper windows.
    ///
    /// Nothing here reads a window's title: macOS hides window names from a
    /// process without the screen recording permission, and the exclusions
    /// must hold without it. Both work on geometry and ownership, which the
    /// window server always reports.
    static func read(excluding: (WindowSurface) -> Bool) -> [WindowSurface] {
        let ownPID = ProcessInfo.processInfo.processIdentifier
        // The window server measures from the top-left corner of the primary
        // display, AppKit from its bottom-left: one flip converts between
        // the two, across every display of the layout.
        let flip = CGDisplayBounds(CGMainDisplayID()).height
        // The top edge of each display, in the window server's own
        // coordinates, and the display's width: what tells an overlay that
        // hugs the top of the screen from a window that merely stands there.
        var displayCount: UInt32 = 0
        CGGetActiveDisplayList(0, nil, &displayCount)
        var displayIDs = [CGDirectDisplayID](repeating: 0, count: Int(displayCount))
        CGGetActiveDisplayList(displayCount, &displayIDs, &displayCount)
        let tops = displayIDs.map { id -> (minY: CGFloat, width: CGFloat) in
            let bounds = CGDisplayBounds(id)
            return (bounds.minY, bounds.width)
        }
        guard let list = CGWindowListCopyWindowInfo(
            [.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID
        ) as? [[String: Any]] else { return [] }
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
            guard frame.width >= 20, frame.height >= 20 else { continue }
            candidates.append((info, frame, number))
        }
        for (info, frame, number) in candidates {
            guard !Self.isStaged(frame, overlays: overlays),
                  !Self.isTopOverlay(frame, on: tops) else { continue }
            let surface = WindowSurface(
                id: CGWindowID(number),
                frame: CGRect(x: frame.minX, y: flip - frame.maxY,
                              width: frame.width, height: frame.height),
                owner: info[kCGWindowOwnerName as String] as? String ?? "",
                title: info[kCGWindowName as String] as? String
            )
            guard !excluding(surface) else { continue }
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
    static func isTopOverlay(_ frame: CGRect,
                             on tops: [(minY: CGFloat, width: CGFloat)]) -> Bool {
        for top in tops where abs(frame.minY - top.minY) < 0.5 {
            if frame.width < top.width * 0.9 { return true }
        }
        return false
    }
}

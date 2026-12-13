import XCTest
@testable import Miaou

/// The window observer's diff is pure: these tests pin the change detection
/// without a window server, from synthetic surfaces only.
final class WindowObserverTests: XCTestCase {
    private func surface(_ id: CGWindowID, _ frame: CGRect,
                        owner: String = "App", title: String? = "Doc") -> WindowSurface {
        WindowSurface(id: id, frame: frame, owner: owner, title: title)
    }

    func testTheWindowReadRunsOffMainAndPublishesOnMain() {
        let window = surface(1, CGRect(x: 100, y: 100, width: 800, height: 600))
        let published = expectation(description: "Window snapshot published")
        let observer = WindowObserver {
            XCTAssertFalse(Thread.isMainThread)
            return [window]
        }
        observer.poll(now: 1) { poll in
            XCTAssertTrue(Thread.isMainThread)
            XCTAssertEqual(poll.standing, [window])
            published.fulfill()
        }
        XCTAssertNil(observer.standing)
        wait(for: [published], timeout: 1)
        XCTAssertEqual(observer.standing, [window])
    }

    func testANewWindowCountsAsMovedWithoutAPreviousFrame() {
        let slack = surface(1, CGRect(x: 0, y: 0, width: 800, height: 600))
        let poll = WindowDiff.poll(previous: [], current: [slack])
        XCTAssertEqual(poll.standing, [slack])
        XCTAssertEqual(poll.moved.map { $0.surface.id }, [1])
        XCTAssertNil(poll.moved.first?.previous)
        XCTAssertTrue(poll.gone.isEmpty)
    }

    func testAWindowThatStandsStillReportsNothing() {
        let zen = surface(7, CGRect(x: -1094, y: 41, width: 1352, height: 1068))
        let poll = WindowDiff.poll(previous: [zen], current: [zen])
        XCTAssertEqual(poll.standing, [zen])
        XCTAssertTrue(poll.moved.isEmpty)
        XCTAssertTrue(poll.gone.isEmpty)
    }

    func testAMovedWindowCarriesItsPreviousFrame() {
        let cadencr = surface(3, CGRect(x: 188, y: 41, width: 1352, height: 1068))
        let elsewhere = surface(3, CGRect(x: 400, y: 200, width: 1352, height: 1068))
        let poll = WindowDiff.poll(previous: [cadencr], current: [elsewhere])
        XCTAssertEqual(poll.moved.count, 1)
        XCTAssertEqual(poll.moved.first?.previous, cadencr.frame)
        XCTAssertEqual(poll.moved.first?.surface.frame, elsewhere.frame)
    }

    func testAResizedWindowCountsAsMoved() {
        let window = surface(5, CGRect(x: 0, y: 0, width: 800, height: 600))
        let resized = surface(5, CGRect(x: 0, y: 0, width: 400, height: 600))
        let poll = WindowDiff.poll(previous: [window], current: [resized])
        XCTAssertEqual(poll.moved.map { $0.surface.id }, [5])
    }

    func testAClosedWindowIsGoneButNeverMoved() {
        let slack = surface(2, CGRect(x: 0, y: 0, width: 800, height: 600))
        let poll = WindowDiff.poll(previous: [slack], current: [])
        XCTAssertEqual(poll.gone.map { $0.id }, [2])
        XCTAssertTrue(poll.moved.isEmpty)
    }

    func testAPollMergesMovesAndDisappearances() {
        let stays = surface(1, CGRect(x: 0, y: 0, width: 100, height: 100))
        let moving = surface(2, CGRect(x: 0, y: 0, width: 100, height: 100))
        let moved = surface(2, CGRect(x: 10, y: 0, width: 100, height: 100))
        let leaving = surface(3, CGRect(x: 0, y: 0, width: 100, height: 100))
        let appearing = surface(4, CGRect(x: 0, y: 0, width: 100, height: 100))
        let poll = WindowDiff.poll(previous: [stays, moving, leaving],
                                   current: [stays, moved, appearing])
        XCTAssertEqual(poll.standing.map { $0.id }.sorted(), [1, 2, 4])
        XCTAssertEqual(poll.moved.map { $0.surface.id }.sorted(), [2, 4])
        XCTAssertEqual(poll.gone.map { $0.id }, [3])
    }

    /// Stage Manager pins a blocking overlay over each staged window: any
    /// window the window server covers that way is a tilted thumbnail, not
    /// a surface at the frame it reports.
    func testAWindowCoveredByAStageManagerOverlayIsStaged() {
        let staged = CGRect(x: 15, y: 221, width: 130, height: 173)
        let beside = CGRect(x: 15, y: 221, width: 131, height: 173)
        let overlays = [staged]
        XCTAssertTrue(WindowObserver.isStaged(staged, overlays: overlays))
        XCTAssertFalse(WindowObserver.isStaged(beside, overlays: overlays))
        XCTAssertFalse(WindowObserver.isStaged(staged, overlays: []))
    }

    /// A full-screen window covers its display end to end: a video or a
    /// whole app takes the display over, and the decorations stay away. A
    /// maximised window does not: it stops short of the menu bar.
    func testOnlyAWindowCoveringTheDisplayIsAFullScreenTakeover() {
        let display = CGRect(x: 0, y: 0, width: 1728, height: 1117)
        XCTAssertTrue(WindowObserver.isFullScreenTakeover(
            CGRect(x: 0, y: 0, width: 1728, height: 1117), covering: display))
        XCTAssertTrue(WindowObserver.isFullScreenTakeover(
            CGRect(x: -4, y: 2, width: 1736, height: 1120), covering: display),
                      "a shade wider still covers it")
        XCTAssertFalse(WindowObserver.isFullScreenTakeover(
            CGRect(x: 0, y: 41, width: 1728, height: 1076), covering: display),
                       "a maximised window stops short of the menu bar")
        XCTAssertFalse(WindowObserver.isFullScreenTakeover(
            CGRect(x: 188, y: 41, width: 1352, height: 1068), covering: display),
                       "an ordinary window leaves room")
        XCTAssertFalse(WindowObserver.isFullScreenTakeover(
            CGRect(x: 0, y: 0, width: 864, height: 558), covering: display),
                       "a quarter of the screen is not a takeover")
    }

    /// A document window cannot hug the top edge of a display without
    /// spanning it: the menu bar would swallow its title bar. What sits
    /// there is an overlay, and a full-screen window still spans the
    /// display, so it keeps its roof.
    func testAWindowHuggingTheTopEdgeWithoutSpanningItIsAnOverlay() {
        let display = CGRect(x: 0, y: 0, width: 1728, height: 1117)
        let notch = CGRect(x: 504, y: 0, width: 720, height: 620)
        let document = CGRect(x: 188, y: 41, width: 1352, height: 1068)
        XCTAssertTrue(WindowObserver.isTopOverlay(notch, on: [display]))
        XCTAssertFalse(WindowObserver.isTopOverlay(display, on: [display]))
        XCTAssertFalse(WindowObserver.isTopOverlay(document, on: [display]))
        XCTAssertFalse(WindowObserver.isTopOverlay(notch, on: []))
    }

    func testFullscreenOnANarrowerNeighboringDisplayKeepsItsSurface() {
        let primary = CGRect(x: 0, y: 0, width: 1920, height: 1080)
        let secondary = CGRect(x: -1024, y: 0, width: 1024, height: 768)
        XCTAssertFalse(WindowObserver.isTopOverlay(secondary, on: [primary, secondary]))
    }
}

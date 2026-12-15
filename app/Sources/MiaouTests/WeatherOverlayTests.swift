import AppKit
import XCTest
@testable import Miaou

/// The overlay is driven by timers and a display link, and paused on screen
/// sleep. Nothing guarantees that the wake notification reaches us, so the
/// overlay re-arms itself when frames stop: these tests pin when it may.
final class WeatherOverlayTests: XCTestCase {
    func testAStalledDriverIsOnlyRearmedWhileTheOverlayIsVisible() {
        let now: TimeInterval = 1_000
        let stalled = SnowController.driverIsStalled
        XCTAssertTrue(stalled(now - 10, now, true, true))
        // Frames land, so the driver is alive.
        XCTAssertFalse(stalled(now - 0.5, now, true, true))
        // The threshold itself is not a stall.
        XCTAssertFalse(stalled(now - SnowController.driverStallDelay, now, true, true))
        // Screens asleep: no driver is the expected state.
        XCTAssertFalse(stalled(now - 10, now, false, true))
        // No overlay: nothing to drive.
        XCTAssertFalse(stalled(now - 10, now, true, false))
    }

    /// The health check must not race the link watchdog: a fresh link gets
    /// less time to deliver than a driver gets to be declared stalled.
    func testTheDriverCheckLeavesTheLinkWatchdogTimeToProveItself() {
        XCTAssertGreaterThan(SnowController.driverStallDelay,
                             SnowController.linkWatchdogDelay)
        XCTAssertLessThan(SnowController.driverCheckInterval,
                          SnowController.driverStallDelay)
    }
}

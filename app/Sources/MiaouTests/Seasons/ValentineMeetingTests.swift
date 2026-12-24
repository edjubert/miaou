import XCTest
@testable import Miaou

final class ValentineMeetingTests: XCTestCase {
    func testCupidShootsOncePerApproachThenReloadsAfterTheCatsSeparate() {
        var meeting = ValentineMeeting()
        XCTAssertEqual(meeting.update(at: 1, isAvailable: true, didMeet: false, isSeparated: true), .walk)
        XCTAssertEqual(meeting.update(at: 2, isAvailable: true, didMeet: false, isSeparated: true,
                                      isInArrowRange: true), .shoot)
        XCTAssertTrue(meeting.hasShot)
        XCTAssertEqual(meeting.update(at: 3, isAvailable: true, didMeet: false, isSeparated: true,
                                      isInArrowRange: true), .walk)
        XCTAssertEqual(meeting.update(at: 4, isAvailable: true, didMeet: true, isSeparated: false,
                                      isInArrowRange: true), .kiss(progress: 0, emitHearts: true))
        XCTAssertEqual(meeting.update(at: 14, isAvailable: true, didMeet: false, isSeparated: false,
                                      isInArrowRange: true), .depart)
        XCTAssertTrue(meeting.hasShot)
        XCTAssertEqual(meeting.update(at: 15, isAvailable: true, didMeet: false, isSeparated: true), .walk)
        XCTAssertFalse(meeting.hasShot)
        XCTAssertEqual(meeting.update(at: 16, isAvailable: true, didMeet: false, isSeparated: true,
                                      isInArrowRange: true), .shoot)
    }

    func testArrowFollowsTheGuestAndClearsAtImpact() throws {
        let start = CGPoint(x: 200, y: 17)
        let initialTarget = CGPoint(x: 145, y: 23)
        let screen = CGRect(x: 0, y: 0, width: 400, height: 200)
        let arrow = CupidArrow(from: start, toward: initialTarget, cell: 6, within: screen, at: 0)
        let fired = try XCTUnwrap(arrow.sprite(at: 0, aimedAt: initialTarget))
        XCTAssertEqual(fired.tip, start)
        XCTAssertGreaterThan(fired.angle, .pi / 2)
        XCTAssertEqual(fired.bounds.minY, screen.minY)
        let towardMovingGuest = try XCTUnwrap(arrow.sprite(at: CupidArrow.duration / 2,
                                                           aimedAt: CGPoint(x: 160, y: 23)))
        XCTAssertEqual(towardMovingGuest.tip, CGPoint(x: 180, y: 20))
        XCTAssertEqual(towardMovingGuest.bounds, fired.bounds)
        XCTAssertNil(arrow.sprite(at: CupidArrow.duration, aimedAt: initialTarget))
    }

    func testGuestEmitsHeartsFromImpactUntilTheKissBegins() {
        var meeting = ValentineMeeting()
        XCTAssertEqual(meeting.update(at: 1, isAvailable: true, didMeet: false, isSeparated: true,
                                      isInArrowRange: true), .shoot)
        XCTAssertFalse(meeting.shouldEmitGuestHeart(at: 1))

        meeting.recordArrowHit(at: 1.25)
        XCTAssertTrue(meeting.shouldEmitGuestHeart(at: 1.25))
        XCTAssertFalse(meeting.shouldEmitGuestHeart(at: 1.5))
        XCTAssertTrue(meeting.shouldEmitGuestHeart(at: 1.7))
        XCTAssertTrue(meeting.shouldEmitGuestHeart(at: 3))
        XCTAssertFalse(meeting.shouldEmitGuestHeart(at: 3))

        XCTAssertEqual(meeting.update(at: 3.5, isAvailable: true, didMeet: true, isSeparated: false,
                                      isInArrowRange: true), .kiss(progress: 0, emitHearts: true))
        meeting.recordArrowHit(at: 3.5)
        XCTAssertFalse(meeting.shouldEmitGuestHeart(at: 3.5))
        XCTAssertEqual(meeting.update(at: 13.5, isAvailable: true, didMeet: false, isSeparated: false),
                       .depart)
        XCTAssertFalse(meeting.shouldEmitGuestHeart(at: 13.5))
        XCTAssertEqual(meeting.update(at: 14, isAvailable: true, didMeet: false, isSeparated: true), .walk)
        XCTAssertEqual(meeting.update(at: 15, isAvailable: true, didMeet: false, isSeparated: true,
                                      isInArrowRange: true), .shoot)
        XCTAssertFalse(meeting.shouldEmitGuestHeart(at: 15))
    }

    func testGuestHeartsResetWhenAnApproachIsInterrupted() {
        for isAvailable in [true, false] {
            var meeting = ValentineMeeting()
            XCTAssertEqual(meeting.update(at: 1, isAvailable: true, didMeet: false, isSeparated: true,
                                          isInArrowRange: true), .shoot)
            meeting.recordArrowHit(at: 1.25)
            XCTAssertTrue(meeting.shouldEmitGuestHeart(at: 1.25))
            XCTAssertEqual(meeting.update(at: 2, isAvailable: isAvailable, didMeet: false,
                                          isSeparated: true), .walk)
            XCTAssertFalse(meeting.shouldEmitGuestHeart(at: 2))
        }
    }

    func testCatsLiftAndReturnToTheGroundWithinTheTenSecondPause() {
        XCTAssertEqual(ValentineMeeting.liftFraction(at: 0), 0)
        XCTAssertEqual(ValentineMeeting.liftFraction(at: 0.125), 0.5)
        XCTAssertEqual(ValentineMeeting.liftFraction(at: 0.25), 1)
        XCTAssertEqual(ValentineMeeting.liftFraction(at: 9.75), 1)
        XCTAssertEqual(ValentineMeeting.liftFraction(at: 9.875), 0.5)
        XCTAssertEqual(ValentineMeeting.liftFraction(at: 10), 0)
    }

    func testACloseEncounterStopsTheCatsForTenSecondsAndPulsesOncePerSecond() {
        var meeting = ValentineMeeting()
        XCTAssertEqual(meeting.update(at: 29, isAvailable: true, didMeet: false, isSeparated: true),
                       .walk)

        for second in 0..<10 {
            let elapsed = TimeInterval(second)
            XCTAssertEqual(meeting.update(at: 30 + elapsed, isAvailable: true, didMeet: second == 0,
                                          isSeparated: false),
                           .kiss(progress: elapsed, emitHearts: true))
            XCTAssertEqual(meeting.update(at: 30 + elapsed + 0.5, isAvailable: true, didMeet: false,
                                          isSeparated: false),
                           .kiss(progress: elapsed + 0.5, emitHearts: false))
        }
        XCTAssertEqual(meeting.update(at: 40, isAvailable: true, didMeet: true, isSeparated: false),
                       .depart)
    }

    func testDepartureDoesNotRestartTheKissUntilTheCatsHaveSeparated() {
        var meeting = ValentineMeeting()
        XCTAssertEqual(meeting.update(at: 1, isAvailable: true, didMeet: true, isSeparated: false),
                       .kiss(progress: 0, emitHearts: true))
        XCTAssertEqual(meeting.update(at: 12, isAvailable: true, didMeet: true, isSeparated: false),
                       .depart)
        XCTAssertEqual(meeting.update(at: 13, isAvailable: true, didMeet: true, isSeparated: false),
                       .walk)
        XCTAssertEqual(meeting.update(at: 14, isAvailable: true, didMeet: false, isSeparated: true),
                       .walk)
        XCTAssertEqual(meeting.update(at: 20, isAvailable: true, didMeet: true, isSeparated: false),
                       .kiss(progress: 0, emitHearts: true))
    }

    func testInterruptionCancelsTheKissAndRequiresSeparation() {
        var meeting = ValentineMeeting()
        XCTAssertEqual(meeting.update(at: 1, isAvailable: false, didMeet: true, isSeparated: false),
                       .walk)
        XCTAssertEqual(meeting.update(at: 2, isAvailable: true, didMeet: true, isSeparated: false),
                       .kiss(progress: 0, emitHearts: true))
        XCTAssertEqual(meeting.update(at: 3, isAvailable: false, didMeet: true, isSeparated: false),
                       .depart)
        XCTAssertEqual(meeting.update(at: 4, isAvailable: true, didMeet: true, isSeparated: false),
                       .walk)
        XCTAssertEqual(meeting.update(at: 5, isAvailable: true, didMeet: false, isSeparated: true),
                       .walk)
        XCTAssertEqual(meeting.update(at: 6, isAvailable: true, didMeet: true, isSeparated: false),
                       .kiss(progress: 0, emitHearts: true))
    }

    func testLateFramesSkipMissedHearts() {
        var meeting = ValentineMeeting()
        XCTAssertEqual(meeting.update(at: 10, isAvailable: true, didMeet: true, isSeparated: false),
                       .kiss(progress: 0, emitHearts: true))
        XCTAssertEqual(meeting.update(at: 13.25, isAvailable: true, didMeet: false, isSeparated: false),
                       .kiss(progress: 3.25, emitHearts: true))
        XCTAssertEqual(meeting.update(at: 13.5, isAvailable: true, didMeet: false, isSeparated: false),
                       .kiss(progress: 3.5, emitHearts: false))
        XCTAssertEqual(meeting.update(at: 14, isAvailable: true, didMeet: false, isSeparated: false),
                       .kiss(progress: 4, emitHearts: true))
    }
}

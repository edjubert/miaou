import Foundation

/// One encounter on one display. The desktop pet supplies the geometry and
/// drives the timing with its monotonic animation clock.
struct ValentineMeeting {
    private static let duration: TimeInterval = 10
    private static let liftDuration: TimeInterval = 0.25
    private static let guestHeartInterval: TimeInterval = 0.42

    static func liftFraction(at progress: TimeInterval) -> CGFloat {
        let fraction = min(max(min(progress, duration - progress), 0) / liftDuration, 1)
        return CGFloat(fraction * fraction * (3 - 2 * fraction))
    }

    enum Action: Equatable {
        case walk
        case shoot
        /// Progress in seconds since the cats stopped.
        case kiss(progress: TimeInterval, emitHearts: Bool)
        case depart
    }

    private enum Phase {
        case approaching
        case kissing(startedAt: TimeInterval, lastPulse: Int)
        case separating
    }

    private var phase: Phase = .approaching
    private(set) var hasShot = false
    private var nextGuestHeart: TimeInterval?

    mutating func recordArrowHit(at now: TimeInterval) {
        guard case .approaching = phase, hasShot, nextGuestHeart == nil else { return }
        nextGuestHeart = now
    }

    mutating func shouldEmitGuestHeart(at now: TimeInterval) -> Bool {
        guard let nextGuestHeart, now >= nextGuestHeart else { return false }
        self.nextGuestHeart = now + Self.guestHeartInterval
        return true
    }

    mutating func update(at now: TimeInterval, isAvailable: Bool, didMeet: Bool,
                         isSeparated: Bool, isInArrowRange: Bool = false) -> Action {
        guard isAvailable else {
            if case .kissing = phase {
                phase = .separating
                return .depart
            }
            if case .approaching = phase { resetShot() }
            return .walk
        }

        switch phase {
        case .approaching:
            if didMeet {
                nextGuestHeart = nil
                phase = .kissing(startedAt: now, lastPulse: 0)
                return .kiss(progress: 0, emitHearts: true)
            }
            if !isInArrowRange {
                resetShot()
                return .walk
            }
            guard !hasShot else { return .walk }
            hasShot = true
            return .shoot
        case let .kissing(startedAt, lastPulse):
            let progress = now - startedAt
            guard progress < Self.duration else {
                phase = .separating
                return .depart
            }
            // At most one pulse per frame, even when a frame arrives late.
            let pulse = Int(progress)
            let emitHearts = pulse > lastPulse
            if emitHearts {
                phase = .kissing(startedAt: startedAt, lastPulse: pulse)
            }
            return .kiss(progress: progress, emitHearts: emitHearts)
        case .separating:
            if isSeparated {
                phase = .approaching
                resetShot()
            }
            return .walk
        }
    }

    private mutating func resetShot() {
        hasShot = false
        nextGuestHeart = nil
    }
}

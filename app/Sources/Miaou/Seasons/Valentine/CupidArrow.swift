import Foundation

struct CupidArrow {
    static let duration: TimeInterval = 0.24

    struct Sprite {
        let tip: CGPoint
        let angle: CGFloat
        let cell: CGFloat
        let bounds: CGRect
    }

    private let origin: CGPoint
    private let cell: CGFloat
    private let startedAt: TimeInterval
    private let bounds: CGRect

    init(from origin: CGPoint, toward target: CGPoint, cell: CGFloat, within display: CGRect,
         at now: TimeInterval) {
        self.origin = origin
        self.cell = cell
        startedAt = now
        // Keep the overlay still throughout the flight, including the tail of the arrow.
        let travel = CGRect(x: min(origin.x, target.x), y: min(origin.y, target.y),
                            width: abs(target.x - origin.x), height: abs(target.y - origin.y))
        bounds = travel.insetBy(dx: -5 * cell, dy: -5 * cell).integral.intersection(display)
    }

    func sprite(at now: TimeInterval, aimedAt target: CGPoint) -> Sprite? {
        let elapsed = now - startedAt
        guard elapsed < Self.duration else { return nil }
        let progress = CGFloat(max(elapsed, 0) / Self.duration)
        let dx = target.x - origin.x
        let dy = target.y - origin.y
        let tip = CGPoint(x: origin.x + dx * progress, y: origin.y + dy * progress)
        return Sprite(tip: tip, angle: atan2(dy, dx), cell: cell, bounds: bounds)
    }
}

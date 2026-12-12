import CoreGraphics

/// Santa's sleigh, crossing the screen at Christmas when the desktop changes:
/// it comes in from one edge or the other, at random, two reindeer ahead of it
/// and its runners on the snow, and clears the bank where it passes. It
/// replaces the bank sinking away, which is what a desktop switch does to the
/// snow the rest of the winter.
///
/// It is as pure as `Beach.Wave`: a position, a way, a pace. What the picture
/// is made of follows from that, and the field only asks it for the stretch of
/// bank its runner crosses each frame.
struct Sleigh: Equatable {
    /// Where the tip of the leading runner is, across the view: the part of the
    /// sleigh that clears the bank.
    var front: CGFloat
    /// +1 goes to the right, -1 to the left.
    let heading: CGFloat
    /// Points a second: the runner crosses the width of the screen in
    /// `crossing` seconds.
    let pace: CGFloat
    /// How high the cat stands on this screen, in points: the unit the sleigh
    /// is drawn in.
    let petHeight: CGFloat

    /// Seconds the runner takes to cross the screen.
    static let crossing: CGFloat = 2.6
    /// The team ahead of the runner, and the sleigh and the sparks it leaves
    /// behind it, in cat heights: all of it is off the screen when the sleigh
    /// comes in and when it is gone.
    static let teamLength: CGFloat = 3.4
    static let sleighLength: CGFloat = 2.7
    /// How far outside the screen it starts and ends, so that none of it is
    /// seen to appear or vanish on the last pixel.
    static let margin: CGFloat = 12

    /// How far the reindeer run ahead of the runner, and how far the sleigh
    /// trails behind it, in points.
    var lead: CGFloat { petHeight * Self.teamLength }
    var tail: CGFloat { petHeight * Self.sleighLength }

    /// A sleigh about to come in on a screen of `size`, for a cat of
    /// `petHeight`, all of it outside the edge it comes from.
    init(heading: CGFloat, in size: CGSize, petHeight: CGFloat) {
        let way: CGFloat = heading >= 0 ? 1 : -1
        self.heading = way
        self.petHeight = petHeight
        pace = size.width / Self.crossing
        front = Self.entry(heading: way, in: size, petHeight: petHeight)
    }

    /// The runner moves on.
    mutating func advance(by dt: CGFloat) {
        front += heading * pace * dt
    }

    /// Where the runner stands when the sleigh comes in: heading right, the
    /// nose of the first reindeer is the first of it to show, and it must
    /// still be off the left edge.
    private static func entry(heading: CGFloat, in size: CGSize, petHeight: CGFloat) -> CGFloat {
        let lead = petHeight * teamLength + margin
        return heading > 0 ? -lead : size.width + lead
    }

    /// How far the runner has gone since the sleigh came in, in points. The
    /// gallop of the team and the drift of the sparks are timed by it, so they
    /// keep to the ground however fast the sleigh crosses.
    func run(in size: CGSize) -> CGFloat {
        abs(front - Self.entry(heading: heading, in: size, petHeight: petHeight))
    }

    /// True once the whole of it is past the far edge.
    func isGone(in size: CGSize) -> Bool {
        heading > 0 ? front - tail > size.width + Self.margin : front + tail < -Self.margin
    }

    /// The stretch of bank the runner crosses this frame, from the floor to
    /// the top of the view, a margin wider than a frame's travel so nothing
    /// slips between two frames of a sleigh that fast.
    func swept(by dt: CGFloat, in size: CGSize) -> CGRect {
        let reach = pace * max(dt, 0.01) + 8
        let left = heading > 0 ? front - reach : front
        return CGRect(x: left, y: 0, width: reach, height: size.height)
    }
}

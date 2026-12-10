import AppKit

/// The two tones a decoration uses: its main colour and its pale trim.
enum DecorationTone {
    case accent
    case light
}

/// One dot of a decoration, on the pet's own grid.
struct DecorationDot {
    let col: Int
    let row: Int
    let tone: DecorationTone
}

/// Where a decoration hangs: the crown of the head, its middle column, and the
/// row the pet stands on.
struct DecorationAnchor {
    let headRow: Int
    let headCol: Int
    /// Bottom row of the reference pose, which the skis sit under, and the
    /// columns the pet stands on.
    let feetRow: Int
    let feetLeft: Int
    let feetRight: Int
}

/// What the cat can wear. A decoration may grow above the crown (a hat, a
/// hood) and below the paws (skis), and the crop it needs grows with it.
enum PetDecoration: String, CaseIterable {
    case none
    case santaHat
    case skiGear

    /// Rows added above the crown of the head.
    var rise: Int {
        switch self {
        case .none: return 0
        case .santaHat: return SantaHat.rise
        case .skiGear: return SkiGear.rise
        }
    }

    /// Rows added below the bar crop, for whatever sits under the paws.
    var drop: Int {
        switch self {
        case .none, .santaHat: return 0
        case .skiGear: return SkiGear.drop
        }
    }

    func dots(anchor: DecorationAnchor) -> [DecorationDot] {
        switch self {
        case .none:
            return []
        case .santaHat:
            return SantaHat.dots(crownRow: anchor.headRow, crownCol: anchor.headCol).map {
                DecorationDot(col: $0.col, row: $0.row,
                              tone: $0.tone == .felt ? .accent : .light)
            }
        case .skiGear:
            return SkiGear.dots(anchor: anchor)
        }
    }

    /// Colour of one tone, in the pet's colour mode.
    func color(_ tone: DecorationTone, colored: Bool) -> NSColor {
        switch self {
        case .none:
            return .clear
        case .santaHat:
            return SantaHat.color(tone == .accent ? .felt : .trim, colored: colored)
        case .skiGear:
            // Cold knit and ice, so the winter gear reads against the gold
            // and red of the cat itself.
            switch tone {
            case .accent:
                return colored ? NSColor(red: 0.18, green: 0.33, blue: 0.52, alpha: 1)
                               : NSColor(white: 0.42, alpha: 1)
            case .light:
                return NSColor(white: 0.96, alpha: 1)
            }
        }
    }
}

/// Winter gear: ski goggles on the eyes, and two skis carried upright on the
/// shoulder. Nothing hangs under the paws: the pet stands on the screen's
/// bottom edge, so anything below it would be off screen.
enum SkiGear {
    /// Skis are long: the tips stand four rows above the crown.
    static let rise = 4
    static let drop = 0

    /// Both glyphs keep their eyes four rows under the crown.
    static let goggleDrop = 4

    static func dots(anchor: DecorationAnchor) -> [DecorationDot] {
        let col = anchor.headCol
        let row = anchor.headRow
        var dots: [DecorationDot] = []

        // Goggles: a pale band over the eyes, framed by the strap at both
        // ends and one cell of frame above each corner.
        let eye = row + goggleDrop
        add(&dots, (col - 2)...(col + 2), eye, .light)
        for c in [col - 3, col + 3] {
            dots.append(DecorationDot(col: c, row: eye, tone: .accent))
            dots.append(DecorationDot(col: c, row: eye - 1, tone: .accent))
        }

        // Two skis carried on the shoulder, leaning back over the cat: a
        // diagonal each, two columns apart, pale tip at the top.
        for start in [col - 10, col - 8] {
            for step in 0...(rise + 3) {
                let tip = step == rise + 3
                dots.append(DecorationDot(col: start + step, row: row + 3 - step,
                                          tone: tip ? .light : .accent))
            }
        }
        return dots
    }

    private static func add(_ dots: inout [DecorationDot], _ columns: ClosedRange<Int>,
                            _ row: Int, _ tone: DecorationTone) {
        for c in columns {
            dots.append(DecorationDot(col: c, row: row, tone: tone))
        }
    }
}

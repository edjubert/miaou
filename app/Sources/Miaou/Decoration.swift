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

/// Winter gear: a balaclava pulled over the head with a pale goggle band, and
/// one ski under the paws with both tips curled up. Rimless on purpose: the
/// cat keeps its dotted look.
enum SkiGear {
    /// One row above the crown for the hood, one under the paws for the ski.
    static let rise = 1
    static let drop = 1

    /// Both glyphs keep their eyes four rows under the crown.
    static let goggleDrop = 4

    static func dots(anchor: DecorationAnchor) -> [DecorationDot] {
        let col = anchor.headCol
        let row = anchor.headRow
        var dots: [DecorationDot] = []

        // Hood over the skull and the ears: narrow on top, then the width of
        // the head. The face stays visible, which keeps the cat readable.
        add(&dots, (col - 1)...(col + 1), row - 1, .accent)
        add(&dots, (col - 3)...(col + 3), row, .accent)
        add(&dots, (col - 4)...(col + 4), row + 1, .accent)
        add(&dots, (col - 4)...(col + 4), row + 2, .accent)

        // Goggles on the eye row, pale glass with the strap running to the
        // sides of the head.
        let goggleRow = row + goggleDrop
        add(&dots, (col - 1)...(col + 1), goggleRow, .light)
        dots.append(DecorationDot(col: col - 4, row: goggleRow, tone: .accent))
        dots.append(DecorationDot(col: col + 4, row: goggleRow, tone: .accent))

        // The ski: one plank under the whole footprint, a cell wider on each
        // side than the paws, tips curled one row up at both ends.
        let skiRow = anchor.feetRow + 1
        add(&dots, (anchor.feetLeft - 1)...(anchor.feetRight + 1), skiRow, .accent)
        dots.append(DecorationDot(col: anchor.feetLeft - 1, row: skiRow - 1, tone: .light))
        dots.append(DecorationDot(col: anchor.feetRight + 1, row: skiRow - 1, tone: .light))
        return dots
    }

    private static func add(_ dots: inout [DecorationDot], _ columns: ClosedRange<Int>,
                            _ row: Int, _ tone: DecorationTone) {
        for c in columns {
            dots.append(DecorationDot(col: c, row: row, tone: tone))
        }
    }
}

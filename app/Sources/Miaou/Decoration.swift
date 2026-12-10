import AppKit

/// The tones a decoration uses: its main colour, its pale trim, and the warm
/// motif a knit shows.
enum DecorationTone {
    case accent
    case light
    case motif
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
    /// Bottom row of the current pose and paw columns of the reference pose.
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

    /// Dots of the decoration for one pose: `body` is the pose's silhouette,
    /// which lets a knit follow the shape of the cat instead of hanging in
    /// the air.
    func dots(anchor: DecorationAnchor, body: [(col: Int, row: Int)]) -> [DecorationDot] {
        switch self {
        case .none:
            return []
        case .santaHat:
            return SantaHat.dots(crownRow: anchor.headRow, crownCol: anchor.headCol).map {
                DecorationDot(col: $0.col, row: $0.row,
                              tone: $0.tone == .felt ? .accent : .light)
            }
        case .skiGear:
            return SkiGear.dots(anchor: anchor, body: body)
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
            case .motif:
                return colored ? NSColor(red: 0.76, green: 0.14, blue: 0.17, alpha: 1)
                               : NSColor(white: 0.58, alpha: 1)
            }
        }
    }
}

/// Winter gear: blue goggles on the eyes, an ugly jumper on the chest, and a
/// ski under the paws, seen from the side. The ski is the ground contact, so
/// the crop ends on it and the pet stands on it instead of sinking into the
/// edge.
enum SkiGear {
    /// The gear stays on the head, the body and the paws: nothing grows
    /// above the crown.
    static let rise = 0
    /// Two rows under the paws, ending the crop on the bottom of the ski.
    static let drop = 2

    /// Both glyphs keep their eyes four rows under the crown.
    static let goggleDrop = 4
    /// Size of the knit patch on the chest, in cells.
    static let jumperRows = 3
    static let jumperWidth = 5

    static func dots(anchor: DecorationAnchor, body: [(col: Int, row: Int)]) -> [DecorationDot] {
        let col = anchor.headCol
        let row = anchor.headRow
        var dots: [DecorationDot] = []

        // Goggles: pale glass on the eyes, and a blue frame that closes all
        // the way round, one row above and one below the glass.
        let eye = row + goggleDrop
        add(&dots, (col - 3)...(col + 3), eye - 1, .accent)
        add(&dots, (col - 2)...(col + 2), eye, .light)
        add(&dots, (col - 3)...(col + 3), eye + 1, .accent)
        for c in [col - 3, col + 3] {
            dots.append(DecorationDot(col: c, row: eye, tone: .accent))
        }

        // Ugly jumper: a white knit patch on the chest, under the chin, with
        // one red snowflake in the middle. It only sits where the body is
        // solid across its rows, so it reads as one piece of cloth.
        let waist = anchor.feetRow - 2
        let top = waist - jumperRows + 1
        var solid: Set<Int>?
        for bandRow in top...waist {
            let columns = Set(body.filter { $0.row == bandRow && $0.col < col - 4 }.map(\.col))
            solid = solid.map { $0.intersection(columns) } ?? columns
        }
        if let patch = widestRun(in: solid ?? []), patch.count >= 3 {
            let width = min(jumperWidth, patch.count)
            let first = patch[patch.count - width]
            let middleRow = top + (jumperRows - 1) / 2
            let middleCol = first + (width - 1) / 2
            for c in first..<(first + width) {
                for r in top...waist {
                    let arm = abs(c - middleCol) == abs(r - middleRow)
                        && abs(c - middleCol) <= 1
                    dots.append(DecorationDot(col: c, row: r, tone: arm ? .motif : .light))
                }
            }
        }

        // One thick band, two rows tall, under the paws and nowhere else.
        // Its ends are pale across the full thickness, flush with the paws.
        let columns = anchor.feetLeft...anchor.feetRight
        for row in (anchor.feetRow + 1)...(anchor.feetRow + drop) {
            for c in columns {
                let isEnd = c == columns.lowerBound || c == columns.upperBound
                dots.append(DecorationDot(col: c, row: row, tone: isEnd ? .light : .accent))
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

/// Longest block of consecutive columns, with ties going to the leftmost run.
func widestRun(in columns: Set<Int>) -> [Int]? {
    var run: [Int] = []
    var best: [Int] = []
    for col in columns.sorted() {
        if run.last.map({ col == $0 + 1 }) == true {
            run.append(col)
        } else {
            run = [col]
        }
        if run.count > best.count { best = run }
    }
    return best.isEmpty ? nil : best
}

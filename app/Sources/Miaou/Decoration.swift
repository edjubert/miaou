import AppKit

/// The tones a decoration uses: its main colour, its pale trim, and the warm
/// motif a knit shows.
enum DecorationTone {
    case accent
    case light
    case motif
    /// A fourth colour, for the decorations that need more than three: the
    /// garland of mixed blooms.
    case extra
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
    /// Columns of the torso, between the tail and the head: the jumper stops
    /// on them so both stay bare.
    let bodyLeft: Int
    let bodyRight: Int
    /// True when `bodyRight` runs along the face: the knit then leaves that
    /// column's dots to the cat, from the top of the goggles down, so the
    /// pull wraps the face instead of eating its outline.
    let wrapsFace: Bool
}

/// What the cat can wear. A decoration may grow above the crown (a hat, a
/// hood) and below the paws (skis), and the crop it needs grows with it.
enum PetDecoration: String, CaseIterable {
    case none
    case santaHat
    case skiGear
    case umbrella
    case flowerCrown
    case sunglasses
    case cupid

    /// Rows added above the crown of the head.
    var rise: Int {
        switch self {
        case .none, .cupid: return 0
        case .santaHat: return SantaHat.rise
        case .skiGear: return SkiGear.rise
        case .umbrella: return Umbrella.rise
        case .flowerCrown: return FlowerCrown.rise
        case .sunglasses: return Sunglasses.rise
        }
    }

    /// Rows added below the bar crop, for whatever sits under the paws.
    var drop: Int {
        switch self {
        case .none, .santaHat, .umbrella, .flowerCrown, .sunglasses, .cupid: return 0
        case .skiGear: return SkiGear.drop
        }
    }

    /// Columns the decoration reaches past the paws on each side, beyond the
    /// one the bar crop already leaves: the panel widens with them.
    var reach: Int {
        switch self {
        case .none, .santaHat, .umbrella, .flowerCrown, .sunglasses: return 0
        case .skiGear: return SkiGear.skiOverhang - 1
        case .cupid: return 2
        }
    }

    /// Dots of the decoration for one pose: `body` is the pose's silhouette,
    /// which lets a knit follow the shape of the cat instead of hanging in
    /// the air, and `solid` holds the pose's own cells, which the knit keeps
    /// where it runs along the face.
    func dots(anchor: DecorationAnchor, body: [(col: Int, row: Int)],
              solid: Set<Int>) -> [DecorationDot] {
        switch self {
        case .none, .cupid:
            return []
        case .santaHat:
            return SantaHat.dots(crownRow: anchor.headRow, crownCol: anchor.headCol).map {
                DecorationDot(col: $0.col, row: $0.row,
                              tone: $0.tone == .felt ? .accent : .light)
            }
        case .skiGear:
            return SkiGear.dots(anchor: anchor, body: body, solid: solid)
        case .umbrella:
            return Umbrella.dots(crownRow: anchor.headRow, crownCol: anchor.headCol).map {
                DecorationDot(col: $0.col, row: $0.row,
                              tone: $0.tone == .canvas ? .accent : .light)
            }
        case .flowerCrown:
            return FlowerCrown.dots(crownRow: anchor.headRow, crownCol: anchor.headCol)
                .map {
                    DecorationDot(col: $0.col, row: $0.row,
                                  tone: [.accent, .light, .motif, .extra][$0.tone % 4])
                }
        case .sunglasses:
            return Sunglasses.dots(crownRow: anchor.headRow, crownCol: anchor.headCol).map {
                DecorationDot(col: $0.col, row: $0.row, tone: .accent)
            }
        }
    }

    /// Colour of one tone, in the pet's colour mode.
    func color(_ tone: DecorationTone, colored: Bool) -> NSColor {
        switch self {
        case .none, .cupid:
            return .clear
        case .santaHat:
            return SantaHat.color(tone == .accent ? .felt : .trim, colored: colored)
        case .umbrella:
            return Umbrella.color(tone == .accent ? .canvas : .trim, colored: colored)
        case .flowerCrown:
            switch tone {
            case .accent: return FlowerCrown.color(0, colored: colored)
            case .light: return FlowerCrown.color(1, colored: colored)
            case .motif: return FlowerCrown.color(2, colored: colored)
            case .extra: return FlowerCrown.color(3, colored: colored)
            }
        case .sunglasses:
            return Sunglasses.color(colored: colored)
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
            case .extra:
                return colored ? NSColor(red: 0.18, green: 0.33, blue: 0.52, alpha: 1)
                               : NSColor(white: 0.42, alpha: 1)
            }
        }
    }
}

/// Winter gear: blue goggles on the eyes, an ugly jumper on the body, and a
/// ski under the paws, seen from the side. The ski is the ground contact, so
/// the crop ends on it and the pet stands on it instead of sinking into the
/// edge.
enum SkiGear {
    /// The gear stays on the head, the body and the paws: nothing grows
    /// above the crown.
    static let rise = 0
    /// One row under the paws, ending the crop on the bottom of the ski.
    static let drop = 1

    /// Both glyphs keep their eyes four rows under the crown.
    static let goggleDrop = 4
    /// Rows the jumper leaves bare above the ground, for the paws.
    static let barePaws = 2
    /// Columns the ski reaches past the paws on each side.
    static let skiOverhang = 2

    static func dots(anchor: DecorationAnchor, body: [(col: Int, row: Int)],
                     solid: Set<Int>) -> [DecorationDot] {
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

        // Ugly jumper: white knit over the whole torso, from the top of the
        // back down to the rows the paws need. It follows the silhouette and
        // stops on the body columns, so the head and the tail stay bare. One
        // red snowflake sits in the middle of it.
        //
        // Where its last column runs along the face, the cat's own dots stay
        // the cat's colour below the top of the goggles: the pull wraps the
        // face instead of eating its outline.
        let waist = anchor.feetRow - barePaws
        let faceTop = eye - 1
        let knit = body.filter { cell in
            guard cell.row <= waist,
                  cell.col >= anchor.bodyLeft, cell.col <= anchor.bodyRight else { return false }
            let alongFace = anchor.wrapsFace && cell.col == anchor.bodyRight
                && cell.row >= faceTop
            return !(alongFace && solid.contains(cell.col * 32 + cell.row))
        }
        let tops = knit.map(\.row), sides = knit.map(\.col)
        if let top = tops.min(), let bottom = tops.max(),
           let left = sides.min(), let right = sides.max() {
            let middleRow = (top + bottom) / 2
            let middleCol = (left + right) / 2
            for cell in knit {
                let particle = abs(cell.col - middleCol) == abs(cell.row - middleRow)
                    && abs(cell.col - middleCol) <= 1
                dots.append(DecorationDot(col: cell.col, row: cell.row,
                                          tone: particle ? .motif : .light))
            }
        }

        // One blade under the paws, its pale tips raised one row at each end,
        // one column outside the blade, and nothing under the tail.
        let skiRow = anchor.feetRow + drop
        let first = anchor.feetLeft - skiOverhang
        let last = anchor.feetRight + skiOverhang
        add(&dots, (first + 1)...(last - 1), skiRow, .accent)
        for c in [first, last] {
            dots.append(DecorationDot(col: c, row: anchor.feetRow, tone: .light))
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

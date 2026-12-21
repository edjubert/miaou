import AppKit

/// Le nemochonk: a clownfish body with a cat's head, on the same dot lattice
/// as the petit chat and the chonk. The body is solid clownfish orange,
/// crossed by two white bands capped in black. A dark front dorsal fin rises
/// behind the head, notched off from the orange rear dorsal fin edged in
/// black, and an anal fin mirrors it under the rear belly. The tail is a big
/// rounded paddle with a black rear margin that wags up and down. The head is
/// the petit chat's own, transcribed cell for cell and sitting one row lower:
/// same ears, same eyes, same nose, same ramp. The cells that dangled below
/// the chin are dropped.
///
/// Geometry: 26x12 cells. The reference pose spans cols 0-19 and rows 1-10,
/// and the tail wag stays inside that box, so the pose is centred in a
/// 25x25 square.
///
/// Colours are not the row ramp: `tone(for:)` sends the head cells to the
/// ramp and the body to the clownfish tones appended after it.
enum Nemochonk: PetGlyph {
    static let gridW = 26
    static let gridH = 12

    /// Reference pose cells as (col, row): tail fan, filled body, bands,
    /// dorsal and anal fins and cat head, tail at rest.
    static let cells: [(col: Int, row: Int)] = [
        // Row 1
        (6, 1), (7, 1), (10, 1),
        // Row 2
        (5, 2), (6, 2), (7, 2), (8, 2), (10, 2), (11, 2), (13, 2), (17, 2),
        // Row 3
        (2, 3), (3, 3), (5, 3), (6, 3), (7, 3), (8, 3), (9, 3), (10, 3),
        (11, 3), (12, 3), (14, 3), (16, 3), (18, 3),
        // Row 4
        (1, 4), (2, 4), (3, 4), (4, 4), (5, 4), (6, 4), (7, 4), (8, 4),
        (9, 4), (10, 4), (11, 4), (12, 4), (15, 4), (18, 4),
        // Row 5
        (0, 5), (1, 5), (2, 5), (3, 5), (4, 5), (5, 5), (6, 5), (7, 5),
        (8, 5), (9, 5), (10, 5), (11, 5), (12, 5), (18, 5),
        // Row 6
        (0, 6), (1, 6), (2, 6), (3, 6), (4, 6), (5, 6), (6, 6), (7, 6),
        (8, 6), (9, 6), (10, 6), (11, 6), (12, 6), (14, 6), (16, 6), (18, 6),
        // Row 7
        (0, 7), (1, 7), (2, 7), (3, 7), (4, 7), (5, 7), (6, 7), (7, 7),
        (8, 7), (9, 7), (10, 7), (11, 7), (15, 7), (19, 7),
        // Row 8
        (1, 8), (2, 8), (3, 8), (4, 8), (5, 8), (6, 8), (7, 8), (8, 8),
        (9, 8), (10, 8), (11, 8), (12, 8), (13, 8), (14, 8), (16, 8),
        (17, 8), (18, 8),
        // Row 9
        (2, 9), (3, 9), (5, 9), (6, 9), (7, 9), (8, 9), (9, 9), (10, 9),
        (11, 9),
        // Row 10
        (5, 10), (6, 10), (7, 10), (8, 10),
    ]

    /// The wag: the tail fan swings up, back through the rest pose, down and
    /// back, with a blink on the way up. Each entry removes and adds cells;
    /// applying them in order, then looping back to the first, is an exact
    /// cycle. The first entry is empty, so state 1 repeats the reference pose
    /// and the cycle closes on it.
    static let transitions: [(remove: [(col: Int, row: Int)], add: [(col: Int, row: Int)])] = [
        // 1
        (remove: [], add: []),
        // 2
        (remove: [
            (0, 6), (0, 7), (1, 7), (1, 8), (2, 8), (2, 9), (3, 8), (3, 9),
        ], add: [
            (0, 4), (1, 3), (2, 2), (3, 2),
        ]),
        // 3
        (remove: [
            (0, 4), (1, 3), (2, 2), (3, 2),
        ], add: [
            (0, 6), (0, 7), (1, 7), (1, 8), (2, 8), (2, 9), (3, 8), (3, 9),
        ]),
        // 4
        (remove: [
            (0, 5), (0, 6), (1, 4), (1, 5), (2, 3), (2, 4), (3, 3), (3, 4),
        ], add: [
            (0, 8), (1, 9), (2, 10), (3, 10),
        ]),
        // 5
        (remove: [
            (0, 8), (1, 9), (2, 10), (3, 10),
        ], add: [
            (0, 5), (0, 6), (1, 4), (1, 5), (2, 3), (2, 4), (3, 3), (3, 4),
        ]),
        // 6
        (remove: [
            (0, 6), (0, 7), (1, 7), (1, 8), (2, 8), (2, 9), (3, 8), (3, 9),
            (14, 6), (16, 6),
        ], add: [
            (0, 4), (1, 3), (2, 2), (3, 2),
        ]),
        // 7
        (remove: [
            (0, 4), (1, 3), (2, 2), (3, 2),
        ], add: [
            (0, 6), (0, 7), (1, 7), (1, 8), (2, 8), (2, 9), (3, 8), (3, 9),
        ]),
        // 8
        (remove: [
            (0, 5), (0, 6), (1, 4), (1, 5), (2, 3), (2, 4), (3, 3), (3, 4),
        ], add: [
            (0, 8), (1, 9), (2, 10), (3, 10), (14, 6), (16, 6),
        ]),
        // 9
        (remove: [
            (0, 8), (1, 9), (2, 10), (3, 10),
        ], add: [
            (0, 5), (0, 6), (1, 4), (1, 5), (2, 3), (2, 4), (3, 3), (3, 4),
        ]),
    ]

    /// The pose the pet rests on: tail at rest, eyes closed.
    static let restFrame = 7

    /// The glyph lives in a square grid of 25x25 cells: the pose spans cols
    /// 0-19 and rows 1-10, centred in the square.
    static let square: CGFloat = 25

    /// Menu bar and banner window: the band of the square around the pose,
    /// with half a cell of margin on every side.
    static let barWindow = CGRect(x: 2, y: 7, width: 21, height: 11)

    /// The pose's top row: the dorsal fins rise at row 1, above the head's
    /// ears at row 2, and a rising decoration's crop grows from here. The
    /// hat itself anchors on the head's own cells.
    static let crownTop = 1
    /// The head spans cols 11-19. The front dorsal fin keeps its top cell at
    /// col 10, so no fin cell sits above the ears inside this range.
    static let crownColumns = 11...19

    /// Torso columns: the tail fan stops at col 3 and the head starts at
    /// col 11, so a jumper covers 4-10 and leaves both bare.
    static let bodyColumns = 4...10
    static let wrapsFace = false

    /// The eyes: while both are drawn the fish is awake, and the walk cycle
    /// keeps only the frames that hold them.
    static let awakeCells: [(col: Int, row: Int)] = [(14, 6), (16, 6)]

    /// The head cells, transcribed from the petit chat, shifted 3 columns
    /// left and one row down, minus the cells that dangled below the chin.
    /// They keep the brand ramp; everything else takes the clownfish tones.
    static let headCells: [(col: Int, row: Int)] = [
        // Row 2
        (13, 2), (17, 2),
        // Row 3
        (12, 3), (14, 3), (16, 3), (18, 3),
        // Row 4
        (12, 4), (15, 4), (18, 4),
        // Row 5
        (12, 5), (18, 5),
        // Row 6
        (11, 6), (12, 6), (14, 6), (16, 6), (18, 6),
        // Row 7
        (11, 7), (15, 7), (19, 7),
        // Row 8
        (12, 8), (13, 8), (14, 8), (16, 8), (17, 8), (18, 8),
    ]

    /// The head keeps the brand ramp; the body takes the clownfish tones
    /// appended after it: orange, white and black.
    static let orangeTone = 5
    static let whiteTone = 6
    static let blackTone = 7

    static func palette(colored: Bool, zombie: Bool) -> [NSColor] {
        let ramp = zombie ? MistralLogo.zombie
            : (colored ? MistralLogo.brand : MistralLogo.grayscale)
        let clown = colored && !zombie
        return ramp + [
            clown ? NSColor(red: 0.95, green: 0.36, blue: 0.09, alpha: 1)
                  : NSColor(white: 0.45, alpha: 1),
            NSColor(white: 0.97, alpha: 1),
            NSColor(white: clown ? 0.08 : 0.15, alpha: 1),
        ]
    }

    /// The band, fin and tail-margin cells of each clownfish tone. A cell
    /// keeps its tone in every pose that holds it: the tail margin is always
    /// the fan's rearmost column, so the tones stay a function of position.
    private static let whiteCells: [(col: Int, row: Int)] = [
        // Row 4
        (6, 4), (9, 4),
        // Row 5
        (6, 5), (9, 5),
        // Row 6
        (6, 6), (9, 6),
        // Row 7
        (6, 7), (9, 7),
        // Row 8
        (6, 8), (9, 8),
    ]

    private static let blackCells: [(col: Int, row: Int)] = [
        // Row 1
        (6, 1), (7, 1), (10, 1),
        // Row 2
        (5, 2), (8, 2), (10, 2), (11, 2),
        // Row 3
        (6, 3), (9, 3),
        // Row 4
        (0, 4),
        // Row 5
        (0, 5),
        // Row 6
        (0, 6),
        // Row 7
        (0, 7),
        // Row 8
        (0, 8),
        // Row 9
        (6, 9), (9, 9),
        // Row 10
        (5, 10), (8, 10),
    ]

    static func tone(for cell: (col: Int, row: Int)) -> Int {
        let key = cell.col * 32 + cell.row
        if headCells.contains(where: { $0.col * 32 + $0.row == key }) {
            return min(4, cell.row * 5 / gridH)
        }
        if blackCells.contains(where: { $0.col * 32 + $0.row == key }) { return blackTone }
        if whiteCells.contains(where: { $0.col * 32 + $0.row == key }) { return whiteTone }
        return orangeTone
    }
}

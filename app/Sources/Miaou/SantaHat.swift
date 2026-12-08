import AppKit

/// Optional Santa hat of the desktop cat, drawn on the pet's own dot
/// lattice. Each glyph declares the crown of its head: the top row of the
/// head and the columns it spans. The hat hangs from that row, so a
/// nodding head carries it down, and it follows the pet when the walk
/// mirrors it.
///
/// Shape, six rows from the brim up: a white brim two rows below the crown
/// of the head, as wide as the head, then a red cone that narrows and
/// leans right, and a white pompom on top. Sitting that low on the head is
/// what makes the hat look worn rather than perched.
enum SantaHat {
    /// Two tones only: the felt and its trim. A third shade would blur
    /// the silhouette at small sizes.
    enum Tone: Equatable {
        /// The red felt of the cone.
        case felt
        /// The white brim and pompom.
        case trim
    }

    /// One dot of the hat, in glyph rows and columns, like the pet cells.
    struct Dot {
        let col: Int
        let row: Int
        let tone: Tone
    }

    /// Rows the hat adds above the crown of the head.
    static let rise = 3

    /// Rows between the crown of the head and the brim.
    static let brim = 2

    /// Cells of the hat for a crown whose top row is `row` and whose
    /// middle column is `col`. Widths from the brim up: 9, 7, 5, 4, 3 and
    /// the pompom, so the brim covers the ears and the cone leans right.
    static func dots(crownRow row: Int, crownCol col: Int) -> [Dot] {
        var dots: [Dot] = []
        func add(_ cols: ClosedRange<Int>, _ row: Int, _ tone: Tone) {
            for c in cols {
                dots.append(Dot(col: c, row: row, tone: tone))
            }
        }
        add((col - 4)...(col + 4), row + brim, .trim)
        add((col - 3)...(col + 3), row + 1, .felt)
        add((col - 2)...(col + 2), row, .felt)
        add((col - 1)...(col + 2), row - 1, .felt)
        add(col...(col + 2), row - 2, .felt)
        dots.append(Dot(col: col + 2, row: row - rise, tone: .trim))
        return dots
    }

    /// Dot color for the pet's color mode: Santa red and snow white, or
    /// a dark gray and an off-white so a gray cat keeps a gray hat. The
    /// pale trim stays readable on a dark menu bar and on the desktop.
    static func color(_ tone: Tone, colored: Bool) -> NSColor {
        switch tone {
        case .felt:
            return colored ? NSColor(red: 0.80, green: 0.13, blue: 0.12, alpha: 1)
                           : NSColor(white: 0.55, alpha: 1)
        case .trim:
            return NSColor(white: 0.97, alpha: 1)
        }
    }
}

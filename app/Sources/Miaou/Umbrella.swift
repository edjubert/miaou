import AppKit

/// Optional umbrella of the desktop cat, drawn on the pet's own dot lattice
/// above the head. Each glyph declares the crown of its head, so a nodding
/// head carries the umbrella down and the walk mirrors it, like the Santa
/// hat does.
///
/// Shape, four rows from the crown up: a dome three rows tall that widens
/// towards the rim, a pale rim across the whole canopy, and a pale shaft
/// between the rim and the crown of the head, two cells tall so the umbrella
/// reads as held. A real umbrella leans over its owner, but on nine cells a
/// symmetric dome is what reads as one.
enum Umbrella {
    /// Two tones only: the wet canvas and its trim. A third shade would
    /// blur the silhouette at small sizes.
    enum Tone: Equatable {
        /// The canvas of the dome.
        case canvas
        /// The rim across it and the shaft.
        case trim
    }

    /// One dot of the umbrella, in glyph rows and columns, like the pet
    /// cells.
    struct Dot {
        let col: Int
        let row: Int
        let tone: Tone
    }

    /// Rows the umbrella adds above the crown of the head.
    static let rise = 4

    /// Columns the canopy sits behind the middle of the head. An umbrella
    /// leans back over its owner, so the face stays uncovered.
    static let behind = 3

    /// Cells of the umbrella for a crown whose top row is `row` and whose
    /// middle column is `middle`. Widths from the crown up: a shaft, then the
    /// rim, then 13, 9 and 5 dots as the dome closes, two cells narrower on
    /// each side per row.
    static func dots(crownRow row: Int, crownCol middle: Int) -> [Dot] {
        let col = middle - behind
        var dots: [Dot] = []
        func add(_ cols: ClosedRange<Int>, _ row: Int, _ tone: Tone) {
            for c in cols {
                dots.append(Dot(col: c, row: row, tone: tone))
            }
        }
        add((col - 2)...(col + 2), row - rise, .canvas)
        add((col - 4)...(col + 4), row - rise + 1, .canvas)
        add((col - 6)...(col + 6), row - rise + 2, .trim)
        // The shaft runs down to the crown of the head, two cells, so the
        // umbrella reads as held rather than floating above it.
        for r in (row - 1)...row {
            dots.append(Dot(col: col, row: r, tone: .trim))
        }
        return dots
    }

    /// Dot colour for the pet's colour mode: a cool canvas and a pale rim,
    /// or two greys so a gray cat keeps a gray umbrella.
    static func color(_ tone: Tone, colored: Bool) -> NSColor {
        switch tone {
        case .canvas:
            return colored ? NSColor(red: 0.24, green: 0.41, blue: 0.60, alpha: 1)
                           : NSColor(white: 0.46, alpha: 1)
        case .trim:
            return NSColor(white: 0.95, alpha: 1)
        }
    }
}

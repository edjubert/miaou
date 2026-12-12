import AppKit

/// Sunglasses for the desktop cat, drawn on the pet's own dot lattice: one
/// black band over the eyes, with the bridge over the nose and the bottom rims
/// of the two lenses left open, so the notch of fur between them reads as the
/// nose. Nothing else: no glint, no second colour, black all the way through.
///
/// They hang from the crown like the winter goggles, and on the same row: the
/// eyes sit four rows under it, so the two never disagree about where the face
/// is.
enum Sunglasses {
    /// One dot of the glasses, in glyph rows and columns, like the pet cells.
    struct Dot {
        let col: Int
        let row: Int
    }

    /// Nothing grows above the crown: they sit on the face.
    static let rise = 0

    /// Rows between the crown of the head and the eyes, as for the goggles.
    static let eyeDrop = 4

    /// Cells of the glasses for a crown whose top row is `row` and whose middle
    /// column is `col`. The head is seven columns wide: the frame runs over the
    /// whole face, the two lenses fill the row of the eyes, and their rims close
    /// under them on either side of the nose.
    static func dots(crownRow row: Int, crownCol col: Int) -> [Dot] {
        var dots: [Dot] = []
        func add(_ cols: ClosedRange<Int>, _ row: Int) {
            for c in cols {
                dots.append(Dot(col: c, row: row))
            }
        }
        let eye = row + eyeDrop
        add((col - 3)...(col + 3), eye - 1)       // the frame over both lenses
        add((col - 3)...(col + 3), eye)           // the lenses, and the bridge
        add((col - 3)...(col - 1), eye + 1)       // the rim under the left lens
        add((col + 1)...(col + 3), eye + 1)       // and under the right one
        return dots
    }

    /// The colour of the glasses, in both of the pet's colour modes: black, with
    /// nothing to catch the light.
    static func color(colored: Bool) -> NSColor {
        NSColor(white: colored ? 0 : 0.08, alpha: 1)
    }
}

import AppKit

/// Optional Santa hat of the desktop cat, drawn on the pet's own dot
/// lattice. Each glyph declares the crown of its head: the top row of the
/// head and the columns it spans. The hat hangs three rows above that
/// row, so a nodding head carries it down, and it follows the pet when
/// the walk mirrors it.
///
/// Shape, from the head up: a white brim over the ears, a red cone one
/// cell narrower, then a tip leaning to the right that ends on a white
/// pompom. Fifteen dots in three rows, the smallest hat that still reads
/// at the size S pet (140 points wide, about 6 points per dot).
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

    /// The hat sits a hair lower than the pet lattice, and its dots are a
    /// touch bolder, so it reads as worn instead of perched. Both are in
    /// device pixels, so every screen scale gets the same nudge.
    static let drop: CGFloat = 3
    static let growth: CGFloat = 3

    /// Bolder, lower rectangles for the hat dots, in the pet's top-left
    /// dot space. `cell` is the pet's dot pitch and `scale` its backing
    /// scale, 0 when unknown. Dots keep one device pixel of gap, so the
    /// hat never turns into a solid block.
    static func rects(_ rects: [CGRect], cell: CGFloat, scale: CGFloat) -> [CGRect] {
        let unit = max(scale, 1)
        return rects.map { rect in
            let side = min(rect.width + growth / unit, cell - 1 / unit)
            return CGRect(x: rect.midX - side / 2,
                          y: rect.midY - side / 2 + drop / unit,
                          width: side, height: side)
        }
    }

    /// Cells of the hat for a crown whose top row is `row` and whose
    /// middle column is `col`.
    static func dots(crownRow row: Int, crownCol col: Int) -> [Dot] {
        var dots: [Dot] = []
        for c in (col - 3)...(col + 3) {
            dots.append(Dot(col: c, row: row - 1, tone: .trim))
        }
        for c in (col - 2)...(col + 2) {
            dots.append(Dot(col: c, row: row - 2, tone: .felt))
        }
        dots.append(Dot(col: col + 1, row: row - 3, tone: .felt))
        dots.append(Dot(col: col + 2, row: row - 3, tone: .felt))
        dots.append(Dot(col: col + 3, row: row - 3, tone: .trim))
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

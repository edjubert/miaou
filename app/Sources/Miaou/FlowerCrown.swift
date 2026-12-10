import AppKit

/// Optional flower crown of the desktop cat, drawn on the pet's own dot
/// lattice. It sits on the crown of the head, so a nodding head carries it
/// down and the walk mirrors it, like the Santa hat and the umbrella.
///
/// Shape: a garland nine dots wide on the head, two rows below its crown,
/// with three flowers standing one row higher. Four colours alternate along
/// the band, pink then purple then green then blue, so it reads as mixed
/// blooms rather than as a stripe.
enum FlowerCrown {
    /// Rows the crown adds above the crown of the head: none, it sits on the
    /// head rather than floating over it.
    static let rise = 0

    /// Rows between the crown of the head and the garland.
    static let drop = 2

    /// Cells of the crown for a head whose top row is `row` and whose middle
    /// column is `col`. The band follows the head, the bumps sit on it.
    static func dots(crownRow row: Int, crownCol col: Int) -> [(col: Int, row: Int, tone: Int)] {
        var dots: [(col: Int, row: Int, tone: Int)] = []
        for c in (col - 4)...(col + 4) {
            dots.append((c, row + drop, (c - col + 4) % 4))
        }
        for c in [col - 3, col, col + 3] {
            dots.append((c, row + drop - 1, (c - col + 4) % 4))
        }
        return dots
    }

    /// Dot colour for the pet's colour mode: blossom pink, white and butter,
    /// or three greys so a gray cat keeps a gray crown.
    static func color(_ tone: Int, colored: Bool) -> NSColor {
        guard colored else {
            return NSColor(white: 0.95 - CGFloat(tone % 4) * 0.16, alpha: 1)
        }
        switch tone {
        case 0: return NSColor(red: 0.95, green: 0.52, blue: 0.66, alpha: 1)   // pink
        case 1: return NSColor(red: 0.70, green: 0.52, blue: 0.92, alpha: 1)   // purple
        case 2: return NSColor(red: 0.55, green: 0.78, blue: 0.42, alpha: 1)   // green
        default: return NSColor(red: 0.45, green: 0.66, blue: 0.95, alpha: 1)  // blue
        }
    }
}

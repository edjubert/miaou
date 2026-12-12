import CoreGraphics
import QuartzCore

/// The Core Animation layers of Santa's sleigh, one per colour of its drawing,
/// back to front. `WeatherView` owns one and keeps it empty while the sleigh
/// is not out, which is nearly always.
///
/// All of the sleigh moves, so it is redrawn on every frame it crosses.
final class SleighLayers {
    private let shapes = SleighArt.Ink.allCases.map { SleighLayers.layer(for: $0) }
    private var hasPaths = false

    /// Puts the layers on top of what `parent` already holds.
    func attach(to parent: CALayer?, frame: CGRect) {
        for shape in shapes {
            shape.frame = frame
            parent?.addSublayer(shape)
        }
    }

    /// The view changed size.
    func resize(to frame: CGRect) {
        shapes.forEach { $0.frame = frame }
    }

    /// Draws the sleigh where it is, or takes it off the screen once it has
    /// gone.
    func draw(_ sleigh: Sleigh?, in size: CGSize) {
        guard let sleigh else { return clear() }
        for (shape, path) in zip(shapes, SleighArt.paths(for: sleigh, in: size)) {
            shape.path = path
        }
        hasPaths = true
    }

    /// Takes the sleigh off the screen, for a season that has none.
    func clear() {
        guard hasPaths else { return }
        shapes.forEach { $0.path = nil }
        hasPaths = false
    }

    /// One colour of the sleigh: a fill, or for the outline of a pale colour
    /// a line a little wider than the shape it is under.
    private static func layer(for ink: SleighArt.Ink) -> CAShapeLayer {
        let shape = CAShapeLayer()
        shape.fillColor = ink.isOutline ? nil : ink.colour
        shape.strokeColor = ink.isOutline ? ink.colour : nil
        shape.lineWidth = 1.5
        shape.lineJoin = .round
        shape.lineCap = .round
        return shape
    }
}

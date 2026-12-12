import CoreGraphics
import QuartzCore

/// The Core Animation layers of the Halloween night: one shape layer per ink
/// of `HalloweenArt`, back to front, so a frame is a handful of paths handed
/// over and nothing is rasterized. `WeatherView` owns one and keeps it empty
/// under any other weather.
///
/// The whole night moves (the creatures climb, shuffle and fly), so it is
/// drawn again on every frame.
final class HalloweenLayers {
    private let shapes = HalloweenArt.Ink.allCases.map { HalloweenLayers.layer(for: $0) }

    /// Puts the layers on top of what `parent` already holds.
    func attach(to parent: CALayer?, frame: CGRect) {
        for shape in shapes {
            shape.frame = frame
            parent?.addSublayer(shape)
        }
    }

    func resize(to frame: CGRect) {
        for shape in shapes { shape.frame = frame }
    }

    /// Draws the night as the model has it.
    func draw(_ night: Halloween, in size: CGSize) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for (shape, path) in zip(shapes, HalloweenArt.paths(for: night, in: size)) {
            shape.path = path
        }
        CATransaction.commit()
    }

    /// Takes the night off the screen, for a season that has none.
    func clear() {
        for shape in shapes { shape.path = nil }
    }

    /// One ink: a fill with the edge it has, or a line.
    private static func layer(for ink: HalloweenArt.Ink) -> CAShapeLayer {
        let shape = CAShapeLayer()
        shape.lineJoin = .round
        shape.lineCap = .round
        switch ink.look {
        case let .fill(colour, edge, width):
            shape.fillColor = colour
            shape.strokeColor = edge
            shape.lineWidth = width
        case let .line(colour, width):
            shape.fillColor = nil
            shape.strokeColor = colour
            shape.lineWidth = width
        }
        return shape
    }
}

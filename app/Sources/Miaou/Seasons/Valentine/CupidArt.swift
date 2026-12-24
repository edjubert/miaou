import AppKit

/// Cupid's glasses and bow share the cat's cell scale. Curved silhouettes keep
/// the two hearts and the arrowhead readable at the smallest pet size.
enum CupidArt {
    static let palette = [
        NSColor(srgbRed: 1, green: 0.76, blue: 0.84, alpha: 1),
        NSColor(srgbRed: 1, green: 0.58, blue: 0.73, alpha: 1),
        NSColor(srgbRed: 0.98, green: 0.37, blue: 0.59, alpha: 1),
        NSColor(srgbRed: 0.89, green: 0.19, blue: 0.40, alpha: 1),
        NSColor(srgbRed: 0.74, green: 0.09, blue: 0.25, alpha: 1),
    ]

    private static let outline = NSColor(srgbRed: 0.32, green: 0.07, blue: 0.20, alpha: 1)
    private static let lens = NSColor(srgbRed: 0.70, green: 0.11, blue: 0.34, alpha: 1)
    private static let blush = NSColor(srgbRed: 1, green: 0.67, blue: 0.80, alpha: 1)
    private static let gold = NSColor(srgbRed: 1, green: 0.72, blue: 0.36, alpha: 1)
    private static let cream = NSColor(srgbRed: 1, green: 0.91, blue: 0.78, alpha: 1)
    private static let arrowHead = CGPoint(x: 5.79, y: -6.42)
    private static let arrowTilt: CGFloat = 0.16
    private static let arrowTip = CGPoint(x: arrowHead.x + 0.715 * cos(arrowTilt),
                                          y: arrowHead.y + 0.715 * sin(arrowTilt))

    private static let heart: CGPath = {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 0, y: 0.23))
        path.addCurve(to: CGPoint(x: -0.5, y: 0.23),
                      control1: CGPoint(x: -0.19, y: 0.62), control2: CGPoint(x: -0.5, y: 0.51))
        path.addCurve(to: CGPoint(x: 0, y: -0.5),
                      control1: CGPoint(x: -0.5, y: -0.04), control2: CGPoint(x: -0.25, y: -0.25))
        path.addCurve(to: CGPoint(x: 0.5, y: 0.23),
                      control1: CGPoint(x: 0.25, y: -0.25), control2: CGPoint(x: 0.5, y: -0.04))
        path.addCurve(to: CGPoint(x: 0, y: 0.23),
                      control1: CGPoint(x: 0.5, y: 0.51), control2: CGPoint(x: 0.19, y: 0.62))
        path.closeSubpath()
        return path
    }()

    /// Draw in the pet's bottom-left coordinate system, after its mirror transform.
    static func draw(in context: CGContext, crown: CGPoint, cell: CGFloat,
                     showsBow: Bool = true, showsArrow: Bool = true) {
        context.saveGState()
        context.translateBy(x: crown.x, y: crown.y)
        context.scaleBy(x: cell, y: cell)
        context.setShouldAntialias(true)
        context.setLineCap(.round)
        context.setLineJoin(.round)
        drawGlasses(in: context)
        if showsBow {
            drawBow(in: context)
            if showsArrow { drawArrow(in: context) }
        }
        context.restoreGState()
    }

    static func arrowTip(relativeTo crown: CGPoint, cell: CGFloat) -> CGPoint {
        CGPoint(x: crown.x + arrowTip.x * cell, y: crown.y + arrowTip.y * cell)
    }

    static func drawFlyingArrow(in context: CGContext, tip: CGPoint, cell: CGFloat, angle: CGFloat) {
        context.saveGState()
        context.translateBy(x: tip.x, y: tip.y)
        context.rotate(by: angle - arrowTilt)
        context.scaleBy(x: cell, y: cell)
        context.translateBy(x: -arrowTip.x, y: -arrowTip.y)
        context.setShouldAntialias(true)
        context.setLineCap(.round)
        context.setLineJoin(.round)
        drawArrow(in: context)
        context.restoreGState()
    }

    /// Draw the puckered muzzle at the front of the cat's face.
    static func drawKiss(in context: CGContext, mouth: CGPoint, cell: CGFloat) {
        context.saveGState()
        context.translateBy(x: mouth.x, y: mouth.y)
        context.scaleBy(x: cell, y: cell)
        context.setShouldAntialias(true)
        context.setLineCap(.round)
        context.setLineJoin(.round)

        let lips = CGMutablePath()
        lips.move(to: CGPoint(x: -0.52, y: 0))
        lips.addQuadCurve(to: CGPoint(x: 0.14, y: 0.31),
                          control: CGPoint(x: -0.08, y: 0.54))
        lips.addQuadCurve(to: CGPoint(x: 0.76, y: 0),
                          control: CGPoint(x: 0.54, y: 0.49))
        lips.addQuadCurve(to: CGPoint(x: -0.52, y: 0),
                          control: CGPoint(x: 0.22, y: -0.66))
        lips.closeSubpath()
        context.addPath(lips)
        context.setFillColor(blush.cgColor)
        context.setStrokeColor(outline.cgColor)
        context.setLineWidth(0.17)
        context.drawPath(using: .fillStroke)

        let crease = CGMutablePath()
        crease.move(to: CGPoint(x: -0.18, y: 0))
        crease.addQuadCurve(to: CGPoint(x: 0.64, y: 0),
                            control: CGPoint(x: 0.22, y: -0.14))
        stroke(crease, in: context, color: lens, width: 0.11)
        context.restoreGState()
    }

    private static func drawGlasses(in context: CGContext) {
        let bridge = CGMutablePath()
        bridge.move(to: CGPoint(x: -0.65, y: 0.05))
        bridge.addQuadCurve(to: CGPoint(x: 0.65, y: 0.05), control: CGPoint(x: 0, y: 0.52))
        let arms = CGMutablePath()
        arms.addLines(between: [CGPoint(x: -3.6, y: 0.36), CGPoint(x: -2.8, y: 0.12)])
        arms.addLines(between: [CGPoint(x: 2.8, y: 0.12), CGPoint(x: 3.6, y: 0.36)])

        context.saveGState()
        context.translateBy(x: 0, y: -CGFloat(Sunglasses.eyeDrop))
        stroke(bridge, in: context, color: outline, width: 0.46)
        stroke(arms, in: context, color: outline, width: 0.46)
        stroke(bridge, in: context, color: blush, width: 0.15)
        for x: CGFloat in [-1.73, 1.73] {
            drawHeart(in: context, at: CGPoint(x: x, y: 0), width: 3.05, height: 2.65,
                      fill: lens, rim: 0.32)
            let glint = CGMutablePath()
            glint.move(to: CGPoint(x: x - 1.04, y: 0.32))
            glint.addQuadCurve(to: CGPoint(x: x - 0.52, y: 0.65),
                               control: CGPoint(x: x - 0.93, y: 0.66))
            stroke(glint, in: context, color: blush, width: 0.18)
        }
        context.restoreGState()
    }

    private static func drawBow(in context: CGContext) {
        let top = CGPoint(x: 3.93, y: -4.95)
        let bottom = CGPoint(x: 3.93, y: -8.35)
        let grip = CGPoint(x: 5.18, y: -6.65)

        let bow = CGMutablePath()
        bow.move(to: top)
        bow.addCurve(to: grip, control1: CGPoint(x: 3.64, y: -5.52),
                     control2: CGPoint(x: 5.18, y: -5.72))
        bow.addCurve(to: bottom, control1: CGPoint(x: 5.18, y: -7.58),
                     control2: CGPoint(x: 3.64, y: -7.78))
        let string = CGMutablePath()
        string.addLines(between: [top, CGPoint(x: 3.29, y: -6.85), bottom])
        stroke(string, in: context, color: outline, width: 0.33)
        stroke(string, in: context, color: cream, width: 0.15)
        stroke(bow, in: context, color: outline, width: 0.57)
        stroke(bow, in: context, color: gold, width: 0.32)
    }

    private static func drawArrow(in context: CGContext) {
        let arrow = CGMutablePath()
        arrow.addLines(between: [CGPoint(x: 2.68, y: -6.97), CGPoint(x: 5.9, y: -6.42)])
        arrow.addLines(between: [CGPoint(x: 2.48, y: -6.64), CGPoint(x: 3.0, y: -6.91),
                                 CGPoint(x: 2.59, y: -7.28)])
        stroke(arrow, in: context, color: outline, width: 0.46)
        stroke(arrow, in: context, color: cream, width: 0.23)
        drawHeart(in: context, at: arrowHead, width: 1.38, height: 1.43,
                  rotation: .pi / 2 + arrowTilt, fill: blush, rim: 0.20)
    }

    private static func drawHeart(in context: CGContext, at center: CGPoint,
                                  width: CGFloat, height: CGFloat, rotation: CGFloat = 0,
                                  fill: NSColor, rim: CGFloat) {
        var placement = CGAffineTransform(translationX: center.x, y: center.y)
            .rotated(by: rotation)
            .scaledBy(x: width, y: height)
        guard let path = heart.copy(using: &placement) else { return }
        context.setFillColor(fill.cgColor)
        context.setStrokeColor(outline.cgColor)
        context.setLineWidth(rim)
        context.addPath(path)
        context.drawPath(using: .fillStroke)
    }

    private static func stroke(_ path: CGPath, in context: CGContext, color: NSColor,
                               width: CGFloat) {
        context.setStrokeColor(color.cgColor)
        context.setLineWidth(width)
        context.addPath(path)
        context.strokePath()
    }
}

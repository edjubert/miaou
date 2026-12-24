import CoreGraphics

enum RosePetalArt {
    private static let side = 32
    private static let colourSpace = CGColorSpaceCreateDeviceRGB()

    private static let outline: CGPath = {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 21.2, y: 3.6))
        path.addCurve(to: CGPoint(x: 11.1, y: 6.5), control1: CGPoint(x: 18.4, y: 2.8),
                      control2: CGPoint(x: 14.1, y: 4.5))
        path.addCurve(to: CGPoint(x: 3.1, y: 23), control1: CGPoint(x: 5.3, y: 10.3),
                      control2: CGPoint(x: 1.1, y: 18.7))
        path.addCurve(to: CGPoint(x: 12.6, y: 29.7), control1: CGPoint(x: 3.9, y: 27.8),
                      control2: CGPoint(x: 7.1, y: 30.2))
        path.addCurve(to: CGPoint(x: 21.4, y: 28), control1: CGPoint(x: 16.5, y: 29.3),
                      control2: CGPoint(x: 17.6, y: 28.4))
        path.addCurve(to: CGPoint(x: 29.6, y: 19.1), control1: CGPoint(x: 26.8, y: 27.6),
                      control2: CGPoint(x: 31.3, y: 25.1))
        path.addCurve(to: CGPoint(x: 24.8, y: 6.4), control1: CGPoint(x: 28.9, y: 13.7),
                      control2: CGPoint(x: 26.1, y: 7.8))
        path.addQuadCurve(to: CGPoint(x: 21.2, y: 3.6), control: CGPoint(x: 23, y: 4))
        path.closeSubpath()
        return path
    }()

    /// A thin turned edge across the broad end of the petal.
    private static let fold: CGPath = {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 1.5, y: 22.8))
        path.addCurve(to: CGPoint(x: 16.7, y: 24.7), control1: CGPoint(x: 6, y: 27.3),
                      control2: CGPoint(x: 11.5, y: 26.4))
        path.addQuadCurve(to: CGPoint(x: 31, y: 24.2), control: CGPoint(x: 24, y: 22.1))
        path.addLines(between: [CGPoint(x: 31, y: 32), CGPoint(x: 1.5, y: 32)])
        path.closeSubpath()
        return path
    }()

    static let images: [CGImage] = {
        let colours: [(CGFloat, CGFloat, CGFloat)] = [
            (0.98, 0.62, 0.72), (0.96, 0.36, 0.53), (0.87, 0.16, 0.30), (0.72, 0.08, 0.24),
        ]
        // The same petal lies flat, bends to one side, or curls across its width.
        let forms = [
            CGAffineTransform.identity,
            CGAffineTransform(a: 0.72, b: -0.02, c: -0.21, d: 1, tx: 0, ty: 0),
            CGAffineTransform(a: 0.95, b: 0.14, c: 0.12, d: 0.78, tx: 0, ty: 0),
        ]
        return colours.flatMap { red, green, blue -> [CGImage] in
            let base = CGColor(red: red * 0.68, green: green * 0.54, blue: blue * 0.69, alpha: 1)
            let face = CGColor(red: red, green: green, blue: blue, alpha: 1)
            let edge = CGColor(red: red * 0.65 + 0.35, green: green * 0.65 + 0.35,
                               blue: blue * 0.65 + 0.35, alpha: 1)
            guard let gradient = CGGradient(colorsSpace: colourSpace, colors: [base, face] as CFArray,
                                            locations: nil) else { return [] }
            return forms.compactMap { form in
                guard let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8,
                                              bytesPerRow: 0, space: colourSpace,
                                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
                else { return nil }
                context.translateBy(x: 16, y: 16)
                context.concatenate(form)
                context.translateBy(x: -16, y: -16)
                context.addPath(outline)
                context.clip()
                context.drawLinearGradient(gradient, start: CGPoint(x: 13, y: 3),
                                           end: CGPoint(x: 21, y: 26),
                                           options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
                context.setFillColor(edge)
                context.addPath(fold)
                context.fillPath()
                return context.makeImage()
            }
        }
    }()
}

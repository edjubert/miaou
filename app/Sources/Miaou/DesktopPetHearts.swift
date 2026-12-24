import AppKit

/// Floating hearts and Cupid's arrow use a click-through overlay above the pet.
final class DesktopPetHearts {
    private static let colors = [
        NSColor(srgbRed: 1, green: 0.32, blue: 0.53, alpha: 1),
        NSColor(srgbRed: 0.92, green: 0.24, blue: 0.45, alpha: 1),
        NSColor(srgbRed: 1, green: 0.47, blue: 0.66, alpha: 1),
    ]

    private struct Heart {
        let origin: CGPoint
        let destination: CGPoint
        let startedAt: TimeInterval
        let lifetime: TimeInterval
        let width: CGFloat
        let color: NSColor
        let isCelebration: Bool

        var flightBounds: CGRect {
            CGRect(x: min(origin.x, destination.x) - width / 2, y: min(origin.y, destination.y),
                   width: width + abs(destination.x - origin.x), height: width + abs(destination.y - origin.y))
        }

        func sprite(at now: TimeInterval, in frame: CGRect) -> Sprite? {
            guard now >= startedAt else { return nil }
            let progress = CGFloat((now - startedAt) / lifetime)
            let remaining = 1 - progress
            let distance = isCelebration ? 1 - remaining * remaining * remaining : progress
            let growth = min(progress / 0.15, 1)
            let pitch = width * (0.65 + 0.35 * growth) / 7
            let fade = max(0, (progress - 0.25) / 0.75)
            let x = origin.x + (destination.x - origin.x) * distance
            let y = origin.y + (destination.y - origin.y) * distance
            return Sprite(origin: CGPoint(x: x - pitch * 3.5 - frame.minX, y: y - frame.minY),
                          pitch: pitch, color: color, opacity: 1 - fade * fade)
        }
    }

    private struct Sprite {
        let origin: CGPoint
        let pitch: CGFloat
        let color: NSColor
        let opacity: CGFloat
    }

    private var hearts: [Heart] = []
    private var celebrationScreen: CGRect?
    private var overlay: (panel: DesktopPetPanel, view: HeartsView)?

    func emit(from origin: CGPoint, at now: TimeInterval) {
        let drift = CGFloat.random(in: 12...28) * (Bool.random() ? 1 : -1)
        let destination = CGPoint(x: origin.x + drift, y: origin.y + .random(in: 46...62))
        hearts.append(Heart(origin: origin, destination: destination, startedAt: now, lifetime: 1.1,
                            width: .random(in: 13...21), color: Self.colors.randomElement() ?? .systemPink,
                            isCelebration: false))
    }

    func emitKiss(from origin: CGPoint, at now: TimeInterval) {
        let paths: [(drift: CGFloat, rise: CGFloat, width: CGFloat)] = [
            (-17, 37, 11), (0, 49, 13), (17, 37, 11),
        ]
        for (index, path) in paths.enumerated() {
            let destination = CGPoint(x: origin.x + path.drift + .random(in: -4...4),
                                      y: origin.y + path.rise + .random(in: -4...4))
            hearts.append(Heart(origin: origin, destination: destination,
                                startedAt: now + Double(index) * 0.10, lifetime: 0.95,
                                width: path.width, color: Self.colors.randomElement() ?? .systemPink,
                                isCelebration: false))
        }
    }

    func celebrate(from origin: CGPoint, within screen: CGRect, at now: TimeInterval) {
        celebrationScreen = screen
        let columns = 12
        let rows = 8
        let cellWidth = screen.width / CGFloat(columns)
        let cellHeight = screen.height / CGFloat(rows)
        let sizeScale = min(max(min(screen.width, screen.height) / 900, 0.8), 1.6)
        // One destination per cell gives the burst an even spread across the display.
        for row in 0..<rows {
            for column in 0..<columns {
                let x = screen.minX + (CGFloat(column) + .random(in: 0.15...0.85)) * cellWidth
                let y = screen.minY + (CGFloat(row) + .random(in: 0.15...0.85)) * cellHeight
                hearts.append(Heart(origin: origin, destination: CGPoint(x: x, y: y),
                                    startedAt: now + .random(in: 0...0.12), lifetime: .random(in: 1.45...1.9),
                                    width: CGFloat.random(in: 15...33) * sizeScale,
                                    color: Self.colors.randomElement() ?? .systemPink, isCelebration: true))
            }
        }
    }

    func update(at now: TimeInterval, arrow: CupidArrow.Sprite? = nil) {
        hearts.removeAll { now - $0.startedAt >= $0.lifetime }
        guard !hearts.isEmpty || arrow != nil else {
            if overlay != nil { hide() }
            return
        }
        if celebrationScreen != nil, !hearts.contains(where: \.isCelebration) { celebrationScreen = nil }
        // Include the full flight paths to avoid resizing the window every frame.
        let frame = celebrationScreen
            ?? hearts.reduce(arrow?.bounds ?? .null) { $0.union($1.flightBounds) }.integral
        if overlay == nil {
            let panel = DesktopPetPanel(contentRect: frame, identifier: "miaou-desktop-hearts",
                                        title: L10n.t("desktopPet.headline"))
            panel.level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 1)
            let view = HeartsView(frame: CGRect(origin: .zero, size: frame.size))
            view.wantsLayer = true
            view.autoresizingMask = [.width, .height]
            panel.contentView = view
            overlay = (panel, view)
        }
        guard let (panel, view) = overlay else { return }
        if panel.frame != frame { panel.setFrame(frame, display: false) }
        view.sprites = hearts.compactMap { $0.sprite(at: now, in: panel.frame) }
        view.arrow = arrow
        view.overlayOrigin = panel.frame.origin
        view.needsDisplay = true
        if !panel.isVisible { panel.orderFrontRegardless() }
    }

    func hide() {
        hearts.removeAll()
        celebrationScreen = nil
        overlay?.panel.close()
        overlay = nil
    }

    private final class HeartsView: NSView {
        /// The heart's pixel rows, starting at the bottom tip.
        private static let rows = [[3...3], [2...4], [1...5], [0...6], [0...6], [1...2, 4...5]]
        var sprites: [Sprite] = []
        var arrow: CupidArrow.Sprite?
        var overlayOrigin = CGPoint.zero

        override func draw(_ dirtyRect: NSRect) {
            guard let context = NSGraphicsContext.current?.cgContext else { return }
            context.clear(dirtyRect)
            context.setShouldAntialias(false)
            for sprite in sprites {
                context.setFillColor(sprite.color.cgColor)
                context.setAlpha(sprite.opacity)
                drawHeart(at: sprite.origin, pitch: sprite.pitch, in: context)
            }
            if let arrow {
                context.setAlpha(1)
                let tip = CGPoint(x: arrow.tip.x - overlayOrigin.x, y: arrow.tip.y - overlayOrigin.y)
                CupidArt.drawFlyingArrow(in: context, tip: tip, cell: arrow.cell, angle: arrow.angle)
            }
        }

        private func drawHeart(at origin: CGPoint, pitch: CGFloat, in context: CGContext) {
            for (row, spans) in Self.rows.enumerated() {
                for span in spans {
                    context.fill(CGRect(x: origin.x + CGFloat(span.lowerBound) * pitch,
                                        y: origin.y + CGFloat(row) * pitch,
                                        width: CGFloat(span.count) * pitch, height: pitch))
                }
            }
        }
    }
}

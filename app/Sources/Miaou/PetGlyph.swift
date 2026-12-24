import AppKit
import CoreImage
import CoreImage.CIFilterBuiltins

/// A dotted pet glyph of the Vibe CLI banner (the petit chat, the chonk
/// shown for the "Le Chonk" model), re-rendered as small square dots
/// instead of braille characters.
///
/// A conforming type provides the grid size, the reference pose and the
/// animation transitions; this extension derives the frames and the
/// silhouettes, and implements the whole dot renderer shared by every pet.
///
/// Geometry: the pose is centered in a square of `square`x`square` cells
/// fitted in the shared 24x24 viewBox, so the cell pitch is 24/square.
/// Each cell renders as a centered square dot of 0.85 cell, leaving an
/// even gap. The dot rects used by the desktop pet and the widget keep at
/// least 1 pt of gap, so small renders never merge adjacent pixels.
/// Each glyph's grid height divides the rows into five palette
/// bands, from gold at the top to red at the bottom.
protocol PetGlyph {
    static var gridW: Int { get }
    static var gridH: Int { get }

    /// Reference pose cells as (col, row).
    static var cells: [(col: Int, row: Int)] { get }

    /// Animation transitions. Each entry removes and adds cells. Applying
    /// them in order, then looping back to the first, is an exact cycle:
    /// the animation is periodic.
    static var transitions: [(remove: [(col: Int, row: Int)], add: [(col: Int, row: Int)])] { get }

    /// Side of the square cell grid the pose is centered in.
    static var square: CGFloat { get }

    /// Crop of the square used by the menu bar and banner variants.
    static var barWindow: CGRect { get }

    /// Top row of the pose: a rising decoration's crop starts half a cell
    /// above it, and the bare crop equals the bar crop only when this is the
    /// pose's top row. For the cats it is the head's top row.
    static var crownTop: Int { get }

    /// Columns the head spans, used to centre that hat.
    static var crownColumns: ClosedRange<Int> { get }

    /// Columns of the torso, between the tail and the head: the winter jumper
    /// covers them and leaves both ends of the cat bare.
    static var bodyColumns: ClosedRange<Int> { get }

    /// The pet's tones in its colour mode. The cats take the brand ramp; a
    /// pet with its own colours appends them after the ramp.
    static func palette(colored: Bool, zombie: Bool) -> [NSColor]

    /// The tone of one cell, as an index into `palette(colored:zombie:)`.
    /// The cats colour by row; the nemochonk colours by part.
    static func tone(for cell: (col: Int, row: Int)) -> Int

    /// Cells whose presence means the pet is awake. The walk cycle keeps only
    /// the frames holding all of them: raised ears for the cats, open eyes
    /// for the nemochonk.
    static var awakeCells: [(col: Int, row: Int)] { get }
}

/// A protocol extension cannot store properties; the shared CIContext
/// (expensive to create) lives here.
enum PetRenderCache {
    static let ciContext = CIContext()
}

extension PetGlyph {
    /// The brand ramp, or the zombie one on Halloween.
    static func palette(colored: Bool, zombie: Bool) -> [NSColor] {
        zombie ? MistralLogo.zombie : (colored ? MistralLogo.brand : MistralLogo.grayscale)
    }

    /// The cats take their colour from the row: gold at the top, red at the
    /// bottom of the grid.
    static func tone(for cell: (col: Int, row: Int)) -> Int {
        min(4, cell.row * 5 / gridH)
    }

    /// No awake cells by default: a glyph that declares none walks on every
    /// frame but the departure pose.
    static var awakeCells: [(col: Int, row: Int)] { [] }

    /// All states of the animation, state 0 being the reference pose.
    /// The cycle is periodic on states 1...N: after the last state, the
    /// first transition leads back to the second one. State 0 is only the
    /// departure pose and never comes back.
    static var frames: [[(col: Int, row: Int)]] {
        func key(_ c: (col: Int, row: Int)) -> Int { c.col * 32 + c.row }
        var current = Set(cells.map(key))
        var result = [cells]
        for t in transitions {
            current.subtract(t.remove.map(key))
            current.formUnion(t.add.map(key))
            result.append(current.sorted().map { ($0 / 32, $0 % 32) })
        }
        return result
    }

    /// One Int per (col, row) cell, the packing used by `frames`.
    static func key(_ c: (col: Int, row: Int)) -> Int { c.col * 32 + c.row }

    /// Silhouette of a pose: its own cells plus the empty cells they
    /// enclose, i.e. every cell a flood fill from the grid border cannot
    /// reach. The menu bar fills this silhouette black so the pet body
    /// reads solid behind the dots; the banner keeps the bare dot grid.
    static func silhouette(_ glyph: [(col: Int, row: Int)]) -> [(col: Int, row: Int)] {
        let occupied = Set(glyph.map(key))
        var reached = Set<Int>()
        var queue: [Int] = []
        func visitIfEmpty(_ col: Int, _ row: Int) {
            guard col >= 0, col < gridW, row >= 0, row < gridH else { return }
            let k = key((col, row))
            guard !occupied.contains(k), !reached.contains(k) else { return }
            reached.insert(k)
            queue.append(k)
        }
        for col in 0..<gridW {
            visitIfEmpty(col, 0)
            visitIfEmpty(col, gridH - 1)
        }
        for row in 0..<gridH {
            visitIfEmpty(0, row)
            visitIfEmpty(gridW - 1, row)
        }
        while let k = queue.popLast() {
            let col = k / 32
            let row = k % 32
            visitIfEmpty(col + 1, row)
            visitIfEmpty(col - 1, row)
            visitIfEmpty(col, row + 1)
            visitIfEmpty(col, row - 1)
        }
        var result = glyph
        for col in 0..<gridW {
            for row in 0..<gridH {
                let k = key((col, row))
                if !occupied.contains(k), !reached.contains(k) {
                    result.append((col, row))
                }
            }
        }
        return result
    }

    /// Per-frame silhouettes, in `frames` order.
    static var silhouettes: [[(col: Int, row: Int)]] { frames.map(silhouette) }

    /// Reference bounding box of the pose, used to center every frame:
    /// computing it per frame would make the pet jump around.
    private static var minCol: Int { cells.map(\.col).min()! }
    private static var maxCol: Int { cells.map(\.col).max()! }
    private static var minRow: Int { cells.map(\.row).min()! }
    private static var maxRow: Int { cells.map(\.row).max()! }

    /// Row the pet stands on, before any rows added by a decoration.
    static var pawsRow: Int { maxRow }

    /// Margins that center the pose in the square grid.
    private static var marginX: CGFloat { (square - CGFloat(maxCol - minCol + 1)) / 2 }
    private static var marginY: CGFloat { (square - CGFloat(maxRow - minRow + 1)) / 2 }

    /// Top edge of a glyph row, in square coordinates.
    private static func cellTop(row: Int) -> CGFloat {
        marginY + CGFloat(row - minRow)
    }

    /// The bar crop grown to fit a decoration: half a cell above its highest
    /// row, as many rows as the gear asks for past the row the pet stands on,
    /// and the columns its ski tips reach past the paws.
    static func window(for decoration: PetDecoration) -> CGRect {
        let top = cellTop(row: crownTop - decoration.rise) - 0.5
        let bottom = max(barWindow.maxY,
                         cellTop(row: pawsRow + 1 + decoration.drop))
        let side = CGFloat(decoration.reach)
        return CGRect(x: barWindow.minX - side, y: top,
                      width: barWindow.width + side * 2, height: bottom - top)
    }

    /// The bar crop grown upward to fit the Santa hat.
    static var hatWindow: CGRect { window(for: .santaHat) }

    static func draw(in context: CGContext, size: CGFloat, palette: [NSColor]) {
        draw(cells: cells, in: context,
             window: CGRect(x: 0, y: 0, width: square, height: square),
             cell: size / square, palette: palette)
    }

    static func draw(frame: Int, in context: CGContext, size: CGFloat, palette: [NSColor]) {
        let index = min(max(frame, 0), frames.count - 1)
        draw(cells: frames[index], in: context,
             window: CGRect(x: 0, y: 0, width: square, height: square),
             cell: size / square, palette: palette)
    }

    /// Menu bar and banner window: the band of the square around the
    /// pose. The pets are wide, so a square image leaves them small:
    /// this window crops the margins around the pose. Each pet declares
    /// its own `barWindow`. The pose fills about 9 tenths of the bar
    /// height.
    static func drawBar(frame: Int, in context: CGContext, pixels: CGSize, palette: [NSColor]) {
        let index = min(max(frame, 0), frames.count - 1)
        let cell = CGFloat(pixels.height) / barWindow.height
        // The bar variant alone paints a backdrop behind the pet: the
        // silhouette blurred into a halo. The banner draws bare dots.
        blurBehind(silhouettes[index], in: context, pixels: pixels, cell: cell)
        draw(cells: frames[index], in: context,
             window: barWindow,
             cell: cell,
             palette: palette)
    }

    /// Dot geometry in a top-left-origin SwiftUI box, using the same
    /// fixed crop as the banner so changing poses never shifts the pet.
    /// Dots keep at least 1 pt between them so small sizes stay readable.
    /// With a backing `scale`, the grid snaps to whole device pixels and
    /// the gap to an even number of device pixels (at least two), so
    /// non-antialiased drawing never merges adjacent dots. `window`
    /// overrides the crop, for the taller Santa hat variant.
    static func dotRects(frame: Int, size: CGSize, scale: CGFloat = 0,
                         window: CGRect? = nil) -> [(rect: CGRect, tone: Int)] {
        let index = min(max(frame, 0), frames.count - 1)
        return dotRects(cells: frames[index], size: size, minimumGap: 1, scale: scale,
                        window: window ?? barWindow)
    }

    /// Dot rectangles of arbitrary cells of the grid, on the same lattice
    /// as the pose: the Santa hat sits above the reference rows, outside
    /// the glyph.
    static func cellRects(_ cells: [(col: Int, row: Int)], size: CGSize,
                          scale: CGFloat = 0, window: CGRect? = nil) -> [CGRect] {
        dotRects(cells: cells, size: size, minimumGap: 1, scale: scale,
                 window: window ?? barWindow).map(\.rect)
    }

    /// The dot grid metrics for a render of `size` at a backing `scale`:
    /// cell pitch and margin between dots. Shared by the pet and its
    /// speech bubble so their pixels match.
    static func dotMetrics(size: CGSize, scale: CGFloat = 0, window: CGRect? = nil)
        -> (cell: CGFloat, gap: CGFloat) {
        let (cell, _, _) = grid(size: size, scale: scale, window: window ?? barWindow)
        return (cell, dotGap(cell: cell, minimumGap: 1, scale: scale))
    }

    /// The glass backdrop of the desktop pet: each silhouette cell shrunk
    /// to its dot and extended into the gaps toward neighboring cells, so
    /// the backdrop fills the body and the dot gaps without sticking out
    /// past the outermost dots.
    static func glassRects(frame: Int, size: CGSize, scale: CGFloat = 0,
                           window: CGRect? = nil) -> [CGRect] {
        let index = min(max(frame, 0), frames.count - 1)
        let (cell, offsetX, offsetY) = grid(size: size, scale: scale, window: window ?? barWindow)
        let inset = dotGap(cell: cell, minimumGap: 1, scale: scale) / 2
        let cells = silhouettes[index]
        let keys = Set(cells.map(key))
        return cells.map { c in
            var rect = cellRect(col: c.col, row: c.row, cell: cell,
                                offsetX: offsetX, offsetY: offsetY,
                                window: window ?? barWindow)
                .insetBy(dx: inset, dy: inset)
            // Each extension fills the gap toward a neighbour while keeping
            // the far edge bit-exact, so the backdrop's bounding box stays
            // exactly the dots' box.
            if keys.contains(key((c.col + 1, c.row))) { rect.size.width += inset }
            if keys.contains(key((c.col - 1, c.row))) {
                let maxX = rect.maxX
                rect.origin.x -= inset
                rect.size.width = maxX - rect.origin.x
            }
            if keys.contains(key((c.col, c.row + 1))) { rect.size.height += inset }
            if keys.contains(key((c.col, c.row - 1))) {
                let maxY = rect.maxY
                rect.origin.y -= inset
                rect.size.height = maxY - rect.origin.y
            }
            return rect
        }
    }

    /// All possible dots have stable identities and positions; only
    /// their opacity changes when WidgetKit advances to another pose.
    static func dotSlots(size: CGSize) -> [(id: Int, rect: CGRect, tone: Int)] {
        let animationCells = Set(frames.flatMap { $0.map(key) }).sorted().map {
            (col: $0 / 32, row: $0 % 32)
        }
        return zip(animationCells, dotRects(cells: animationCells, size: size, minimumGap: 1,
                                            window: barWindow)).map {
            (key($0.0), $0.1.rect, $0.1.tone)
        }
    }

    /// The cell grid fitted in `size`: cell pitch and centering offsets.
    /// With a backing `scale`, the grid snaps down to whole device pixels
    /// so the pet still fits the view.
    private static func grid(size: CGSize, scale: CGFloat, window: CGRect)
        -> (cell: CGFloat, offsetX: CGFloat, offsetY: CGFloat) {
        var cell = min(size.width / window.width, size.height / window.height)
        var offsetX = (size.width - window.width * cell) / 2
        var offsetY = (size.height - window.height * cell) / 2
        if scale > 0 {
            cell = floor(cell * scale) / scale
            offsetX = round(offsetX * scale) / scale
            offsetY = round(offsetY * scale) / scale
        }
        return (cell, offsetX, offsetY)
    }

    /// The full cell of a grid position, in top-left-origin coordinates.
    private static func cellRect(col: Int, row: Int, cell: CGFloat,
                                 offsetX: CGFloat, offsetY: CGFloat,
                                 window: CGRect) -> CGRect {
        let x = offsetX + (marginX + CGFloat(col - minCol) - window.minX) * cell
        let y = offsetY + (marginY + CGFloat(row - minRow) - window.minY) * cell
        return CGRect(x: x, y: y, width: cell, height: cell)
    }

    /// The margin between dots: 15% of a cell, but never below
    /// `minimumGap`. With a backing `scale`, snapped to an even number of
    /// device pixels (at least two), so drawing without antialiasing keeps
    /// a visible margin between dots.
    private static func dotGap(cell: CGFloat, minimumGap: CGFloat, scale: CGFloat) -> CGFloat {
        var gap = max(cell * 0.15, minimumGap)
        if scale > 0 {
            var gapPixels = Int(round(gap * scale))
            if gapPixels < 2 { gapPixels = 2 }
            if gapPixels % 2 == 1 { gapPixels += 1 }
            gap = CGFloat(gapPixels) / scale
        }
        return gap
    }

    private static func dotRects(cells: [(col: Int, row: Int)],
                                 size: CGSize,
                                 minimumGap: CGFloat = 0,
                                 scale: CGFloat = 0,
                                 window: CGRect) -> [(rect: CGRect, tone: Int)] {
        let (cell, offsetX, offsetY) = grid(size: size, scale: scale, window: window)
        let inset = dotGap(cell: cell, minimumGap: minimumGap, scale: scale) / 2
        return cells.map { c in
            let rect = cellRect(col: c.col, row: c.row, cell: cell,
                                offsetX: offsetX, offsetY: offsetY,
                                window: window)
                .insetBy(dx: inset, dy: inset)
            return (rect, tone(for: c))
        }
    }

    /// Banner variant: the same crop as the bar, without the halo.
    static func drawBanner(frame: Int, in context: CGContext, pixels: CGSize, palette: [NSColor]) {
        let index = min(max(frame, 0), frames.count - 1)
        draw(cells: frames[index], in: context,
             window: barWindow,
             cell: CGFloat(pixels.height) / barWindow.height,
             palette: palette)
    }

    /// Halo of the bar icon: the silhouette blurred into a soft dark
    /// glow, full strength around the pet and reduced to a faint tint
    /// inside it, so the dots read over any bar background without a
    /// solid fill. The banner draws no halo at all.
    private static func blurBehind(_ glyph: [(col: Int, row: Int)],
                                   in context: CGContext,
                                   pixels: CGSize,
                                   cell: CGFloat) {
        let canvas = CGRect(origin: .zero, size: pixels)
        // The glow carrier: the silhouette blurred into a soft blob.
        fill(silhouette: glyph, in: context, window: barWindow, cell: cell,
             color: NSColor.black.withAlphaComponent(0.65))
        guard let dark = context.makeImage() else { return }
        context.clear(canvas)
        // The split mask: the same silhouette in white. CIBlendWithMask
        // keys on the mask's luminance, and the fill above is black.
        fill(silhouette: glyph, in: context, window: barWindow, cell: cell,
             color: NSColor.white)
        guard let white = context.makeImage() else { return }
        context.clear(canvas)
        guard let halo = gaussianBlur(CIImage(cgImage: dark), radius: cell * 0.8),
              let mask = gaussianBlur(CIImage(cgImage: white), radius: cell * 0.35)
        else { return }
        // The interior share of the glow, fainter than the outside.
        let tint = CIFilter.colorMatrix()
        tint.inputImage = halo
        tint.aVector = CIVector(x: 0, y: 0, z: 0, w: 0.4)
        guard let interior = tint.outputImage else { return }
        // Full glow outside the feathered mask, faint glow inside it.
        let blend = CIFilter.blendWithMask()
        blend.inputImage = interior
        blend.backgroundImage = halo
        blend.maskImage = mask
        guard let output = blend.outputImage,
              let haloImage = PetRenderCache.ciContext.createCGImage(output, from: canvas) else { return }
        context.draw(haloImage, in: canvas)
    }

    private static func gaussianBlur(_ image: CIImage, radius: CGFloat) -> CIImage? {
        let filter = CIFilter.gaussianBlur()
        filter.inputImage = image
        filter.radius = Float(radius)
        return filter.outputImage
    }

    /// Full-cell rectangles of `glyph` painted `color`, mirroring the
    /// geometry of `draw`. Rects overlap a hair so antialiasing leaves
    /// no seams between adjacent cells.
    private static func fill(silhouette glyph: [(col: Int, row: Int)],
                             in context: CGContext,
                             window: CGRect,
                             cell: CGFloat,
                             color: NSColor) {
        let height = window.height * cell
        let overlap = cell * 0.1
        context.setFillColor(color.cgColor)
        for c in glyph {
            let x = (marginX + CGFloat(c.col - minCol) - window.minX) * cell
            let top = (marginY + CGFloat(c.row - minRow) - window.minY) * cell
            let rect = CGRect(
                x: x - overlap,
                y: height - top - cell - overlap,
                width: cell + 2 * overlap,
                height: cell + 2 * overlap
            )
            context.fill(rect)
        }
    }

    private static func draw(cells glyph: [(col: Int, row: Int)],
                             in context: CGContext,
                             window: CGRect,
                             cell: CGFloat,
                             palette: [NSColor]) {
        let dot = cell * 0.85
        let inset = (cell - dot) / 2
        let height = window.height * cell
        for c in glyph {
            let x = (marginX + CGFloat(c.col - minCol) - window.minX) * cell + inset
            let top = (marginY + CGFloat(c.row - minRow) - window.minY) * cell + inset
            let rect = CGRect(x: x, y: height - top - dot, width: dot, height: dot)
            context.setFillColor(palette[tone(for: c)].cgColor)
            context.fill(rect)
        }
    }
}

/// The animated pet glyphs: the petit chat, the chonk that Vibe shows when
/// the active model is "Le Chonk", and the nemochonk, a clownfish body with
/// a cat's head.
enum BarPet: String, Codable, CaseIterable, Identifiable, Sendable {
    case chaton
    case chonk
    case nemochonk

    var id: String { rawValue }

    var frameCount: Int {
        switch self {
        case .chaton: return Chaton.transitions.count + 1
        case .chonk: return Chonk.transitions.count + 1
        case .nemochonk: return Nemochonk.transitions.count + 1
        }
    }

    /// All states of the animation, state 0 being the reference pose.
    var frames: [[(col: Int, row: Int)]] {
        switch self {
        case .chaton: return Chaton.frames
        case .chonk: return Chonk.frames
        case .nemochonk: return Nemochonk.frames
        }
    }

    /// The pose the pet freezes on when it does not move: head down, eyes
    /// closed for the chaton; for the chonk the reference lying pose, on
    /// which its cycle closes; for the nemochonk a blink.
    var restFrame: Int {
        switch self {
        case .chaton: return 14
        case .chonk: return frameCount - 1
        case .nemochonk: return Nemochonk.restFrame
        }
    }

    /// Next state in the cycle. The animation is periodic on states
    /// 1...N: after the last state, the first transition brings back the
    /// second one. State 0 is only the departure pose.
    func nextFrame(after frame: Int) -> Int {
        frame == frameCount - 1 ? 1 : frame + 1
    }

    /// The bar/banner crop of this pet's square.
    var barWindow: CGRect {
        switch self {
        case .chaton: return Chaton.barWindow
        case .chonk: return Chonk.barWindow
        case .nemochonk: return Nemochonk.barWindow
        }
    }

    var gridHeight: Int {
        switch self {
        case .chaton: return Chaton.gridH
        case .chonk: return Chonk.gridH
        case .nemochonk: return Nemochonk.gridH
        }
    }

    /// Top row of the head when the pet holds it up.
    var crownTop: Int {
        switch self {
        case .chaton: return Chaton.crownTop
        case .chonk: return Chonk.crownTop
        case .nemochonk: return Nemochonk.crownTop
        }
    }

    /// Columns the head spans, used to centre the Santa hat.
    var crownColumns: ClosedRange<Int> {
        switch self {
        case .chaton: return Chaton.crownColumns
        case .chonk: return Chonk.crownColumns
        case .nemochonk: return Nemochonk.crownColumns
        }
    }

    /// Columns of the torso, between the tail and the head.
    var bodyColumns: ClosedRange<Int> {
        switch self {
        case .chaton: return Chaton.bodyColumns
        case .chonk: return Chonk.bodyColumns
        case .nemochonk: return Nemochonk.bodyColumns
        }
    }

    /// True when the torso's last column runs along the face.
    var wrapsFace: Bool {
        switch self {
        case .chaton: return Chaton.wrapsFace
        case .chonk: return Chonk.wrapsFace
        case .nemochonk: return Nemochonk.wrapsFace
        }
    }

    /// The pet's tones in its colour mode: the brand ramp for the cats, the
    /// ramp plus the clownfish tones for the nemochonk.
    func palette(colored: Bool, zombie: Bool) -> [NSColor] {
        switch self {
        case .chaton: return Chaton.palette(colored: colored, zombie: zombie)
        case .chonk: return Chonk.palette(colored: colored, zombie: zombie)
        case .nemochonk: return Nemochonk.palette(colored: colored, zombie: zombie)
        }
    }

    /// The tone of one cell, as an index into `palette(colored:zombie:)`.
    func tone(for cell: (col: Int, row: Int)) -> Int {
        switch self {
        case .chaton: return Chaton.tone(for: cell)
        case .chonk: return Chonk.tone(for: cell)
        case .nemochonk: return Nemochonk.tone(for: cell)
        }
    }

    /// Cells of the reference pose, the one the pet rests on.
    private var restCells: [(col: Int, row: Int)] {
        switch self {
        case .chaton: return Chaton.cells
        case .chonk: return Chonk.cells
        case .nemochonk: return Nemochonk.cells
        }
    }

    /// Cells whose presence means the pet is awake: raised ears for the cats,
    /// open eyes for the nemochonk.
    var awakeCells: [(col: Int, row: Int)] {
        switch self {
        case .chaton: return Chaton.awakeCells
        case .chonk: return Chonk.awakeCells
        case .nemochonk: return Nemochonk.awakeCells
        }
    }

    /// Frames the walk cycle may use: the ones holding every awake cell.
    var walkingFrames: [Int] {
        let awake = Set(awakeCells.map { $0.col * 32 + $0.row })
        let states = frames
        return states.indices.filter { index in
            index > 0 && awake.isSubset(of: Set(states[index].map { $0.col * 32 + $0.row }))
        }
    }

    /// Vertical bob while moving, in points above the screen edge. The cats
    /// bounce on their paws with a quick absolute sine; the fish undulates
    /// as it swims, wider and far slower, never below the edge.
    func bobOffset(at time: TimeInterval) -> CGFloat {
        switch self {
        case .chaton, .chonk:
            return CGFloat(abs(sin(time * .pi / 0.48))) * 1.5
        case .nemochonk:
            return CGFloat(1 + sin(time * 2 * .pi / 2.4)) * 2
        }
    }

    /// Seconds between two frames of the walk cycle: the fish wags its tail
    /// lazily while it glides.
    var walkFrameInterval: TimeInterval {
        switch self {
        case .chaton, .chonk: return PetAnimation.frameInterval
        case .nemochonk: return PetAnimation.frameInterval * 3
        }
    }

    /// Where the decoration hangs for one pose: it follows a nodding head
    /// down instead of floating above it. The widest run on the reference
    /// pose's bottom row gives a stable stance and excludes the chonk's tail.
    func decorationAnchor(for cells: [(col: Int, row: Int)]) -> DecorationAnchor {
        let crown = cells.filter { crownColumns.contains($0.col) }.map(\.row).min() ?? crownTop
        let middle = (crownColumns.lowerBound + crownColumns.upperBound) / 2
        let feet = cells.map(\.row).max() ?? crownTop
        let rest = restCells
        let restFeet = rest.map(\.row).max() ?? feet
        let standing = Set(rest.filter { $0.row == restFeet }.map(\.col))
        let stance = widestRun(in: standing)
        return DecorationAnchor(headRow: crown, headCol: middle, feetRow: feet,
                                feetLeft: stance?.first ?? middle,
                                feetRight: stance?.last ?? middle,
                                bodyLeft: bodyColumns.lowerBound,
                                bodyRight: bodyColumns.upperBound,
                                wrapsFace: wrapsFace)
    }

    /// The silhouette of a pose: its cells plus the empty cells they enclose.
    func silhouette(for cells: [(col: Int, row: Int)]) -> [(col: Int, row: Int)] {
        switch self {
        case .chaton: return Chaton.silhouette(cells)
        case .chonk: return Chonk.silhouette(cells)
        case .nemochonk: return Nemochonk.silhouette(cells)
        }
    }

    /// Cells of a decoration for one pose: the anchor places it, the
    /// silhouette lets a knit cover the body itself, and the pose's own cells
    /// stay visible where the knit runs along the face.
    func decorationDots(for cells: [(col: Int, row: Int)],
                        decoration: PetDecoration) -> [DecorationDot] {
        let solid = Set(cells.map { $0.col * 32 + $0.row })
        return decoration.dots(anchor: decorationAnchor(for: cells),
                               body: silhouette(for: cells), solid: solid)
    }

    /// The bar crop grown to fit a decoration.
    func window(for decoration: PetDecoration) -> CGRect {
        switch self {
        case .chaton: return Chaton.window(for: decoration)
        case .chonk: return Chonk.window(for: decoration)
        case .nemochonk: return Nemochonk.window(for: decoration)
        }
    }

    /// The bar crop grown upward to fit the hat.
    var hatWindow: CGRect {
        switch self {
        case .chaton: return Chaton.hatWindow
        case .chonk: return Chonk.hatWindow
        case .nemochonk: return Nemochonk.hatWindow
        }
    }

    /// Dot rectangles of arbitrary cells of this pet's lattice, on the
    /// same grid as its poses.
    func cellRects(_ cells: [(col: Int, row: Int)], size: CGSize,
                   scale: CGFloat = 0, window: CGRect) -> [CGRect] {
        switch self {
        case .chaton: return Chaton.cellRects(cells, size: size, scale: scale, window: window)
        case .chonk: return Chonk.cellRects(cells, size: size, scale: scale, window: window)
        case .nemochonk: return Nemochonk.cellRects(cells, size: size, scale: scale, window: window)
        }
    }

    /// Dot rectangles of one frame, each with the tone it takes.
    func dotRects(frame: Int, size: CGSize, scale: CGFloat = 0,
                  window: CGRect? = nil) -> [(rect: CGRect, tone: Int)] {
        switch self {
        case .chaton: return Chaton.dotRects(frame: frame, size: size, scale: scale, window: window)
        case .chonk: return Chonk.dotRects(frame: frame, size: size, scale: scale, window: window)
        case .nemochonk: return Nemochonk.dotRects(frame: frame, size: size, scale: scale,
                                                   window: window)
        }
    }

    /// The glass backdrop of one frame, on the same grid as its dots.
    func glassRects(frame: Int, size: CGSize, scale: CGFloat = 0,
                    window: CGRect? = nil) -> [CGRect] {
        switch self {
        case .chaton: return Chaton.glassRects(frame: frame, size: size, scale: scale, window: window)
        case .chonk: return Chonk.glassRects(frame: frame, size: size, scale: scale, window: window)
        case .nemochonk: return Nemochonk.glassRects(frame: frame, size: size, scale: scale,
                                                     window: window)
        }
    }

    func visibleDots(frame: Int) -> Set<Int> {
        let index = min(max(frame, 0), frameCount - 1)
        return Set(frames[index].map { $0.col * 32 + $0.row })
    }

    func dotSlots(size: CGSize) -> [(id: Int, rect: CGRect, tone: Int)] {
        switch self {
        case .chaton: return Chaton.dotSlots(size: size)
        case .chonk: return Chonk.dotSlots(size: size)
        case .nemochonk: return Nemochonk.dotSlots(size: size)
        }
    }

    func dotMetrics(size: CGSize, scale: CGFloat = 0, window: CGRect? = nil)
        -> (cell: CGFloat, gap: CGFloat) {
        switch self {
        case .chaton: return Chaton.dotMetrics(size: size, scale: scale, window: window)
        case .chonk: return Chonk.dotMetrics(size: size, scale: scale, window: window)
        case .nemochonk: return Nemochonk.dotMetrics(size: size, scale: scale, window: window)
        }
    }

    func drawBar(frame: Int, in context: CGContext, pixels: CGSize, palette: [NSColor]) {
        switch self {
        case .chaton: Chaton.drawBar(frame: frame, in: context, pixels: pixels, palette: palette)
        case .chonk: Chonk.drawBar(frame: frame, in: context, pixels: pixels, palette: palette)
        case .nemochonk: Nemochonk.drawBar(frame: frame, in: context, pixels: pixels,
                                           palette: palette)
        }
    }

    func drawBanner(frame: Int, in context: CGContext, pixels: CGSize, palette: [NSColor]) {
        switch self {
        case .chaton: Chaton.drawBanner(frame: frame, in: context, pixels: pixels, palette: palette)
        case .chonk: Chonk.drawBanner(frame: frame, in: context, pixels: pixels, palette: palette)
        case .nemochonk: Nemochonk.drawBanner(frame: frame, in: context, pixels: pixels,
                                              palette: palette)
        }
    }
}

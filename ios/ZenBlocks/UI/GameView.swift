import UIKit

protocol GameViewListener: AnyObject {
    func onPickUp()
    /** Called just before a piece is placed (so the level clock can be brought up to date). */
    func onBeforeMove()
    func onDropBack()
    func onMove(_ result: MoveResult)
}

/**
 * Draws the board and the tray, handles dragging pieces, and plays all the
 * in-game animations: pieces popping in, lines dissolving into petals,
 * floating score text, new pieces growing into the tray. A port of the
 * Android GameView.
 *
 * Animations are driven by the clock in draw(_:), with a display link that
 * runs only while something is moving, so many can overlap cheaply.
 */
final class GameView: UIView {

    weak var listener: GameViewListener?

    var game: GameState? {
        didSet {
            resetAnimations()
            spawnTray(clock())
            requestFrame()
        }
    }

    /** The first-game hint over the empty board. */
    var hintText = "Drag a piece onto the board"

    private let palette = Palette.blocks
    private let lightPalette = Palette.blocks.map { Palette.blend($0, Palette.white, 0.45) }
    private let darkPalette = Palette.blocks.map { Palette.blend($0, Palette.black, 0.28) }

    // ---- Layout ----
    private var boardRect = CGRect.zero
    private var cell: CGFloat = 0
    private var slotRects = Array(repeating: CGRect.zero, count: GameState.traySize)
    private var trayCell: CGFloat = 0
    private var boardSize = Board.defaultSize
    private var laidOutSize = CGSize.zero

    private var panelColor = Palette.boardPanel
    private var emptyColor: UInt32 = 0xFF23_2B3B

    // ---- Dragging ----
    private var dragSlot = -1
    private var dragPoint = CGPoint.zero
    private var dragStart: Double = 0
    private var ghostRow = -1
    private var ghostCol = -1
    private var previewRows: [Int] = []
    private var previewCols: [Int] = []

    // ---- Animations (times in milliseconds, from clock()) ----
    private var popStart = Array(repeating: 0.0, count: 64)

    private struct Clearing {
        let row: Int, col: Int, color: Int
        let start: Double
    }
    private var clearing: [Clearing] = []

    private struct Particle {
        let x: CGFloat, y: CGFloat, vx: CGFloat, vy: CGFloat
        let rot: CGFloat, spin: CGFloat, size: CGFloat
        let color: Int
        let start: Double, life: Double
        let gravity: CGFloat
    }
    private var particles: [Particle] = []

    private struct FloatText {
        let text: String
        let x: CGFloat, y: CGFloat
        let color: UInt32
        let size: CGFloat
        let start: Double
    }
    private var texts: [FloatText] = []

    private var slotSpawn = Array(repeating: 0.0, count: GameState.traySize)

    private struct Returning {
        let slot: Int
        let left: CGFloat, top: CGFloat, cellSize: CGFloat
        let start: Double
    }
    private var returning: Returning?
    private var shakeStart: Double = 0
    private var shakeAmp: CGFloat = 0
    private var glowStart: Double = 0
    private var glowColor = Palette.white

    private var link: CADisplayLink?

    private static let liftMs = 120.0
    private static let popMs = 300.0
    private static let clearDelayMs = 90.0
    private static let dissolveMs = 420.0
    private static let returnMs = 200.0
    private static let spawnMs = 340.0
    private static let textMs = 1000.0

    override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = false
        backgroundColor = .clear
        contentMode = .redraw
        isMultipleTouchEnabled = false
        isAccessibilityElement = true
        accessibilityLabel = "Game board. Drag pieces from the tray onto the grid."
        let target = LinkTarget()
        target.view = self
        let link = CADisplayLink(target: target, selector: #selector(LinkTarget.tick))
        link.isPaused = true
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    deinit {
        link?.invalidate()
    }

    private final class LinkTarget: NSObject {
        weak var view: GameView?
        @objc func tick() { view?.setNeedsDisplay() }
    }

    private func clock() -> Double {
        let now = CACurrentMediaTime() * 1000
        #if DEBUG
        if let clockLimit { return min(now, clockLimit) }
        #endif
        return now
    }

    private func requestFrame() {
        setNeedsDisplay()
        link?.isPaused = false
    }

    /** Tints the board to suit the background colour base. */
    func setSurfaceColor(_ base: UInt32) {
        panelColor = Palette.blend(base, Palette.black, 0.42)
        emptyColor = Palette.blend(base, Palette.white, 0.07)
        setNeedsDisplay()
    }

    private func resetAnimations() {
        for i in popStart.indices { popStart[i] = 0 }
        clearing.removeAll(); particles.removeAll(); texts.removeAll()
        returning = nil; dragSlot = -1; ghostRow = -1
        previewRows = []; previewCols = []
    }

    // ------------------------------------------------------------------ layout

    override func layoutSubviews() {
        super.layoutSubviews()
        let w = bounds.width, h = bounds.height
        guard w > 0, h > 0 else { return }
        let pad: CGFloat = 16
        boardSize = game?.board.size ?? Board.defaultSize
        let landscape = w > h * 1.15
        if landscape {
            let side = min(h - 2 * pad, (w - 3 * pad) * 0.62)
            let trayWidth = min(w - side - 3 * pad, side * 0.5)
            let totalWidth = side + pad + trayWidth
            let left = (w - totalWidth) / 2
            boardRect = CGRect(x: left, y: (h - side) / 2, width: side, height: side)
            let slotH = side / CGFloat(GameState.traySize)
            for i in slotRects.indices {
                slotRects[i] = CGRect(x: boardRect.maxX + pad, y: boardRect.minY + CGFloat(i) * slotH,
                                      width: trayWidth, height: slotH)
            }
        } else {
            let side = min(w - 2 * pad, (h - 3 * pad) * 0.70)
            let trayHeight = min(h - side - 3 * pad, side * 0.52)
            let totalHeight = side + pad + trayHeight
            let top = max(pad * 0.5, (h - totalHeight) / 2 - pad)
            boardRect = CGRect(x: (w - side) / 2, y: top, width: side, height: side)
            let slotW = side / CGFloat(GameState.traySize)
            for i in slotRects.indices {
                slotRects[i] = CGRect(x: boardRect.minX + CGFloat(i) * slotW, y: boardRect.maxY + pad,
                                      width: slotW, height: trayHeight)
            }
        }
        cell = boardRect.width / CGFloat(boardSize)
        let slot = slotRects[0]
        trayCell = min(cell * 0.62, min(slot.width, slot.height) / 5.2)
        #if DEBUG
        // For ReviewDemoUITests: board left, top, square size, then each tray slot's centre.
        accessibilityValue = ([boardRect.minX, boardRect.minY, cell] + slotRects.flatMap { [$0.midX, $0.midY] })
            .map { String(format: "%.1f", $0) }.joined(separator: ",")
        #endif
        // A rotation mid-drag would leave the piece in a stale place.
        if bounds.size != laidOutSize {
            laidOutSize = bounds.size
            dragSlot = -1; ghostRow = -1; returning = nil
        }
        setNeedsDisplay()
    }

    // ------------------------------------------------------------------ store screenshots

    #if DEBUG
    /** When set, animations stop at this clock() time (for screenshots of one exact frame). */
    private var clockLimit: Double?

    /**
     * Holds the piece in slot as if a finger were dragging it so its top-left
     * square lands at row, col, moved by nudge squares (so both the lifted
     * piece and its landing preview show).
     */
    func demoHold(slot: Int, row: Int, col: Int, nudge: CGPoint = .zero) {
        guard let game, let piece = game.tray[slot], cell > 0 else { return }
        returning = nil
        dragSlot = slot
        dragStart = clock() - 1000
        dragPoint = CGPoint(
            x: boardRect.minX + (CGFloat(col) + CGFloat(piece.shape.width) / 2 + nudge.x) * cell,
            y: boardRect.minY + (CGFloat(row) + CGFloat(piece.shape.height) + 1.1 + nudge.y) * cell)
        updateGhost()
        requestFrame()
    }

    /** Drops the piece in slot at row, col, as a player would. */
    func demoDrop(slot: Int, row: Int, col: Int) {
        demoHold(slot: slot, row: row, col: col)
        guard dragSlot >= 0 else { return }
        drop()
    }

    /** Stops the animations ms from now. */
    func demoFreeze(afterMs ms: Double) {
        clockLimit = clock() + ms
    }
    #endif

    // ------------------------------------------------------------------ touch

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let game, let touch = touches.first, dragSlot < 0 else { return }
        if game.isLevelComplete { return }
        let p = touch.location(in: self)
        let slot = slotAt(p)
        if slot < 0 || game.tray[slot] == nil || clock() < slotSpawn[slot] { return }
        returning = nil
        dragSlot = slot
        dragPoint = p
        dragStart = clock()
        updateGhost()
        listener?.onPickUp()
        requestFrame()
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard dragSlot >= 0, let touch = touches.first else { return }
        dragPoint = touch.location(in: self)
        updateGhost()
        requestFrame()
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard dragSlot >= 0, let touch = touches.first else { return }
        dragPoint = touch.location(in: self)
        updateGhost()
        drop()
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard dragSlot >= 0 else { return }
        sendBack()
    }

    private func slotAt(_ p: CGPoint) -> Int {
        for i in slotRects.indices where slotRects[i].insetBy(dx: -4, dy: -12).contains(p) {
            return i
        }
        return -1
    }

    /** Where the dragged piece's top-left square sits, at cell size size. */
    private func dragPieceOrigin(_ piece: Piece, _ size: CGFloat) -> CGPoint {
        let w = CGFloat(piece.shape.width) * size
        let h = CGFloat(piece.shape.height) * size
        // Float the piece above the finger so the finger doesn't hide it.
        let lift = cell * 1.1
        return CGPoint(x: dragPoint.x - w / 2, y: dragPoint.y - h - lift)
    }

    private func updateGhost() {
        guard let game, dragSlot >= 0, let piece = game.tray[dragSlot] else { return }
        let origin = dragPieceOrigin(piece, cell)
        let fc = (origin.x - boardRect.minX) / cell
        let fr = (origin.y - boardRect.minY) / cell
        // Try the nearest squares first, so a drop that's slightly off still lands.
        var best: (Int, Int)?
        var bestDist = CGFloat.greatestFiniteMagnitude
        let r0 = Int(fr.rounded()), c0 = Int(fc.rounded())
        for dr in -1...1 {
            for dc in -1...1 {
                let r = r0 + dr, c = c0 + dc
                let dist = hypot(CGFloat(r) - fr, CGFloat(c) - fc)
                if dist < 0.85 && dist < bestDist && game.canPlace(dragSlot, r, c) {
                    best = (r, c); bestDist = dist
                }
            }
        }
        if let best {
            if best.0 != ghostRow || best.1 != ghostCol {
                ghostRow = best.0; ghostCol = best.1
                let lines = game.board.linesCompletedBy(piece.shape, ghostRow, ghostCol)
                previewRows = lines.rows; previewCols = lines.cols
            }
        } else {
            ghostRow = -1; ghostCol = -1
            previewRows = []; previewCols = []
        }
    }

    private func drop() {
        guard let game else { return }
        let slot = dragSlot
        if ghostRow >= 0 {
            listener?.onBeforeMove()
            let result = game.place(slot, ghostRow, ghostCol)
            dragSlot = -1; ghostRow = -1
            previewRows = []; previewCols = []
            if let result {
                startMoveAnimations(result)
                listener?.onMove(result)
                requestFrame()
                return
            }
        }
        sendBack()
    }

    private func sendBack() {
        if let game, dragSlot >= 0, let piece = game.tray[dragSlot] {
            let size = liftedCellSize()
            let origin = dragPieceOrigin(piece, size)
            returning = Returning(slot: dragSlot, left: origin.x, top: origin.y, cellSize: size, start: clock())
            listener?.onDropBack()
        }
        dragSlot = -1; ghostRow = -1
        previewRows = []; previewCols = []
        requestFrame()
    }

    private func liftedCellSize() -> CGFloat {
        let t = min(max((clock() - dragStart) / Self.liftMs, 0), 1)
        return lerp(trayCell, cell, CGFloat(Ease.decelerate(t, factor: 2)))
    }

    // ------------------------------------------------------------------ animations

    private func startMoveAnimations(_ result: MoveResult) {
        let now = clock()
        let color = result.piece.color
        for p in result.placement.placed { popStart[p.row * boardSize + p.col] = now }

        let placed = result.placement.placed
        let centerRow = CGFloat(placed.map(\.row).reduce(0, +)) / CGFloat(placed.count)
        let centerCol = CGFloat(placed.map(\.col).reduce(0, +)) / CGFloat(placed.count)
        let cx = boardRect.minX + (centerCol + 0.5) * cell
        let cy = boardRect.minY + (centerRow + 0.5) * cell

        if result.placement.lines > 0 {
            // Lines dissolve in a wave that spreads out from where the piece landed.
            for cleared in result.placement.clearedCells {
                let c = cleared.cell
                let dist = hypot(CGFloat(c.row) - centerRow, CGFloat(c.col) - centerCol)
                let start = now + Self.clearDelayMs + Double(dist * 32)
                clearing.append(Clearing(row: c.row, col: c.col, color: cleared.color, start: start))
                spawnPetals(x: boardRect.minX + (CGFloat(c.col) + 0.5) * cell,
                            y: boardRect.minY + (CGFloat(c.row) + 0.5) * cell,
                            color: cleared.color, start: start, count: 3)
            }
            glowStart = now + Self.clearDelayMs
            glowColor = palette[color]
            let lines = result.placement.lines
            if lines >= 3 || result.boardCleared {
                shakeStart = now + Self.clearDelayMs; shakeAmp = 5
            } else if lines == 2 {
                shakeStart = now + Self.clearDelayMs; shakeAmp = 2.5
            }
            texts.append(FloatText(text: "+\(result.points)", x: cx, y: cy, color: lightPalette[color],
                                   size: cell * 0.7, start: now + Self.clearDelayMs))
            if result.combo >= 2 {
                texts.append(FloatText(text: "Combo ×\(result.combo)", x: cx, y: cy - cell * 0.9,
                                       color: Palette.sun, size: cell * 0.6, start: now + Self.clearDelayMs + 120))
            }
            if result.boardCleared {
                texts.append(FloatText(text: "Perfect calm!", x: boardRect.midX, y: boardRect.midY,
                                       color: Palette.white, size: cell * 0.85, start: now + 450))
                for i in 0..<40 {
                    spawnPetals(x: boardRect.midX, y: boardRect.midY, color: Int.random(in: 0..<palette.count),
                                start: now + 400 + Double(i) * 12, count: 1, speed: 2.2)
                }
            }
        }

        if result.newSet {
            for i in slotSpawn.indices { slotSpawn[i] = now + 180 + Double(i) * 90 }
        }
        for i in result.replacedSlots {
            slotSpawn[i] = now + 220
            let r = slotRects[i]
            let newColor = game?.tray[i]?.color ?? result.piece.color
            spawnPetals(x: r.midX, y: r.midY, color: newColor, start: now + 220, count: 10, speed: 1.2)
        }
        if result.levelComplete { celebrate(start: now + 450) }
    }

    /** Call after GameState.startNextLevel: clears leftover effects and grows the new pieces in. */
    func onNewLevel() {
        for i in popStart.indices { popStart[i] = 0 }
        clearing.removeAll()
        texts.removeAll()
        returning = nil
        spawnTray(clock())
        requestFrame()
    }

    private func spawnTray(_ now: Double) {
        for i in slotSpawn.indices { slotSpawn[i] = now + 100 + Double(i) * 90 }
    }

    /** Petals fall across the whole screen. */
    func celebrate(start: Double? = nil) {
        let start = start ?? clock()
        let w = bounds.width, h = bounds.height
        for _ in 0..<90 {
            particles.append(Particle(
                x: CGFloat.random(in: 0..<1) * w, y: -20 - CGFloat.random(in: 0..<1) * h * 0.3,
                vx: (CGFloat.random(in: 0..<1) - 0.5) * 60, vy: 60 + CGFloat.random(in: 0..<1) * 90,
                rot: CGFloat.random(in: 0..<360), spin: (CGFloat.random(in: 0..<1) - 0.5) * 300,
                size: 6 + CGFloat.random(in: 0..<6), color: Int.random(in: 0..<palette.count),
                start: start + Double.random(in: 0..<1400), life: 2600, gravity: 30
            ))
        }
        requestFrame()
    }

    private func spawnPetals(x: CGFloat, y: CGFloat, color: Int, start: Double, count: Int, speed: CGFloat = 1) {
        let scale = min(max(cell / 40, 0.8), 1.6)
        for _ in 0..<count {
            let angle = CGFloat.random(in: 0..<(2 * .pi))
            let v = (80 + CGFloat.random(in: 0..<140)) * speed
            particles.append(Particle(
                x: x, y: y, vx: cos(angle) * v, vy: sin(angle) * v - 90,
                rot: CGFloat.random(in: 0..<360), spin: (CGFloat.random(in: 0..<1) - 0.5) * 720,
                size: (4 + CGFloat.random(in: 0..<5)) * scale,
                color: color, start: start, life: 650 + Double.random(in: 0..<450), gravity: 520
            ))
        }
    }

    // ------------------------------------------------------------------ drawing

    override func draw(_ rect: CGRect) {
        guard let game, let ctx = UIGraphicsGetCurrentContext(), cell > 0 else {
            link?.isPaused = true
            return
        }
        let now = clock()
        var animating = false

        ctx.saveGState()
        if shakeAmp > 0 && now >= shakeStart {
            let t = CGFloat((now - shakeStart) / 380)
            if t < 1 {
                let d = shakeAmp * (1 - t)
                ctx.translateBy(x: sin(t * 55) * d, y: cos(t * 47) * d * 0.6)
                animating = true
            } else {
                shakeAmp = 0
            }
        } else if shakeAmp > 0 {
            animating = true
        }

        animating = drawBoard(ctx, game, now) || animating
        animating = drawTray(ctx, game, now) || animating
        ctx.restoreGState()

        animating = drawParticles(ctx, now) || animating
        animating = drawTexts(ctx, now) || animating
        animating = drawDragged(ctx, game, now) || animating

        link?.isPaused = !animating
    }

    private func drawBoard(_ ctx: CGContext, _ game: GameState, _ now: Double) -> Bool {
        var animating = false
        let board = game.board
        let panelPad = cell * 0.14
        let panel = boardRect.insetBy(dx: -panelPad, dy: -panelPad)
        fillRoundRect(ctx, panel, cell * 0.36, panelColor)

        // Soft glow around the board after a clear.
        if glowStart > 0 && now >= glowStart {
            let t = (now - glowStart) / 700
            if t < 1 {
                let path = roundRectPath(panel, cell * 0.36)
                ctx.addPath(path)
                ctx.setLineWidth(cell * 0.12)
                ctx.setStrokeColor(.argb(Palette.withAlpha(glowColor, Int((1 - t) * 170))))
                ctx.strokePath()
                animating = true
            } else {
                glowStart = 0
            }
        } else if glowStart > 0 {
            animating = true
        }

        let ghostPiece = dragSlot >= 0 ? game.tray[dragSlot] : nil
        let previewing = ghostPiece != nil && ghostRow >= 0
        let pulse = 0.5 + 0.5 * sin(now / 140)

        for r in 0..<board.size {
            for c in 0..<board.size {
                let left = boardRect.minX + CGFloat(c) * cell
                let top = boardRect.minY + CGFloat(r) * cell
                let square = CGRect(x: left, y: top, width: cell, height: cell).insetBy(dx: cell * 0.06, dy: cell * 0.06)
                fillRoundRect(ctx, square, cell * 0.2, emptyColor)

                let color = board.colorAt(r, c)
                if color < 0 { continue }
                let inPreview = previewing && (previewRows.contains(r) || previewCols.contains(c))
                var scale: CGFloat = 1
                var flash: Double = 0
                let ps = popStart[r * board.size + c]
                if ps > 0 {
                    let t = (now - ps) / Self.popMs
                    if t < 1 {
                        scale = 0.62 + 0.38 * CGFloat(Ease.overshoot(t, tension: 2.2))
                        flash = (1 - t) * 0.55
                        animating = true
                    } else {
                        popStart[r * board.size + c] = 0
                    }
                }
                let drawColor = inPreview ? ghostPiece!.color : color
                drawBlock(ctx, left, top, cell, drawColor, 255, scale, 0, flash)
                if inPreview {
                    fillRoundRect(ctx, square, cell * 0.2, Palette.withAlpha(Palette.white, Int(40 + 50 * pulse)))
                    animating = true
                }
            }
        }

        // Ghost of the dragged piece where it would land.
        if previewing, let ghostPiece {
            for p in ghostPiece.shape.cells {
                let left = boardRect.minX + CGFloat(ghostCol + p.col) * cell
                let top = boardRect.minY + CGFloat(ghostRow + p.row) * cell
                drawBlock(ctx, left, top, cell, ghostPiece.color, 95, 1, 0, 0)
            }
        }

        // Cleared squares dissolve.
        clearing.removeAll { now - $0.start >= Self.dissolveMs }
        for cl in clearing {
            let left = boardRect.minX + CGFloat(cl.col) * cell
            let top = boardRect.minY + CGFloat(cl.row) * cell
            let t = (now - cl.start) / Self.dissolveMs
            if t < 0 {
                drawBlock(ctx, left, top, cell, cl.color, 255, 1, 0, min(max((t + 1) * 0.6, 0), 0.6))
            } else {
                let e = t * t
                drawBlock(ctx, left, top, cell, cl.color, Int((1 - e) * 255), CGFloat(1 - 0.85 * e),
                          CGFloat(t * 70), max(0.8 - t * 1.6, 0))
            }
            animating = true
        }

        if game.level == 1 && game.placedInLevel == 0 && dragSlot < 0 && board.isClear {
            drawText(ctx, hintText, CGPoint(x: boardRect.midX, y: boardRect.midY), size: 15,
                     weight: .regular, color: Palette.textSecondary)
        }
        return animating
    }

    private func drawTray(_ ctx: CGContext, _ game: GameState, _ now: Double) -> Bool {
        var animating = false
        let dim = game.isLevelComplete
        for i in slotRects.indices {
            if i == dragSlot { continue }
            guard let piece = game.tray[i] else { continue }
            if let ret = returning, ret.slot == i {
                let t = (now - ret.start) / Self.returnMs
                if t < 1 {
                    let e = CGFloat(Ease.decelerate(t, factor: 2))
                    let target = trayOrigin(i, piece)
                    drawPiece(ctx, piece, lerp(ret.left, target.x, e), lerp(ret.top, target.y, e),
                              lerp(ret.cellSize, trayCell, e), 255, 1)
                    animating = true
                    continue
                } else {
                    returning = nil
                }
            }
            var scale: CGFloat = 1
            let spawn = slotSpawn[i]
            if spawn > 0 {
                let t = (now - spawn) / Self.spawnMs
                if t < 0 { animating = true; continue }
                if t < 1 {
                    scale = CGFloat(Ease.overshoot(t, tension: 2.2)); animating = true
                } else {
                    slotSpawn[i] = 0
                }
            }
            let origin = trayOrigin(i, piece)
            drawPiece(ctx, piece, origin.x, origin.y, trayCell, dim ? 90 : 255, scale)
        }
        return animating
    }

    private func trayOrigin(_ slot: Int, _ piece: Piece) -> CGPoint {
        let r = slotRects[slot]
        return CGPoint(x: r.midX - CGFloat(piece.shape.width) * trayCell / 2,
                       y: r.midY - CGFloat(piece.shape.height) * trayCell / 2)
    }

    private func drawDragged(_ ctx: CGContext, _ game: GameState, _ now: Double) -> Bool {
        guard dragSlot >= 0, let piece = game.tray[dragSlot] else { return false }
        let size = liftedCellSize()
        let o = dragPieceOrigin(piece, size)
        // Soft shadow under the lifted piece.
        for p in piece.shape.cells {
            let r = CGRect(x: o.x + CGFloat(p.col) * size, y: o.y + CGFloat(p.row) * size + size * 0.18,
                           width: size, height: size).insetBy(dx: size * 0.08, dy: size * 0.08)
            fillRoundRect(ctx, r, size * 0.2, Palette.withAlpha(Palette.black, 60))
        }
        drawPiece(ctx, piece, o.x, o.y, size, ghostRow >= 0 ? 255 : 225, 1)
        return now - dragStart < Self.liftMs
    }

    private func drawPiece(_ ctx: CGContext, _ piece: Piece, _ left: CGFloat, _ top: CGFloat,
                           _ size: CGFloat, _ alpha: Int, _ scale: CGFloat) {
        if scale <= 0.01 { return }
        ctx.saveGState()
        if scale != 1 {
            let cx = left + CGFloat(piece.shape.width) * size / 2
            let cy = top + CGFloat(piece.shape.height) * size / 2
            ctx.translateBy(x: cx, y: cy)
            ctx.scaleBy(x: scale, y: scale)
            ctx.translateBy(x: -cx, y: -cy)
        }
        for p in piece.shape.cells {
            drawBlock(ctx, left + CGFloat(p.col) * size, top + CGFloat(p.row) * size, size, piece.color, alpha, 1, 0, 0)
        }
        ctx.restoreGState()
    }

    /** One soft, glossy block. flash mixes in white (0..1). */
    private func drawBlock(_ ctx: CGContext, _ left: CGFloat, _ top: CGFloat, _ size: CGFloat, _ color: Int,
                           _ alpha: Int, _ scale: CGFloat, _ rotation: CGFloat, _ flash: Double) {
        let inset = size * 0.06
        let radius = size * 0.22
        let cx = left + size / 2
        let cy = top + size / 2
        let half = (size / 2 - inset) * scale
        if half <= 0 { return }
        ctx.saveGState()
        if rotation != 0 {
            ctx.translateBy(x: cx, y: cy)
            ctx.rotate(by: rotation * .pi / 180)
            ctx.translateBy(x: -cx, y: -cy)
        }
        // Darker base gives each block a little depth.
        fillRoundRect(ctx, CGRect(x: cx - half, y: cy - half, width: half * 2, height: half * 2),
                      radius * scale, Palette.withAlpha(darkPalette[color], alpha))

        // Main face, nudged up so the dark base shows as a bottom edge.
        let face = flash > 0 ? Palette.blend(palette[color], Palette.white, flash) : palette[color]
        fillRoundRect(ctx, CGRect(x: cx - half, y: cy - half, width: half * 2, height: half * 2 - size * 0.08 * scale),
                      radius * scale, Palette.withAlpha(face, alpha))

        // Gloss on the top half.
        let gloss = CGRect(x: cx - half + size * 0.1 * scale, y: cy - half + size * 0.07 * scale,
                           width: half * 2 - size * 0.2 * scale, height: half - size * 0.13 * scale)
        fillRoundRect(ctx, gloss, radius * 0.7 * scale, Palette.withAlpha(lightPalette[color], Int(Double(alpha) * 0.55)))
        ctx.restoreGState()
    }

    private func drawParticles(_ ctx: CGContext, _ now: Double) -> Bool {
        if particles.isEmpty { return false }
        particles.removeAll { now - $0.start >= $0.life }
        for p in particles where now >= p.start {
            let age = CGFloat((now - p.start) / 1000)
            let t = CGFloat((now - p.start) / p.life)
            // Air drag makes petals drift rather than fly.
            let drag = 1 - 0.55 * min(t, 1)
            let x = p.x + p.vx * age * drag + sin(age * 6 + p.rot) * 6
            let y = p.y + p.vy * age * drag + 0.5 * p.gravity * age * age
            let alpha = t < 0.6 ? 230 : Int((1 - t) / 0.4 * 230)
            ctx.saveGState()
            ctx.translateBy(x: x, y: y)
            ctx.rotate(by: (p.rot + p.spin * age) * .pi / 180)
            ctx.setFillColor(.argb(Palette.withAlpha(lightPalette[p.color], alpha)))
            ctx.fillEllipse(in: CGRect(x: -p.size, y: -p.size * 0.55, width: p.size * 2, height: p.size * 1.1))
            ctx.restoreGState()
        }
        return !particles.isEmpty
    }

    private func drawTexts(_ ctx: CGContext, _ now: Double) -> Bool {
        if texts.isEmpty { return false }
        texts.removeAll { now - $0.start >= Self.textMs }
        for ft in texts where now >= ft.start {
            let t = (now - ft.start) / Self.textMs
            let scale = t < 0.25 ? Ease.overshoot(t / 0.25, tension: 2.2) : 1
            let alpha = t < 0.65 ? 255 : Int((1 - t) / 0.35 * 255)
            let size = ft.size * CGFloat(scale)
            let y = ft.y - CGFloat(Ease.decelerate(t, factor: 2)) * cell * 1.4
            drawText(ctx, ft.text, CGPoint(x: ft.x, y: y + 2), size: size, weight: .bold,
                     color: Palette.withAlpha(Palette.black, alpha / 3))
            drawText(ctx, ft.text, CGPoint(x: ft.x, y: y), size: size, weight: .bold,
                     color: Palette.withAlpha(ft.color, alpha))
        }
        return !texts.isEmpty
    }

    // ------------------------------------------------------------------ helpers

    /** Draws text centred on a baseline at point, like Android's centred drawText. */
    private func drawText(_ ctx: CGContext, _ text: String, _ point: CGPoint, size: CGFloat,
                          weight: UIFont.Weight, color: UInt32) {
        guard size > 1 else { return }
        var font = UIFont.systemFont(ofSize: size, weight: weight)
        if let rounded = font.fontDescriptor.withDesign(.rounded) {
            font = UIFont(descriptor: rounded, size: size)
        }
        let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: UIColor(argb: color)]
        let s = NSAttributedString(string: text, attributes: attrs)
        let w = s.size().width
        UIGraphicsPushContext(ctx)
        s.draw(at: CGPoint(x: point.x - w / 2, y: point.y - font.ascender))
        UIGraphicsPopContext()
    }

    private func roundRectPath(_ rect: CGRect, _ radius: CGFloat) -> CGPath {
        let r = max(0, min(radius, rect.width / 2, rect.height / 2))
        return CGPath(roundedRect: rect, cornerWidth: r, cornerHeight: r, transform: nil)
    }

    private func fillRoundRect(_ ctx: CGContext, _ rect: CGRect, _ radius: CGFloat, _ color: UInt32) {
        guard rect.width > 0, rect.height > 0, (color >> 24) > 0 else { return }
        ctx.addPath(roundRectPath(rect, radius))
        ctx.setFillColor(.argb(color))
        ctx.fillPath()
    }

    private func lerp(_ a: CGFloat, _ b: CGFloat, _ t: CGFloat) -> CGFloat { a + (b - a) * t }
}

package com.gooseco.zenblocks.ui

import android.annotation.SuppressLint
import android.content.Context
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.RectF
import android.os.SystemClock
import android.util.AttributeSet
import android.util.TypedValue
import android.view.MotionEvent
import android.view.View
import android.view.animation.DecelerateInterpolator
import android.view.animation.OvershootInterpolator
import androidx.core.content.ContextCompat
import androidx.core.graphics.ColorUtils
import com.gooseco.zenblocks.R
import com.gooseco.zenblocks.game.GameState
import com.gooseco.zenblocks.game.MoveResult
import com.gooseco.zenblocks.game.Piece
import kotlin.math.cos
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt
import kotlin.math.sin
import kotlin.random.Random

/**
 * Draws the board and the tray, handles dragging pieces, and plays all the
 * in-game animations: pieces popping in, lines dissolving into petals,
 * floating score text, new pieces growing into the tray.
 *
 * Animations are driven by the clock in [onDraw] rather than Animator
 * objects, so many can overlap cheaply.
 */
class GameView @JvmOverloads constructor(
    context: Context, attrs: AttributeSet? = null,
) : View(context, attrs) {

    interface Listener {
        fun onPickUp()
        /** Called just before a piece is placed (so the level clock can be brought up to date). */
        fun onBeforeMove()
        fun onDropBack()
        fun onMove(result: MoveResult)
    }

    var listener: Listener? = null

    var game: GameState? = null
        set(value) {
            field = value
            resetAnimations()
            spawnTray(SystemClock.uptimeMillis())
            invalidate()
        }

    private val dp = resources.displayMetrics.density
    private val palette = intArrayOf(
        R.color.block_sakura, R.color.block_coral, R.color.block_sun, R.color.block_matcha,
        R.color.block_sea, R.color.block_sky, R.color.block_wisteria,
    ).map { ContextCompat.getColor(context, it) }.toIntArray()
    private val lightPalette = palette.map { ColorUtils.blendARGB(it, Color.WHITE, 0.45f) }.toIntArray()
    private val darkPalette = palette.map { ColorUtils.blendARGB(it, Color.BLACK, 0.28f) }.toIntArray()

    // ---- Layout ----
    private val boardRect = RectF()
    private var cell = 0f
    private val slotRects = Array(GameState.TRAY_SIZE) { RectF() }
    private var trayCell = 0f
    private var boardSize = 8

    // ---- Paints (allocated once) ----
    private val panelPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = ContextCompat.getColor(context, R.color.board_panel) }
    private val emptyPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = ContextCompat.getColor(context, R.color.board_empty) }
    private val blockPaint = Paint(Paint.ANTI_ALIAS_FLAG)
    private val glossPaint = Paint(Paint.ANTI_ALIAS_FLAG)
    private val glowPaint = Paint(Paint.ANTI_ALIAS_FLAG)
    private val particlePaint = Paint(Paint.ANTI_ALIAS_FLAG)
    private val textPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        textAlign = Paint.Align.CENTER
        isFakeBoldText = true
        color = ContextCompat.getColor(context, R.color.text_primary)
    }
    private val hintPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        textAlign = Paint.Align.CENTER
        color = ContextCompat.getColor(context, R.color.text_secondary)
        textSize = TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_SP, 15f, resources.displayMetrics)
    }
    private val tmp = RectF()
    private val overshoot = OvershootInterpolator(2.2f)
    private val decelerate = DecelerateInterpolator(2f)
    private val random = Random(SystemClock.uptimeMillis())

    // ---- Dragging ----
    private var dragSlot = -1
    private var dragX = 0f
    private var dragY = 0f
    private var dragStart = 0L
    private var ghostRow = -1
    private var ghostCol = -1
    private var previewRows: List<Int> = emptyList()
    private var previewCols: List<Int> = emptyList()

    // ---- Animations ----
    private val popStart = LongArray(64)
    private class Clearing(val row: Int, val col: Int, val color: Int, val start: Long)
    private val clearing = ArrayList<Clearing>()
    private class Particle(
        val x: Float, val y: Float, val vx: Float, val vy: Float, val rot: Float, val spin: Float,
        val size: Float, val color: Int, val start: Long, val life: Long, val gravity: Float,
    )
    private val particles = ArrayList<Particle>()
    private class FloatText(val text: String, val x: Float, val y: Float, val color: Int, val size: Float, val start: Long)
    private val texts = ArrayList<FloatText>()
    private val slotSpawn = LongArray(GameState.TRAY_SIZE)
    private class Returning(val slot: Int, val left: Float, val top: Float, val cellSize: Float, val start: Long)
    private var returning: Returning? = null
    private var shakeStart = 0L
    private var shakeAmp = 0f
    private var glowStart = 0L
    private var glowColor = Color.WHITE

    /** Tints the board to suit the background colour [base]. */
    fun setSurfaceColor(base: Int) {
        panelPaint.color = ColorUtils.blendARGB(base, Color.BLACK, 0.42f)
        emptyPaint.color = ColorUtils.blendARGB(base, Color.WHITE, 0.07f)
        invalidate()
    }

    private fun resetAnimations() {
        popStart.fill(0)
        clearing.clear(); particles.clear(); texts.clear()
        returning = null; dragSlot = -1; ghostRow = -1
        previewRows = emptyList(); previewCols = emptyList()
    }

    // ------------------------------------------------------------------ layout

    override fun onSizeChanged(w: Int, h: Int, oldw: Int, oldh: Int) {
        val pad = 16 * dp
        boardSize = game?.board?.size ?: 8
        val landscape = w > h * 1.15f
        if (landscape) {
            val side = min(h - 2 * pad, (w - 3 * pad) * 0.62f)
            val trayWidth = min(w - side - 3 * pad, side * 0.5f)
            val totalWidth = side + pad + trayWidth
            val left = (w - totalWidth) / 2
            boardRect.set(left, (h - side) / 2, left + side, (h + side) / 2)
            val slotH = side / GameState.TRAY_SIZE
            for (i in slotRects.indices) {
                slotRects[i].set(boardRect.right + pad, boardRect.top + i * slotH,
                    boardRect.right + pad + trayWidth, boardRect.top + (i + 1) * slotH)
            }
        } else {
            val side = min(w - 2 * pad, (h - 3 * pad) * 0.70f)
            val trayHeight = min(h - side - 3 * pad, side * 0.52f)
            val totalHeight = side + pad + trayHeight
            val top = max(pad * 0.5f, (h - totalHeight) / 2 - pad)
            boardRect.set((w - side) / 2, top, (w + side) / 2, top + side)
            val slotW = side / GameState.TRAY_SIZE
            for (i in slotRects.indices) {
                slotRects[i].set(boardRect.left + i * slotW, boardRect.bottom + pad,
                    boardRect.left + (i + 1) * slotW, boardRect.bottom + pad + trayHeight)
            }
        }
        cell = boardRect.width() / boardSize
        val slot = slotRects[0]
        trayCell = min(cell * 0.62f, min(slot.width(), slot.height()) / 5.2f)
        textPaint.textSize = cell * 0.55f
        // A rotation mid-drag would leave the piece in a stale place.
        dragSlot = -1; ghostRow = -1; returning = null
    }

    // ------------------------------------------------------------------ touch

    @SuppressLint("ClickableViewAccessibility")
    override fun onTouchEvent(event: MotionEvent): Boolean {
        val game = game ?: return false
        when (event.actionMasked) {
            MotionEvent.ACTION_DOWN -> {
                if (game.isLevelComplete) return false
                val slot = slotAt(event.x, event.y)
                if (slot < 0 || game.tray[slot] == null || SystemClock.uptimeMillis() < slotSpawn[slot]) return false
                returning = null
                dragSlot = slot
                dragX = event.x; dragY = event.y
                dragStart = SystemClock.uptimeMillis()
                parent?.requestDisallowInterceptTouchEvent(true)
                updateGhost()
                listener?.onPickUp()
                invalidate()
                return true
            }
            MotionEvent.ACTION_MOVE -> {
                if (dragSlot < 0) return false
                dragX = event.x; dragY = event.y
                updateGhost()
                invalidate()
                return true
            }
            MotionEvent.ACTION_UP -> {
                if (dragSlot < 0) return false
                dragX = event.x; dragY = event.y
                updateGhost()
                drop()
                performClick()
                return true
            }
            MotionEvent.ACTION_CANCEL -> {
                if (dragSlot < 0) return false
                sendBack()
                return true
            }
        }
        return false
    }

    override fun performClick(): Boolean = super.performClick()

    private fun slotAt(x: Float, y: Float): Int {
        for (i in slotRects.indices) {
            tmp.set(slotRects[i]); tmp.inset(-4 * dp, -12 * dp)
            if (tmp.contains(x, y)) return i
        }
        return -1
    }

    /** Where the dragged piece's top-left square sits, at full board size. */
    private fun dragPieceOrigin(piece: Piece, size: Float): Pair<Float, Float> {
        val w = piece.shape.width * size
        val h = piece.shape.height * size
        // Float the piece above the finger so the finger doesn't hide it.
        val lift = cell * 1.1f
        return (dragX - w / 2) to (dragY - h - lift)
    }

    private fun updateGhost() {
        val game = game ?: return
        val piece = game.tray.getOrNull(dragSlot) ?: return
        val (px, py) = dragPieceOrigin(piece, cell)
        val fc = (px - boardRect.left) / cell
        val fr = (py - boardRect.top) / cell
        // Try the nearest squares first, so a drop that's slightly off still lands.
        var best: Pair<Int, Int>? = null
        var bestDist = Float.MAX_VALUE
        val r0 = fr.roundToInt(); val c0 = fc.roundToInt()
        for (dr in -1..1) for (dc in -1..1) {
            val r = r0 + dr; val c = c0 + dc
            val dist = hypot(r - fr, c - fc)
            if (dist < 0.85f && dist < bestDist && game.canPlace(dragSlot, r, c)) {
                best = r to c; bestDist = dist
            }
        }
        if (best == null) {
            ghostRow = -1; ghostCol = -1
            previewRows = emptyList(); previewCols = emptyList()
        } else if (best.first != ghostRow || best.second != ghostCol) {
            ghostRow = best.first; ghostCol = best.second
            val (rows, cols) = game.board.linesCompletedBy(piece.shape, ghostRow, ghostCol)
            previewRows = rows; previewCols = cols
        }
    }

    private fun drop() {
        val game = game ?: return
        val slot = dragSlot
        if (ghostRow >= 0) {
            listener?.onBeforeMove()
            val result = game.place(slot, ghostRow, ghostCol)
            dragSlot = -1; ghostRow = -1
            previewRows = emptyList(); previewCols = emptyList()
            if (result != null) {
                startMoveAnimations(result)
                listener?.onMove(result)
                invalidate()
                return
            }
        }
        sendBack()
    }

    private fun sendBack() {
        val game = game
        val piece = game?.tray?.getOrNull(dragSlot)
        if (piece != null) {
            val size = liftedCellSize()
            val (px, py) = dragPieceOrigin(piece, size)
            returning = Returning(dragSlot, px, py, size, SystemClock.uptimeMillis())
            listener?.onDropBack()
        }
        dragSlot = -1; ghostRow = -1
        previewRows = emptyList(); previewCols = emptyList()
        invalidate()
    }

    private fun liftedCellSize(): Float {
        val t = ((SystemClock.uptimeMillis() - dragStart) / LIFT_MS.toFloat()).coerceIn(0f, 1f)
        return lerp(trayCell, cell, decelerate.getInterpolation(t))
    }

    // ------------------------------------------------------------------ animations

    private fun startMoveAnimations(result: MoveResult) {
        val now = SystemClock.uptimeMillis()
        val color = result.piece.color
        for (p in result.placement.placed) popStart[p.row * boardSize + p.col] = now

        val placed = result.placement.placed
        val centerRow = placed.map { it.row }.average().toFloat()
        val centerCol = placed.map { it.col }.average().toFloat()
        val cx = boardRect.left + (centerCol + 0.5f) * cell
        val cy = boardRect.top + (centerRow + 0.5f) * cell

        if (result.placement.lines > 0) {
            // Lines dissolve in a wave that spreads out from where the piece landed.
            for ((c, cellColor) in result.placement.clearedCells) {
                val dist = hypot(c.row - centerRow, c.col - centerCol)
                val start = now + CLEAR_DELAY_MS + (dist * 32).toLong()
                clearing += Clearing(c.row, c.col, cellColor, start)
                spawnPetals(
                    boardRect.left + (c.col + 0.5f) * cell,
                    boardRect.top + (c.row + 0.5f) * cell,
                    cellColor, start, count = 3,
                )
            }
            glowStart = now + CLEAR_DELAY_MS
            glowColor = palette[color]
            val lines = result.placement.lines
            if (lines >= 3 || result.boardCleared) {
                shakeStart = now + CLEAR_DELAY_MS; shakeAmp = 5 * dp
            } else if (lines == 2) {
                shakeStart = now + CLEAR_DELAY_MS; shakeAmp = 2.5f * dp
            }
            texts += FloatText("+${result.points}", cx, cy, lightPalette[color], cell * 0.7f, now + CLEAR_DELAY_MS)
            if (result.combo >= 2) {
                texts += FloatText(context.getString(R.string.combo, result.combo), cx, cy - cell * 0.9f,
                    ContextCompat.getColor(context, R.color.block_sun), cell * 0.6f, now + CLEAR_DELAY_MS + 120)
            }
            if (result.boardCleared) {
                texts += FloatText(context.getString(R.string.board_clear), boardRect.centerX(), boardRect.centerY(),
                    Color.WHITE, cell * 0.85f, now + 450)
                for (i in 0 until 40) {
                    spawnPetals(boardRect.centerX(), boardRect.centerY(), random.nextInt(palette.size),
                        now + 400 + i * 12L, count = 1, speed = 2.2f)
                }
            }
        }

        if (result.newSet) {
            for (i in slotSpawn.indices) slotSpawn[i] = now + 180 + i * 90L
        }
        for (i in result.replacedSlots) {
            slotSpawn[i] = now + 220
            val r = slotRects[i]
            val newColor = game?.tray?.getOrNull(i)?.color ?: result.piece.color
            spawnPetals(r.centerX(), r.centerY(), newColor, now + 220, count = 10, speed = 1.2f)
        }
        if (result.levelComplete) celebrate(now + 450)
    }

    /** Call after [GameState.startNextLevel]: clears leftover effects and grows the new pieces in. */
    fun onNewLevel() {
        popStart.fill(0)
        clearing.clear()
        texts.clear()
        returning = null
        spawnTray(SystemClock.uptimeMillis())
        invalidate()
    }

    private fun spawnTray(now: Long) {
        for (i in slotSpawn.indices) slotSpawn[i] = now + 100 + i * 90L
    }

    /** Petals fall across the whole screen. */
    fun celebrate(start: Long = SystemClock.uptimeMillis()) {
        for (i in 0 until 90) {
            val x = random.nextFloat() * width
            particles += Particle(
                x = x, y = -20 * dp - random.nextFloat() * height * 0.3f,
                vx = (random.nextFloat() - 0.5f) * 60 * dp, vy = (60 + random.nextFloat() * 90) * dp,
                rot = random.nextFloat() * 360, spin = (random.nextFloat() - 0.5f) * 300,
                size = (6 + random.nextFloat() * 6) * dp, color = random.nextInt(palette.size),
                start = start + random.nextInt(1400), life = 2600, gravity = 30 * dp,
            )
        }
        invalidate()
    }

    private fun spawnPetals(x: Float, y: Float, color: Int, start: Long, count: Int, speed: Float = 1f) {
        repeat(count) {
            val angle = random.nextFloat() * Math.PI.toFloat() * 2
            val v = (80 + random.nextFloat() * 140) * dp * speed
            particles += Particle(
                x = x, y = y,
                vx = cos(angle) * v, vy = sin(angle) * v - 90 * dp,
                rot = random.nextFloat() * 360, spin = (random.nextFloat() - 0.5f) * 720,
                size = (4 + random.nextFloat() * 5) * dp * (cell / (40 * dp)).coerceIn(0.8f, 1.6f),
                color = color, start = start, life = 650L + random.nextInt(450), gravity = 520 * dp,
            )
        }
    }

    // ------------------------------------------------------------------ drawing

    override fun onDraw(canvas: Canvas) {
        val game = game ?: return
        val now = SystemClock.uptimeMillis()
        var animating = false

        canvas.save()
        if (shakeAmp > 0 && now >= shakeStart) {
            val t = (now - shakeStart) / 380f
            if (t < 1f) {
                val d = shakeAmp * (1 - t)
                canvas.translate(sin(t * 55f) * d, cos(t * 47f) * d * 0.6f)
                animating = true
            } else shakeAmp = 0f
        } else if (shakeAmp > 0) animating = true

        animating = drawBoard(canvas, game, now) or animating
        animating = drawTray(canvas, game, now) or animating
        canvas.restore()

        animating = drawParticles(canvas, now) or animating
        animating = drawTexts(canvas, now) or animating
        animating = drawDragged(canvas, game, now) or animating

        if (animating) postInvalidateOnAnimation()
    }

    private fun drawBoard(canvas: Canvas, game: GameState, now: Long): Boolean {
        var animating = false
        val board = game.board
        val panelPad = cell * 0.14f
        tmp.set(boardRect); tmp.inset(-panelPad, -panelPad)
        canvas.drawRoundRect(tmp, cell * 0.36f, cell * 0.36f, panelPaint)

        // Soft glow around the board after a clear.
        if (glowStart > 0 && now >= glowStart) {
            val t = (now - glowStart) / 700f
            if (t < 1f) {
                glowPaint.style = Paint.Style.STROKE
                glowPaint.strokeWidth = cell * 0.12f
                glowPaint.color = ColorUtils.setAlphaComponent(glowColor, ((1 - t) * 170).toInt())
                canvas.drawRoundRect(tmp, cell * 0.36f, cell * 0.36f, glowPaint)
                animating = true
            } else glowStart = 0
        } else if (glowStart > 0) animating = true

        val ghostPiece = if (dragSlot >= 0) game.tray.getOrNull(dragSlot) else null
        val previewing = ghostPiece != null && ghostRow >= 0
        val pulse = 0.5f + 0.5f * sin(now / 140f)

        for (r in 0 until board.size) for (c in 0 until board.size) {
            val left = boardRect.left + c * cell
            val top = boardRect.top + r * cell
            tmp.set(left, top, left + cell, top + cell)
            tmp.inset(cell * 0.06f, cell * 0.06f)
            canvas.drawRoundRect(tmp, cell * 0.2f, cell * 0.2f, emptyPaint)

            val color = board.colorAt(r, c)
            if (color < 0) continue
            val inPreview = previewing && (r in previewRows || c in previewCols)
            var scale = 1f
            var flash = 0f
            val ps = popStart[r * board.size + c]
            if (ps > 0) {
                val t = (now - ps) / POP_MS.toFloat()
                if (t < 1f) {
                    scale = 0.62f + 0.38f * overshoot.getInterpolation(t)
                    flash = (1 - t) * 0.55f
                    animating = true
                } else popStart[r * board.size + c] = 0
            }
            val drawColor = if (inPreview) ghostPiece!!.color else color
            drawBlock(canvas, left, top, cell, drawColor, 255, scale, 0f, flash)
            if (inPreview) {
                glossPaint.color = ColorUtils.setAlphaComponent(Color.WHITE, (40 + 50 * pulse).toInt())
                tmp.set(left, top, left + cell, top + cell); tmp.inset(cell * 0.06f, cell * 0.06f)
                canvas.drawRoundRect(tmp, cell * 0.2f, cell * 0.2f, glossPaint)
                animating = true
            }
        }

        // Ghost of the dragged piece where it would land.
        if (previewing) {
            for (p in ghostPiece!!.shape.cells) {
                val left = boardRect.left + (ghostCol + p.col) * cell
                val top = boardRect.top + (ghostRow + p.row) * cell
                drawBlock(canvas, left, top, cell, ghostPiece.color, 95, 1f, 0f, 0f)
            }
        }

        // Cleared squares dissolve.
        val it = clearing.iterator()
        while (it.hasNext()) {
            val cl = it.next()
            val left = boardRect.left + cl.col * cell
            val top = boardRect.top + cl.row * cell
            val t = (now - cl.start) / DISSOLVE_MS.toFloat()
            when {
                t < 0f -> drawBlock(canvas, left, top, cell, cl.color, 255, 1f, 0f, ((t + 1) * 0.6f).coerceIn(0f, 0.6f))
                t < 1f -> {
                    val e = t * t
                    drawBlock(canvas, left, top, cell, cl.color, ((1 - e) * 255).toInt(), 1f - 0.85f * e, t * 70f,
                        (0.8f - t * 1.6f).coerceAtLeast(0f))
                }
                else -> { it.remove(); continue }
            }
            animating = true
        }

        if (game.level == 1 && game.placedInLevel == 0 && dragSlot < 0 && board.isClear) {
            canvas.drawText(context.getString(R.string.hint_drag), boardRect.centerX(), boardRect.centerY(), hintPaint)
        }
        return animating
    }

    private fun drawTray(canvas: Canvas, game: GameState, now: Long): Boolean {
        var animating = false
        val dim = game.isLevelComplete
        for (i in slotRects.indices) {
            if (i == dragSlot) continue
            val piece = game.tray[i] ?: continue
            val ret = returning
            if (ret != null && ret.slot == i) {
                val t = (now - ret.start) / RETURN_MS.toFloat()
                if (t < 1f) {
                    val e = decelerate.getInterpolation(t)
                    val (tx, ty) = trayOrigin(i, piece)
                    drawPiece(canvas, piece, lerp(ret.left, tx, e), lerp(ret.top, ty, e), lerp(ret.cellSize, trayCell, e), 255, 1f)
                    animating = true
                    continue
                } else returning = null
            }
            var scale = 1f
            val spawn = slotSpawn[i]
            if (spawn > 0) {
                val t = (now - spawn) / SPAWN_MS.toFloat()
                if (t < 0f) { animating = true; continue }
                if (t < 1f) { scale = overshoot.getInterpolation(t); animating = true } else slotSpawn[i] = 0
            }
            val (x, y) = trayOrigin(i, piece)
            drawPiece(canvas, piece, x, y, trayCell, if (dim) 90 else 255, scale)
        }
        return animating
    }

    private fun trayOrigin(slot: Int, piece: Piece): Pair<Float, Float> {
        val r = slotRects[slot]
        return (r.centerX() - piece.shape.width * trayCell / 2) to (r.centerY() - piece.shape.height * trayCell / 2)
    }

    private fun drawDragged(canvas: Canvas, game: GameState, now: Long): Boolean {
        val piece = game.tray.getOrNull(dragSlot) ?: return false
        val size = liftedCellSize()
        val (x, y) = dragPieceOrigin(piece, size)
        // Soft shadow under the lifted piece.
        glossPaint.color = ColorUtils.setAlphaComponent(Color.BLACK, 60)
        for (p in piece.shape.cells) {
            tmp.set(x + p.col * size, y + p.row * size + size * 0.18f, x + (p.col + 1) * size, y + (p.row + 1) * size + size * 0.18f)
            tmp.inset(size * 0.08f, size * 0.08f)
            canvas.drawRoundRect(tmp, size * 0.2f, size * 0.2f, glossPaint)
        }
        drawPiece(canvas, piece, x, y, size, if (ghostRow >= 0) 255 else 225, 1f)
        return now - dragStart < LIFT_MS
    }

    private fun drawPiece(canvas: Canvas, piece: Piece, left: Float, top: Float, size: Float, alpha: Int, scale: Float) {
        if (scale <= 0.01f) return
        canvas.save()
        if (scale != 1f) {
            canvas.scale(scale, scale, left + piece.shape.width * size / 2, top + piece.shape.height * size / 2)
        }
        for (p in piece.shape.cells) {
            drawBlock(canvas, left + p.col * size, top + p.row * size, size, piece.color, alpha, 1f, 0f, 0f)
        }
        canvas.restore()
    }

    /** One soft, glossy block. [flash] mixes in white (0..1). */
    private fun drawBlock(
        canvas: Canvas, left: Float, top: Float, size: Float, color: Int,
        alpha: Int, scale: Float, rotation: Float, flash: Float,
    ) {
        val inset = size * 0.06f
        val radius = size * 0.22f
        val cx = left + size / 2
        val cy = top + size / 2
        val half = (size / 2 - inset) * scale
        canvas.save()
        if (rotation != 0f) canvas.rotate(rotation, cx, cy)

        // Darker base gives each block a little depth.
        blockPaint.color = darkPalette[color]
        blockPaint.alpha = alpha
        tmp.set(cx - half, cy - half, cx + half, cy + half)
        canvas.drawRoundRect(tmp, radius * scale, radius * scale, blockPaint)

        // Main face, nudged up so the dark base shows as a bottom edge.
        blockPaint.color = if (flash > 0f) ColorUtils.blendARGB(palette[color], Color.WHITE, flash) else palette[color]
        blockPaint.alpha = alpha
        tmp.set(cx - half, cy - half, cx + half, cy + half - size * 0.08f * scale)
        canvas.drawRoundRect(tmp, radius * scale, radius * scale, blockPaint)

        // Gloss on the top half.
        glossPaint.color = lightPalette[color]
        glossPaint.alpha = (alpha * 0.55f).toInt()
        tmp.set(cx - half + size * 0.1f * scale, cy - half + size * 0.07f * scale,
            cx + half - size * 0.1f * scale, cy - size * 0.06f * scale)
        canvas.drawRoundRect(tmp, radius * 0.7f * scale, radius * 0.7f * scale, glossPaint)
        canvas.restore()
    }

    private fun drawParticles(canvas: Canvas, now: Long): Boolean {
        if (particles.isEmpty()) return false
        val it = particles.iterator()
        while (it.hasNext()) {
            val p = it.next()
            if (now < p.start) continue
            val age = (now - p.start) / 1000f
            val t = (now - p.start) / p.life.toFloat()
            if (t >= 1f) { it.remove(); continue }
            // Air drag makes petals drift rather than fly.
            val drag = 1f - 0.55f * min(t, 1f)
            val x = p.x + p.vx * age * drag + sin(age * 6f + p.rot) * 6 * dp
            val y = p.y + p.vy * age * drag + 0.5f * p.gravity * age * age
            val alpha = if (t < 0.6f) 230 else ((1 - t) / 0.4f * 230).toInt()
            particlePaint.color = ColorUtils.setAlphaComponent(lightPalette[p.color], alpha)
            canvas.save()
            canvas.rotate(p.rot + p.spin * age, x, y)
            tmp.set(x - p.size, y - p.size * 0.55f, x + p.size, y + p.size * 0.55f)
            canvas.drawOval(tmp, particlePaint)
            canvas.restore()
        }
        return true
    }

    private fun drawTexts(canvas: Canvas, now: Long): Boolean {
        if (texts.isEmpty()) return false
        val it = texts.iterator()
        while (it.hasNext()) {
            val ft = it.next()
            if (now < ft.start) continue
            val t = (now - ft.start) / TEXT_MS.toFloat()
            if (t >= 1f) { it.remove(); continue }
            val scale = if (t < 0.25f) overshoot.getInterpolation(t / 0.25f) else 1f
            val alpha = if (t < 0.65f) 255 else ((1 - t) / 0.35f * 255).toInt()
            textPaint.textSize = ft.size * scale
            val y = ft.y - decelerate.getInterpolation(t) * cell * 1.4f
            textPaint.color = ColorUtils.setAlphaComponent(Color.BLACK, alpha / 3)
            canvas.drawText(ft.text, ft.x, y + 2 * dp, textPaint)
            textPaint.color = ColorUtils.setAlphaComponent(ft.color, alpha)
            canvas.drawText(ft.text, ft.x, y, textPaint)
        }
        return true
    }

    private fun lerp(a: Float, b: Float, t: Float) = a + (b - a) * t

    companion object {
        private const val LIFT_MS = 120L
        private const val POP_MS = 300L
        private const val CLEAR_DELAY_MS = 90L
        private const val DISSOLVE_MS = 420L
        private const val RETURN_MS = 200L
        private const val SPAWN_MS = 340L
        private const val TEXT_MS = 1000L
    }
}

package com.gooseco.zenblocks.game

import kotlin.random.Random

/** The result of a move, for the view's animations, sounds and the HUD. */
class MoveResult(
    val slot: Int,
    val piece: Piece,
    val placement: Placement,
    val points: Int,
    /** How many moves in a row have cleared a line, counting this one (0 if none). */
    val combo: Int,
    /** True when the board was left completely empty by this move's clear. */
    val boardCleared: Boolean,
    /** True when this move used up the tray and three new pieces were dealt. */
    val newSet: Boolean,
    /** Tray slots whose piece was swapped because it no longer fit. */
    val replacedSlots: List<Int>,
    val levelComplete: Boolean,
)

/**
 * A whole game: the board, the tray of three pieces, the level and score.
 * A level is [piecesPerLevel] pieces placed (short, medium or long; see
 * [LEVEL_LENGTHS]), then ends on the next move that clears a line. There is
 * no game over.
 */
class GameState(
    val board: Board = Board(),
    private val generator: PieceGenerator = PieceGenerator(),
) {
    val tray: Array<Piece?> = arrayOfNulls(TRAY_SIZE)

    var level = 1; internal set
    var placedInLevel = 0; internal set
    var levelScore = 0; internal set
    var totalScore = 0L; internal set
    var combo = 0; internal set
    var movesSinceClear = 0; internal set
    var linesInLevel = 0; internal set

    /** Time spent playing this level, counted only while the game is on screen. */
    var levelTimeMs = 0L; internal set

    /** How many pieces this level takes. Changes only when a level starts. */
    var piecesPerLevel = DEFAULT_LEVEL_LENGTH; internal set

    /** Best level score and fastest level time, kept separately for each level length. */
    internal val bestScores = HashMap<Int, Int>()
    internal val fastestTimes = HashMap<Int, Long>()

    /** Best score for a level of the current length. */
    val bestLevelScore: Int get() = bestScores[piecesPerLevel] ?: 0

    /** Quickest completed level of the current length, or 0 if none yet. */
    val fastestLevelMs: Long get() = fastestTimes[piecesPerLevel] ?: 0L

    /**
     * Set once [piecesPerLevel] pieces are down and a move then clears a line:
     * a level always ends on a clear.
     */
    var isLevelComplete = false; internal set

    /** All the level's pieces are placed; the level ends with the next clear. */
    val isFinishing: Boolean get() = !isLevelComplete && placedInLevel >= piecesPerLevel

    /** Deals the first tray if it is empty (a new game). */
    fun start() {
        if (tray.all { it == null } && !isLevelComplete) deal()
        ensurePlayable()
    }

    /** Adds playing time to the current level. Ignored once the level is complete. */
    fun addPlayTime(ms: Long) {
        if (ms > 0 && !isLevelComplete) levelTimeMs += ms
    }

    fun canPlace(slot: Int, row: Int, col: Int): Boolean {
        val piece = tray.getOrNull(slot) ?: return false
        return !isLevelComplete && board.canPlace(piece.shape, row, col)
    }

    /** Places the piece in [slot] at [row],[col]. Returns null if it doesn't fit there. */
    fun place(slot: Int, row: Int, col: Int): MoveResult? {
        if (!canPlace(slot, row, col)) return null
        val piece = tray[slot]!!
        val placement = board.place(piece.shape, piece.color, row, col)
        tray[slot] = null
        placedInLevel++

        val lines = placement.lines
        if (lines > 0) {
            combo = if (movesSinceClear <= COMBO_GRACE_MOVES) combo + 1 else 1
            movesSinceClear = 0
            linesInLevel += lines
        } else {
            movesSinceClear++
            if (movesSinceClear > COMBO_GRACE_MOVES) combo = 0
        }
        val boardCleared = lines > 0 && board.isClear
        val points = scoreFor(piece.shape.size, lines, combo, boardCleared)
        levelScore += points
        totalScore += points

        if (placedInLevel >= piecesPerLevel && lines > 0) isLevelComplete = true
        val complete = isLevelComplete
        var newSet = false
        var replaced = emptyList<Int>()
        if (complete) {
            bestScores[piecesPerLevel] = maxOf(bestLevelScore, levelScore)
            if (fastestLevelMs == 0L || levelTimeMs in 1 until fastestLevelMs) fastestTimes[piecesPerLevel] = levelTimeMs
        } else {
            if (tray.all { it == null }) {
                deal()
                newSet = true
            }
            replaced = ensurePlayable()
        }
        return MoveResult(
            slot = slot,
            piece = piece,
            placement = placement,
            points = points,
            combo = if (lines > 0) combo else 0,
            boardCleared = boardCleared,
            newSet = newSet,
            replacedSlots = replaced,
            levelComplete = complete,
        )
    }

    /** Moves on after a completed level: fresh board, fresh pieces, [length] pieces long. */
    fun startNextLevel(length: Int = piecesPerLevel) {
        level++
        resetLevel(length)
    }

    /** Starts the current level over from an empty board. Its score so far is dropped. */
    fun restartLevel(length: Int = piecesPerLevel) {
        totalScore = (totalScore - levelScore).coerceAtLeast(0)
        resetLevel(length)
    }

    private fun resetLevel(length: Int) {
        piecesPerLevel = validLength(length)
        placedInLevel = 0
        isLevelComplete = false
        levelScore = 0
        linesInLevel = 0
        levelTimeMs = 0
        combo = 0
        movesSinceClear = 0
        board.clear()
        tray.fill(null)
        deal()
    }

    private fun deal() {
        generator.nextSet(board, TRAY_SIZE, finishing = isFinishing).forEachIndexed { i, p -> tray[i] = p }
    }

    /** Swaps any tray piece that has nowhere to go. Returns the swapped slots. */
    private fun ensurePlayable(): List<Int> {
        if (!board.hasEmptySquare) board.clear() // can't happen: a full board has cleared
        val swapped = ArrayList<Int>()
        for (i in tray.indices) {
            val piece = tray[i] ?: continue
            if (!board.fitsAnywhere(piece.shape)) {
                tray[i] = generator.replacementFor(board, piece)
                swapped += i
            }
        }
        return swapped
    }

    internal fun restore(
        level: Int, placed: Int, levelScore: Int, total: Long,
        combo: Int, movesSinceClear: Int, lines: Int, tray: List<Piece?>,
        levelTimeMs: Long, length: Int,
        bests: Map<Int, Int>, fastest: Map<Int, Long>,
        complete: Boolean,
    ) {
        this.piecesPerLevel = validLength(length)
        this.levelTimeMs = levelTimeMs.coerceAtLeast(0)
        bestScores.clear(); bests.forEach { (k, v) -> if (v > 0) bestScores[k] = v }
        fastestTimes.clear(); fastest.forEach { (k, v) -> if (v > 0) fastestTimes[k] = v }
        this.level = level.coerceAtLeast(1)
        this.placedInLevel = placed.coerceAtLeast(0)
        this.isLevelComplete = complete && placedInLevel >= piecesPerLevel
        this.levelScore = levelScore.coerceAtLeast(0)
        this.totalScore = total.coerceAtLeast(0)
        this.combo = combo.coerceAtLeast(0)
        this.movesSinceClear = movesSinceClear.coerceAtLeast(0)
        this.linesInLevel = lines.coerceAtLeast(0)
        for (i in this.tray.indices) this.tray[i] = tray.getOrNull(i)
    }

    companion object {
        /** Short, medium and long levels, in pieces. */
        val LEVEL_LENGTHS = listOf(50, 100, 200)
        const val DEFAULT_LEVEL_LENGTH = 100

        fun validLength(length: Int) = if (length in LEVEL_LENGTHS) length else DEFAULT_LEVEL_LENGTH
        const val TRAY_SIZE = 3

        /** A combo survives this many moves without a clear. */
        const val COMBO_GRACE_MOVES = 2

        const val BOARD_CLEAR_BONUS = 300

        /**
         * One point per block placed. Clearing n lines at once scores 10·n²
         * (10, 40, 90...), multiplied by the combo count. Emptying the whole
         * board adds [BOARD_CLEAR_BONUS].
         */
        fun scoreFor(blocks: Int, lines: Int, combo: Int, boardCleared: Boolean): Int {
            var points = blocks
            if (lines > 0) points += 10 * lines * lines * combo.coerceAtLeast(1)
            if (boardCleared) points += BOARD_CLEAR_BONUS
            return points
        }

        fun newGame(random: Random = Random.Default, length: Int = DEFAULT_LEVEL_LENGTH): GameState =
            GameState(Board(), PieceGenerator(random)).also {
                it.piecesPerLevel = validLength(length)
                it.start()
            }
    }
}

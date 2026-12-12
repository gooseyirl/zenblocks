package com.gooseco.zenblocks.game

import kotlin.random.Random

/**
 * Picks the pieces the player is offered. This is where "you can't lose" is
 * kept:
 *
 * 1. A new set of three is only chosen from shapes that fit the board, and
 *    the generator prefers sets that can all be placed one after another.
 * 2. After every move, [GameState] asks [replacementFor] to swap out any piece
 *    still in the tray that no longer fits anywhere.
 *
 * It also rewards building up: shapes that would clear several lines at once
 * are picked more often, and when one can clear [BIG_CLEAR] or more, a new
 * set always includes it.
 *
 * A board always has an empty square (a full board would be all full rows,
 * which clear), and the 1x1 block fits any empty square, so there is always
 * a shape to offer.
 */
class PieceGenerator(private val random: Random = Random.Default) {

    /**
     * Three new pieces for [board]. With [finishing] (the level's pieces are
     * all placed and it ends on the next clear) a set always includes a shape
     * that clears at least one line, if any shape can.
     */
    fun nextSet(board: Board, count: Int = 3, finishing: Boolean = false): List<Piece> {
        val candidates = candidates(board)
        val weighted = candidates.map { it.shape to it.weight }
        // When the board is set up for a big clear (three or more lines at
        // once), always offer a shape that makes it, so building up pays off.
        val need = if (finishing) 1 else BIG_CLEAR
        val big = candidates.filter { it.bestLines >= need }
        val bigPick = if (big.isEmpty()) null else {
            val most = big.maxOf { it.bestLines }
            pick(big.filter { it.bestLines == most }.map { it.shape to it.weight })
        }
        var best: List<Shape>? = null
        repeat(SET_ATTEMPTS) {
            val shapes = List(count) { pick(weighted) }.toMutableList()
            if (bigPick != null) shapes[random.nextInt(count)] = bigPick
            if (best == null) best = shapes
            if (canPlaceAll(board, shapes, intArrayOf(SEARCH_BUDGET))) {
                return withColors(shapes)
            }
        }
        // No set found that's sure to fit together. Each piece still fits on
        // its own, and GameState replaces any that stop fitting.
        return withColors(best ?: List(count) { Shapes.single })
    }

    /** A piece that fits on [board], unlike the [old] one it replaces. */
    fun replacementFor(board: Board, old: Piece): Piece {
        val shape = pick(candidates(board).map { it.shape to it.weight })
        return Piece(shape, old.color)
    }

    private fun withColors(shapes: List<Shape>): List<Piece> {
        val colors = (0 until Shapes.COLORS).shuffled(random)
        return shapes.mapIndexed { i, s -> Piece(s, colors[i % colors.size]) }
    }

    /** A shape that fits, how many lines its best spot clears, and its pick weight. */
    private class Candidate(val shape: Shape, val bestLines: Int, val weight: Int)

    /**
     * Shapes that fit, weighted towards bigger clears: a shape that can clear
     * two lines at once counts 3 times, three or more 8 times. A single-line
     * clear gets no boost, so the game leans towards building up rows and
     * clearing them together rather than one at a time.
     */
    private fun candidates(board: Board): List<Candidate> {
        val out = ArrayList<Candidate>()
        for (shape in Shapes.all) {
            val spots = board.placements(shape)
            if (spots.isEmpty()) continue
            val lines = spots.maxOf { (r, c) ->
                val (rows, cols) = board.linesCompletedBy(shape, r, c)
                rows.size + cols.size
            }
            val boost = when {
                lines >= BIG_CLEAR -> 8
                lines == 2 -> 3
                else -> 1
            }
            out += Candidate(shape, lines, shape.weight * boost)
        }
        if (out.isEmpty()) out += Candidate(Shapes.single, 0, 1)
        return out
    }

    private fun pick(candidates: List<Pair<Shape, Int>>): Shape {
        var roll = random.nextInt(candidates.sumOf { it.second })
        for ((shape, weight) in candidates) {
            roll -= weight
            if (roll < 0) return shape
        }
        return candidates.last().first
    }

    companion object {
        private const val SET_ATTEMPTS = 25
        private const val SEARCH_BUDGET = 3_000

        /** Lines cleared at once that count as a big clear, always offered when possible. */
        const val BIG_CLEAR = 3

        /**
         * True if [shapes] can all be placed on [board] in some order, with
         * clears happening in between. Gives up (false) after [budget] tries.
         */
        fun canPlaceAll(board: Board, shapes: List<Shape>, budget: IntArray): Boolean {
            if (shapes.isEmpty()) return true
            for (i in shapes.indices) {
                if (shapes.subList(0, i).any { it.id == shapes[i].id }) continue
                val shape = shapes[i]
                val rest = shapes.filterIndexed { j, _ -> j != i }
                for (spot in board.placements(shape)) {
                    if (--budget[0] < 0) return false
                    val next = board.copy()
                    next.place(shape, 0, spot.row, spot.col)
                    if (canPlaceAll(next, rest, budget)) return true
                }
            }
            return false
        }
    }
}

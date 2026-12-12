package com.gooseco.zenblocks.game

import kotlin.random.Random

/**
 * Picks the pieces the player is offered, from [Shapes.main] (the classic
 * four-block shapes, the straight five and the 2x3 block). This is where
 * "you can't lose" is kept:
 *
 * 1. A new set of three is only chosen from shapes that fit the board, and
 *    the generator prefers sets that can all be placed one after another.
 * 2. After every move, [GameState] asks [replacementFor] to swap out any piece
 *    still in the tray that no longer fits anywhere.
 *
 * When none of the main shapes fits, the smallest [Shapes.fallback] shape that
 * does is offered. A board always has an empty square (a full board would be
 * all full rows, which clear), and the 1x1 block fits any empty square, so
 * there is always a shape to offer.
 */
class PieceGenerator(private val random: Random = Random.Default) {

    fun nextSet(board: Board, count: Int = 3): List<Piece> {
        val candidates = weightedCandidates(board)
        var best: List<Shape>? = null
        repeat(SET_ATTEMPTS) {
            val shapes = List(count) { pick(candidates) }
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
        val shape = pick(weightedCandidates(board))
        return Piece(shape, old.color)
    }

    private fun withColors(shapes: List<Shape>): List<Piece> {
        val colors = (0 until Shapes.COLORS).shuffled(random)
        return shapes.mapIndexed { i, s -> Piece(s, colors[i % colors.size]) }
    }

    /**
     * Shapes that fit, with their pick weight. Shapes that would finish a
     * row or column count double, so clears come along often and the game
     * stays relaxing.
     */
    private fun weightedCandidates(board: Board): List<Pair<Shape, Int>> {
        val main = candidatesFrom(Shapes.main, board)
        if (main.isNotEmpty()) return main
        // None of the usual shapes fits: offer the smallest fallback that does,
        // so the player is never stuck but the odd shapes stay rare.
        for (shape in Shapes.fallback) {
            if (board.placements(shape).isNotEmpty()) return listOf(shape to 1)
        }
        return listOf(Shapes.single to 1)
    }

    private fun candidatesFrom(shapes: List<Shape>, board: Board): List<Pair<Shape, Int>> {
        val out = ArrayList<Pair<Shape, Int>>()
        for (shape in shapes) {
            val spots = board.placements(shape)
            if (spots.isEmpty()) continue
            val clears = spots.any { (r, c) ->
                val (rows, cols) = board.linesCompletedBy(shape, r, c)
                rows.isNotEmpty() || cols.isNotEmpty()
            }
            out += shape to shape.weight * (if (clears) 2 else 1)
        }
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

package com.gooseco.zenblocks.game

import org.junit.Assert.assertTrue
import org.junit.Test
import kotlin.random.Random

class BigClearTest {

    private fun bestLines(board: Board, shape: Shape) =
        board.placements(shape).maxOfOrNull { (r, c) ->
            val (rows, cols) = board.linesCompletedBy(shape, r, c)
            rows.size + cols.size
        } ?: 0

    @Test
    fun aBoardSetUpForThreeLinesAlwaysGetsThePiece() {
        // Rows 5, 6 and 7 are full except for column 0.
        val board = Board()
        for (r in 5..7) for (c in 1 until Board.SIZE) board.place(Shapes.single, 0, r, c)
        val generator = PieceGenerator(Random(3))
        repeat(100) {
            val set = generator.nextSet(board)
            assertTrue(set.any { bestLines(board, it.shape) >= PieceGenerator.BIG_CLEAR })
        }
    }

    @Test
    fun finishingALevelAlwaysOffersAClear() {
        // Row 7 is full except for column 0.
        val board = Board()
        for (c in 1 until Board.SIZE) board.place(Shapes.single, 0, 7, c)
        val generator = PieceGenerator(Random(8))
        repeat(100) {
            val set = generator.nextSet(board, finishing = true)
            assertTrue(set.any { bestLines(board, it.shape) >= 1 })
        }
    }

    @Test
    fun aPlayerWhoBuildsUpGetsMultiLineClears() {
        // A simple player: takes the biggest clear on offer, otherwise a random move.
        val counts = IntArray(9)
        for (seed in 1..10) {
            val random = Random(seed)
            val game = GameState.newGame(Random(seed * 13 + 5))
            while (!game.isLevelComplete) {
                var bestMove: Triple<Int, Int, Int>? = null
                var bestLines = 0
                for (slot in game.tray.indices) {
                    val piece = game.tray[slot] ?: continue
                    for ((r, c) in game.board.placements(piece.shape)) {
                        val (rows, cols) = game.board.linesCompletedBy(piece.shape, r, c)
                        if (rows.size + cols.size > bestLines) {
                            bestLines = rows.size + cols.size
                            bestMove = Triple(slot, r, c)
                        }
                    }
                }
                val move = bestMove ?: run {
                    val slot = game.tray.indices.filter { game.tray[it] != null }.random(random)
                    val spot = game.board.placements(game.tray[slot]!!.shape).random(random)
                    Triple(slot, spot.row, spot.col)
                }
                game.place(move.first, move.second, move.third)
                counts[minOf(bestLines, 8)]++
            }
        }
        println("clears by size (1..4+): ${counts[1]} ${counts[2]} ${counts[3]} ${counts.drop(4).sum()}")
        assertTrue(counts.drop(2).sum() > 0)
    }
}

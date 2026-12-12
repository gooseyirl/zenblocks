package com.gooseco.zenblocks.game

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import kotlin.random.Random

class ShapesTest {

    @Test
    fun mainShapesAreTheClassicPiecesPlusFiveLineAndTwoByThree() {
        assertEquals(23, Shapes.main.size)
        val sizes = Shapes.main.groupingBy { it.size }.eachCount()
        assertEquals(mapOf(4 to 19, 5 to 2, 6 to 2), sizes)
        assertTrue(Shapes.main.none { it in Shapes.fallback })
        assertEquals(Shapes.all.size, Shapes.main.size + Shapes.fallback.size)
        assertEquals(Shapes.single, Shapes.fallback.first())
    }

    @Test
    fun anEmptyBoardOnlyGetsMainShapes() {
        val generator = PieceGenerator(Random(1))
        repeat(200) {
            generator.nextSet(Board()).forEach { assertTrue(it.shape in Shapes.main) }
        }
    }

    @Test
    fun fallbackShapesAreRare() {
        // A random player over many levels: how often does an odd shape appear?
        var dealt = 0
        var fallback = 0
        for (seed in 1..10) {
            val random = Random(seed)
            val game = GameState.newGame(Random(seed * 7 + 1))
            repeat(3) {
                while (!game.isLevelComplete) {
                    val slot = game.tray.indices.filter { game.tray[it] != null }.random(random)
                    val piece = game.tray[slot]!!
                    dealt++
                    if (piece.shape in Shapes.fallback) fallback++
                    val spot = game.board.placements(piece.shape).random(random)
                    game.place(slot, spot.row, spot.col)
                }
                game.startNextLevel()
            }
        }
        println("fallback shapes placed: $fallback of $dealt")
        assertTrue("fallback $fallback of $dealt", fallback * 10 < dealt)
    }
}

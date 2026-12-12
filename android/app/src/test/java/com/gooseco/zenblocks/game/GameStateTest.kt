package com.gooseco.zenblocks.game

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import kotlin.random.Random

class GameStateTest {

    @Test
    fun scoring() {
        assertEquals(4, GameState.scoreFor(4, 0, 0, false))
        assertEquals(4 + 10, GameState.scoreFor(4, 1, 1, false))
        assertEquals(4 + 40 * 2, GameState.scoreFor(4, 2, 2, false))
        assertEquals(4 + 10 + 300, GameState.scoreFor(4, 1, 1, true))
    }

    @Test
    fun levelIsOneHundredPiecesThenFreshBoard() {
        val random = Random(3)
        val game = GameState.newGame(Random(4))
        var dealt = 0
        while (!game.isLevelComplete) {
            val slot = game.tray.indices.first { game.tray[it] != null }
            val spot = game.board.placements(game.tray[slot]!!.shape).random(random)
            val result = game.place(slot, spot.row, spot.col)!!
            if (result.newSet) dealt++
        }
        assertEquals(100, game.placedInLevel)
        // 100 pieces = 33 full trays dealt after the first, plus one piece.
        assertEquals(33, dealt)
        assertNull("no moves once the level is done", game.place(0, 0, 0))
        val score = game.levelScore
        assertTrue(score >= 100)
        assertEquals(score, game.bestLevelScore)

        game.startNextLevel()
        assertEquals(2, game.level)
        assertEquals(0, game.placedInLevel)
        assertEquals(0, game.levelScore)
        assertTrue(game.board.isClear)
        assertEquals(3, game.tray.count { it != null })
    }

    @Test
    fun saveAndRestore() {
        val game = GameState.newGame(Random(9))
        repeat(10) {
            val slot = game.tray.indices.first { game.tray[it] != null }
            val spot = game.board.placements(game.tray[slot]!!.shape).first()
            game.place(slot, spot.row, spot.col)
        }
        val text = GameSave.encode(game)
        val restored = GameSave.decode(text)
        assertNotNull(restored)
        assertEquals(text, GameSave.encode(restored!!))
        assertEquals(10, restored.placedInLevel)

        assertNull(GameSave.decode(null))
        assertNull(GameSave.decode("v1|garbage"))
        assertNull(GameSave.decode(text.replace("v2|", "v0|")))
    }

    @Test
    fun levelTimerCountsUntilCompleteAndTracksFastest() {
        val game = GameState.newGame(Random(5))
        game.addPlayTime(1_000)
        while (!game.isLevelComplete) {
            val slot = game.tray.indices.first { game.tray[it] != null }
            val spot = game.board.placements(game.tray[slot]!!.shape).first()
            game.place(slot, spot.row, spot.col)
            game.addPlayTime(500)
        }
        // The last 500 came after the level was complete, so it isn't counted.
        assertEquals(1_000L + 99 * 500, game.levelTimeMs)
        assertEquals(game.levelTimeMs, game.fastestLevelMs)

        val saved = GameSave.decode(GameSave.encode(game))!!
        assertEquals(game.levelTimeMs, saved.levelTimeMs)
        assertEquals(game.fastestLevelMs, saved.fastestLevelMs)

        game.startNextLevel()
        assertEquals(0L, game.levelTimeMs)
        assertEquals(50_500L, game.fastestLevelMs)
    }

    @Test
    fun oldSavesStillLoad() {
        val game = GameState.newGame(Random(2))
        val v1 = GameSave.encode(game).split('|').take(11).joinToString("|").replaceFirst("v2", "v1")
        val loaded = GameSave.decode(v1)
        assertNotNull(loaded)
        assertEquals(0L, loaded!!.levelTimeMs)
    }
}

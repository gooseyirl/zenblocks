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
        assertNull(GameSave.decode(text.replace("v3|", "v0|")))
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
        val v3 = GameSave.encode(game).split('|')
        // v2: level..lines, with best at index 5, board, tray, time, fastest.
        val v2 = (listOf("v2") + v3.subList(1, 5) + "77" + v3.subList(5, 11) + "40000").joinToString("|")
        val fromV2 = GameSave.decode(v2)!!
        assertEquals(100, fromV2.piecesPerLevel)
        assertEquals(77, fromV2.bestLevelScore)
        assertEquals(40_000L, fromV2.fastestLevelMs)

        val v1 = v2.split('|').take(11).joinToString("|").replaceFirst("v2", "v1")
        val loaded = GameSave.decode(v1)
        assertNotNull(loaded)
        assertEquals(0L, loaded!!.levelTimeMs)
        assertEquals(77, loaded.bestLevelScore)
    }

    private fun finishLevel(game: GameState, msPerMove: Long) {
        while (!game.isLevelComplete) {
            val slot = game.tray.indices.first { game.tray[it] != null }
            val spot = game.board.placements(game.tray[slot]!!.shape).first()
            game.addPlayTime(msPerMove)
            game.place(slot, spot.row, spot.col)
        }
    }

    @Test
    fun levelLengthsAndRecordsPerLength() {
        assertEquals(listOf(50, 100, 200), GameState.LEVEL_LENGTHS)
        assertEquals(100, GameState.newGame(Random(1), length = 7).piecesPerLevel)

        val game = GameState.newGame(Random(6), length = 50)
        assertEquals(50, game.piecesPerLevel)
        finishLevel(game, 100)
        assertEquals(50, game.placedInLevel)
        assertEquals(5_000L, game.fastestLevelMs)
        val shortBest = game.bestLevelScore

        game.startNextLevel(200)
        assertEquals(200, game.piecesPerLevel)
        assertEquals("no record yet at this length", 0L, game.fastestLevelMs)
        assertEquals(0, game.bestLevelScore)
        finishLevel(game, 100)
        assertEquals(20_000L, game.fastestLevelMs)

        val restored = GameSave.decode(GameSave.encode(game))!!
        assertEquals(200, restored.piecesPerLevel)
        assertTrue(restored.isLevelComplete)
        restored.startNextLevel(50)
        assertEquals(5_000L, restored.fastestLevelMs)
        assertEquals(shortBest, restored.bestLevelScore)

        restored.restartLevel(100)
        assertEquals(100, restored.piecesPerLevel)
        assertEquals(0, restored.placedInLevel)
    }
}

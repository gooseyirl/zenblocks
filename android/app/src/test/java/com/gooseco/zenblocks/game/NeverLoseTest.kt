package com.gooseco.zenblocks.game

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Test
import kotlin.random.Random

/**
 * The game's promise: every piece in the tray always has somewhere to go.
 * Plays many levels with players of different skill (including one that
 * plays as badly as it can) and checks it after every move.
 */
class NeverLoseTest {

    private fun assertTrayPlayable(game: GameState, context: String) {
        val pieces = game.tray.filterNotNull()
        assertTrue("tray empty mid-level: $context", pieces.isNotEmpty())
        for (p in pieces) {
            if (!game.board.fitsAnywhere(p.shape)) fail("${p.shape} has nowhere to go: $context\n${game.board.encode()}")
        }
    }

    /** Picks a move: random, or the one that leaves the board fullest (worst play). */
    private fun chooseMove(game: GameState, random: Random, worst: Boolean): Triple<Int, Int, Int> {
        val moves = ArrayList<Triple<Int, Int, Int>>()
        for (slot in game.tray.indices) {
            val p = game.tray[slot] ?: continue
            for (spot in game.board.placements(p.shape)) moves += Triple(slot, spot.row, spot.col)
        }
        if (!worst) return moves.random(random)
        return moves.maxBy { (slot, r, c) ->
            val b = game.board.copy()
            b.place(game.tray[slot]!!.shape, 0, r, c)
            b.filledCount * 10 + random.nextInt(10)
        }
    }

    private fun play(seed: Int, levels: Int, worst: Boolean, lengths: List<Int> = listOf(100)) {
        val random = Random(seed)
        val game = GameState.newGame(Random(seed * 31 + 7), length = lengths[0])
        repeat(levels) { lvl ->
            var moves = 0
            while (!game.isLevelComplete) {
                assertTrayPlayable(game, "seed $seed level ${lvl + 1} move $moves")
                val (slot, r, c) = chooseMove(game, random, worst)
                assertNotNull(game.place(slot, r, c))
                moves++
            }
            assertEquals(game.piecesPerLevel, moves)
            game.startNextLevel(lengths[(lvl + 1) % lengths.size])
        }
        assertEquals(levels + 1, game.level)
    }

    @Test
    fun randomPlayerNeverGetsStuck() {
        for (seed in 1..20) play(seed, levels = 3, worst = false)
    }

    @Test
    fun worstPossiblePlayerNeverGetsStuck() {
        for (seed in 1..8) play(seed, levels = 2, worst = true)
    }

    @Test
    fun shortAndMediumLevelsNeverGetStuck() {
        for (seed in 1..10) play(seed, levels = 6, worst = seed % 2 == 0, lengths = listOf(50, 200, 100))
    }
}

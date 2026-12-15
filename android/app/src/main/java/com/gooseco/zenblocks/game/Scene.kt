package com.gooseco.zenblocks.game

/**
 * The quiet places the game moves through: every [LEVELS_PER_SCENE] cleared
 * levels the background changes scene. Each scene has a few top-of-screen
 * colours (the shifting background drifts between them as lines clear, like
 * [BackgroundCycle]) and a gentle ambient effect drawn behind the board.
 */
enum class Scene(val colors: IntArray, val ambient: Ambient) {
    DAWN(intArrayOf(0xFF2E2233.toInt(), 0xFF38283A.toInt(), 0xFF33262E.toInt()), Ambient.MOTES),
    RAIN(intArrayOf(0xFF1A2430.toInt(), 0xFF1E2A37.toInt(), 0xFF18232E.toInt()), Ambient.RAIN),
    FOREST(intArrayOf(0xFF14261F.toInt(), 0xFF1C2D22.toInt(), 0xFF12302F.toInt()), Ambient.FIREFLIES),
    SNOW(intArrayOf(0xFF1E2838.toInt(), 0xFF252E40.toInt(), 0xFF1B2534.toInt()), Ambient.SNOW),
    NIGHT(intArrayOf(0xFF111A2E.toInt(), 0xFF171B33.toInt(), 0xFF1D2333.toInt()), Ambient.STARS);

    enum class Ambient { MOTES, RAIN, FIREFLIES, SNOW, STARS }

    /** The colour at [phase] (0..1, wrapping), blended between this scene's colours. */
    fun colorAt(phase: Float): Int {
        val pos = BackgroundCycle.advance(phase, 0f) * colors.size
        val i = pos.toInt().coerceIn(0, colors.size - 1)
        return BackgroundCycle.blend(colors[i], colors[(i + 1) % colors.size], pos - i)
    }

    companion object {
        const val LEVELS_PER_SCENE = 3

        /** The scene for a player who has cleared [levelsCleared] levels. */
        fun forLevels(levelsCleared: Int): Scene =
            entries[(levelsCleared.coerceAtLeast(0) / LEVELS_PER_SCENE) % entries.size]
    }
}

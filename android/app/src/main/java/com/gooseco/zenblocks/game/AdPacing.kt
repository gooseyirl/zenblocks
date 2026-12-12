package com.gooseco.zenblocks.game

/** When the full-screen ad shows: after every [LEVELS_PER_AD] completed levels, never between. */
object AdPacing {
    const val LEVELS_PER_AD = 5

    fun isAdDueAfter(completedLevel: Int): Boolean =
        completedLevel > 0 && completedLevel % LEVELS_PER_AD == 0
}

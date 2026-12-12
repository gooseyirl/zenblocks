package com.gooseco.zenblocks.game

/**
 * The calming background colours the game drifts through. The position in
 * the cycle ("phase") runs from 0 to 1 and wraps: each cleared line moves it
 * on [STEP_PER_LINE], and each new level jumps it on [STEP_PER_LEVEL] so the
 * next level looks clearly different.
 */
object BackgroundCycle {
    const val STEP_PER_LINE = 0.01f
    const val STEP_PER_LEVEL = 0.25f

    /** Top-of-screen colours, in cycle order. All dark enough for the pastel blocks to stand out. */
    val colors: IntArray = intArrayOf(
        0xFF1D2333.toInt(), // Dusk
        0xFF13293B.toInt(), // Ocean
        0xFF12302F.toInt(), // Lagoon
        0xFF1C2D22.toInt(), // Moss
        0xFF2E2820.toInt(), // Sandstone
        0xFF2A2135.toInt(), // Twilight
    )

    fun advance(phase: Float, by: Float): Float {
        val p = (phase + by) % 1f
        return if (p < 0f) p + 1f else p
    }

    /** The colour at [phase], blended smoothly between the two nearest colours. */
    fun colorAt(phase: Float): Int {
        val pos = advance(phase, 0f) * colors.size
        val i = pos.toInt().coerceIn(0, colors.size - 1)
        val f = pos - i
        return blend(colors[i], colors[(i + 1) % colors.size], f)
    }

    fun blend(a: Int, b: Int, f: Float): Int {
        fun ch(shift: Int): Int {
            val x = (a shr shift) and 0xFF
            val y = (b shr shift) and 0xFF
            return (x + (y - x) * f + 0.5f).toInt().coerceIn(0, 255)
        }
        return (0xFF shl 24) or (ch(16) shl 16) or (ch(8) shl 8) or ch(0)
    }
}

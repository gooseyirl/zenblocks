package com.gooseco.zenblocks.game

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class BackgroundCycleTest {
    @Test
    fun phaseWrapsAround() {
        assertEquals(0.1f, BackgroundCycle.advance(0.95f, 0.15f), 1e-5f)
        assertEquals(0.25f, BackgroundCycle.advance(0f, BackgroundCycle.STEP_PER_LEVEL), 1e-5f)
        // 100 lines is one full trip round the colours.
        var p = 0.3f
        repeat(100) { p = BackgroundCycle.advance(p, BackgroundCycle.STEP_PER_LINE) }
        assertEquals(0.3f, p, 1e-3f)
    }

    @Test
    fun coloursBlendSmoothly() {
        val c = BackgroundCycle.colors
        assertEquals(c[0], BackgroundCycle.colorAt(0f))
        assertEquals(c[1], BackgroundCycle.colorAt(1f / c.size))
        assertEquals(c[0], BackgroundCycle.colorAt(1f)) // wraps back to the start
        val oneLine = BackgroundCycle.colorAt(BackgroundCycle.STEP_PER_LINE)
        assertNotEquals(c[0], BackgroundCycle.colorAt(0.1f))
        // A single line is only a small step.
        for (shift in intArrayOf(0, 8, 16)) {
            val diff = kotlin.math.abs(((oneLine shr shift) and 0xFF) - ((c[0] shr shift) and 0xFF))
            assertTrue("one line changed a channel by $diff", diff <= 2)
        }
    }
}

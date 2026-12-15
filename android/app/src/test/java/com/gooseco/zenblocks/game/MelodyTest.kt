package com.gooseco.zenblocks.game

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import kotlin.random.Random

class MelodyTest {
    @Test
    fun theTuneWandersGentlyWithinItsRange() {
        val melody = Melody(Random(3))
        var last = 0
        repeat(2000) {
            val before = melody.degree
            val note = melody.next()
            assertNotEquals("a note repeated", last, note)
            assertTrue(melody.degree in Melody.MIN..Melody.MAX)
            assertTrue("jumped from $before to ${melody.degree}", kotlin.math.abs(melody.degree - before) <= 2)
            // Sound playback rates must stay between 0.5x and 2x.
            assertTrue(note in -12..12 && melody.harmony() in -12..12 && melody.harmony() != note)
            last = note
        }
    }

    @Test
    fun scaleNotes() {
        assertEquals(0, Melody.semitones(0))
        assertEquals(7, Melody.semitones(3))
        assertEquals(12, Melody.semitones(5))
        assertEquals(-3, Melody.semitones(-1))
        assertEquals(-5, Melody.semitones(-2))
    }
}

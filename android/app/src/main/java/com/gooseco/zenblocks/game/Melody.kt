package com.gooseco.zenblocks.game

import kotlin.random.Random

/**
 * A slow, wandering tune on a major pentatonic scale, one note per line
 * clear, so a session gradually builds a melody. It moves mostly by one
 * step (sometimes two), never repeats a note straight away, stays within a
 * comfortable range, and drifts home to the root at the end of each
 * [PHRASE]-note phrase.
 */
class Melody(private val random: Random = Random.Default) {

    /** Position on the scale: 0 is the root, 5 is the root an octave up. */
    var degree = 0
        private set
    private var count = 0

    /** The next note, in semitones from the root. */
    fun next(): Int {
        count++
        degree = if (count % PHRASE == 0 && degree != 0 && kotlin.math.abs(degree) <= 2) {
            0 // end the phrase at home
        } else {
            var step = STEPS[random.nextInt(STEPS.size)]
            // Turn back at the edges of the range.
            if (degree + step > MAX || degree + step < MIN) step = -step
            degree + step
        }
        return semitones(degree)
    }

    /**
     * A soft harmony for the current note: two scale steps above it, or two
     * below near the top of the range so the pitch stays comfortable.
     */
    fun harmony(): Int = semitones(if (degree + 2 <= MAX) degree + 2 else degree - 2)

    companion object {
        const val PHRASE = 8
        const val MIN = -2
        const val MAX = 4
        /** Small moves, mostly by one step. */
        private val STEPS = intArrayOf(1, -1, 1, -1, 1, -1, 2, -2)
        private val SCALE = intArrayOf(0, 2, 4, 7, 9)

        fun semitones(degree: Int): Int =
            12 * Math.floorDiv(degree, SCALE.size) + SCALE[Math.floorMod(degree, SCALE.size)]
    }
}

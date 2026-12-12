package com.gooseco.zenblocks.game

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Test

class BoardTest {
    private fun shape(pattern: String) = Shapes.all.first { s ->
        val cells = pattern.split('/').flatMapIndexed { r, line ->
            line.mapIndexedNotNull { c, ch -> if (ch == '#') Cell(r, c) else null }
        }
        s.cells == cells
    }

    @Test
    fun placingFillsSquaresAndRejectsOverlaps() {
        val board = Board()
        val square = shape("##/##")
        board.place(square, 2, 0, 0)
        assertEquals(4, board.filledCount)
        assertEquals(2, board.colorAt(1, 1))
        assertFalse(board.canPlace(square, 1, 1))
        assertFalse(board.canPlace(square, 7, 7)) // off the edge
        assertTrue(board.canPlace(square, 2, 2))
    }

    @Test
    fun fullRowAndColumnClearTogether() {
        val board = Board()
        for (r in 0..6) board.place(Shapes.single, 1, r, 0)
        for (c in 1..7) board.place(Shapes.single, 2, 7, c)
        assertEquals(14, board.filledCount)
        val placement = board.place(Shapes.single, 3, 7, 0)
        assertEquals(listOf(7), placement.clearedRows)
        assertEquals(listOf(0), placement.clearedCols)
        assertEquals(15, placement.clearedCells.size) // the corner counts once
        assertTrue(board.isClear)
    }

    @Test
    fun previewMatchesActualClear() {
        val board = Board()
        val line4 = shape("####")
        board.place(line4, 0, 5, 0)
        val (rows, cols) = board.linesCompletedBy(line4, 5, 4)
        assertEquals(listOf(5), rows)
        assertTrue(cols.isEmpty())
        val placement = board.place(line4, 3, 5, 4)
        assertEquals(listOf(5), placement.clearedRows)
        assertEquals(8, placement.clearedCells.size)
        assertTrue(board.isClear)
    }

    @Test
    fun encodeDecodeRoundTrip() {
        val board = Board()
        board.place(shape("###/#.."), 4, 2, 3)
        val copy = Board.decode(board.encode())
        assertNotNull(copy)
        assertEquals(board.encode(), copy!!.encode())
        assertEquals(null, Board.decode("nonsense"))
    }
}

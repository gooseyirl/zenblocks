package com.gooseco.zenblocks.game

/** What happened when a piece was put down. */
class Placement(
    /** The squares the piece filled. */
    val placed: List<Cell>,
    val clearedRows: List<Int>,
    val clearedCols: List<Int>,
    /** Every square that was cleared, with the colour it had (palette index). */
    val clearedCells: List<Pair<Cell, Int>>,
) {
    val lines: Int get() = clearedRows.size + clearedCols.size
}

/**
 * The square grid. Each square holds 0 when empty, or a palette index + 1.
 * Full rows and columns are cleared together as soon as a piece is placed.
 */
class Board(val size: Int = SIZE) {
    private val cells = IntArray(size * size)

    operator fun get(row: Int, col: Int): Int = cells[row * size + col]

    fun isEmpty(row: Int, col: Int) = cells[row * size + col] == 0

    /** Palette index of the block at [row],[col], or -1 if empty. */
    fun colorAt(row: Int, col: Int) = cells[row * size + col] - 1

    val filledCount: Int get() = cells.count { it != 0 }
    val isClear: Boolean get() = cells.all { it == 0 }
    val hasEmptySquare: Boolean get() = cells.any { it == 0 }

    fun canPlace(shape: Shape, row: Int, col: Int): Boolean {
        if (row < 0 || col < 0 || row + shape.height > size || col + shape.width > size) return false
        return shape.cells.all { cells[(row + it.row) * size + col + it.col] == 0 }
    }

    /** Every top-left square where [shape] can go. */
    fun placements(shape: Shape): List<Cell> {
        val out = ArrayList<Cell>()
        for (r in 0..size - shape.height) for (c in 0..size - shape.width) {
            if (canPlace(shape, r, c)) out += Cell(r, c)
        }
        return out
    }

    fun fitsAnywhere(shape: Shape): Boolean {
        for (r in 0..size - shape.height) for (c in 0..size - shape.width) {
            if (canPlace(shape, r, c)) return true
        }
        return false
    }

    /**
     * Rows and columns that would be full if [shape] went at [row],[col].
     * Doesn't change the board. Used for the drag preview and the generator.
     */
    fun linesCompletedBy(shape: Shape, row: Int, col: Int): Pair<List<Int>, List<Int>> {
        val rows = ArrayList<Int>(2)
        val cols = ArrayList<Int>(2)
        val touchedRows = shape.cells.map { row + it.row }.distinct()
        val touchedCols = shape.cells.map { col + it.col }.distinct()
        for (r in touchedRows) {
            var full = true
            for (c in 0 until size) {
                if (cells[r * size + c] == 0 && shape.cells.none { row + it.row == r && col + it.col == c }) {
                    full = false; break
                }
            }
            if (full) rows += r
        }
        for (c in touchedCols) {
            var full = true
            for (r in 0 until size) {
                if (cells[r * size + c] == 0 && shape.cells.none { row + it.row == r && col + it.col == c }) {
                    full = false; break
                }
            }
            if (full) cols += c
        }
        return rows to cols
    }

    /** Puts [shape] down and clears any full rows and columns. Call [canPlace] first. */
    fun place(shape: Shape, color: Int, row: Int, col: Int): Placement {
        require(canPlace(shape, row, col)) { "$shape doesn't fit at $row,$col" }
        val placed = shape.cells.map { Cell(row + it.row, col + it.col) }
        for (p in placed) cells[p.row * size + p.col] = color + 1

        val fullRows = (0 until size).filter { r -> (0 until size).all { c -> cells[r * size + c] != 0 } }
        val fullCols = (0 until size).filter { c -> (0 until size).all { r -> cells[r * size + c] != 0 } }
        val cleared = LinkedHashMap<Int, Int>()
        for (r in fullRows) for (c in 0 until size) cleared[r * size + c] = cells[r * size + c] - 1
        for (c in fullCols) for (r in 0 until size) cleared[r * size + c] = cells[r * size + c] - 1
        for (index in cleared.keys) cells[index] = 0
        return Placement(
            placed = placed,
            clearedRows = fullRows,
            clearedCols = fullCols,
            clearedCells = cleared.map { (index, color) -> Cell(index / size, index % size) to color },
        )
    }

    fun clear() = cells.fill(0)

    fun copy(): Board = Board(size).also { cells.copyInto(it.cells) }

    /** One character per square, row by row: '.' for empty, else '1'..'9'. */
    fun encode(): String = buildString(cells.size) {
        for (v in cells) append(if (v == 0) '.' else ('0' + v))
    }

    companion object {
        const val SIZE = 8

        fun decode(text: String, size: Int = SIZE): Board? {
            if (text.length != size * size) return null
            val board = Board(size)
            for (i in text.indices) {
                val ch = text[i]
                board.cells[i] = when {
                    ch == '.' -> 0
                    ch in '1'..('0' + Shapes.COLORS) -> ch - '0'
                    else -> return null
                }
            }
            return board
        }
    }
}

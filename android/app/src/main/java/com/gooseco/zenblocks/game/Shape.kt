package com.gooseco.zenblocks.game

/** One square of a shape or board, by row and column. */
data class Cell(val row: Int, val col: Int)

/**
 * A piece's outline. [id] is its index in [Shapes.all] and is what the save
 * file stores. [weight] is how often the generator picks it, relative to others.
 */
class Shape(val id: Int, val cells: List<Cell>, val weight: Int) {
    val width: Int = cells.maxOf { it.col } + 1
    val height: Int = cells.maxOf { it.row } + 1
    val size: Int get() = cells.size

    override fun toString() = "Shape($id, ${width}x$height, $size cells)"
}

/** A shape in the tray, with the colour it is drawn in (an index into the palette). */
data class Piece(val shape: Shape, val color: Int)

object Shapes {
    /** Number of block colours. The view's palette has this many entries. */
    const val COLORS = 7

    // Weights: among the main shapes each classic piece (I, O, T, S, Z, L, J)
    // adds up to 8 over its rotations, the straight five and the 2x3 to 4.
    private val patterns: List<Pair<String, Int>> = listOf(
        // Lines
        "#" to 2,
        "##" to 3, "#/#" to 3,
        "###" to 3, "#/#/#" to 3,
        "####" to 4, "#/#/#/#" to 4,
        "#####" to 2, "#/#/#/#/#" to 2,
        // Squares and rectangles
        "##/##" to 8,
        "###/###/###" to 1,
        "###/###" to 2, "##/##/##" to 2,
        // Small corners
        "##/#." to 3, "##/.#" to 3, "#./##" to 3, ".#/##" to 3,
        // L shapes
        "#./#./##" to 2, ".#/.#/##" to 2, "##/#./#." to 2, "##/.#/.#" to 2,
        "###/#.." to 2, "###/..#" to 2, "#../###" to 2, "..#/###" to 2,
        // T shapes
        "###/.#." to 2, ".#./###" to 2, "#./##/#." to 2, ".#/##/.#" to 2,
        // S and Z
        ".##/##." to 4, "##./.##" to 4, "#./##/.#" to 4, ".#/##/#." to 4,
        // Big corners
        "###/#../#.." to 1, "###/..#/..#" to 1, "#../#../###" to 1, "..#/..#/###" to 1,
    )

    val all: List<Shape> = patterns.mapIndexed { id, (pattern, weight) ->
        val cells = pattern.split('/').flatMapIndexed { row, line ->
            line.mapIndexedNotNull { col, ch -> if (ch == '#') Cell(row, col) else null }
        }
        Shape(id, cells, weight)
    }

    /**
     * The shapes normally dealt: the seven classic four-block pieces (I, O, T,
     * S, Z, L and J, in every rotation), the straight five and the 2x3 block.
     * The others are only offered when none of these fits, so the player can
     * still never get stuck.
     */
    private val mainPatterns = setOf(
        "####", "#/#/#/#",
        "##/##",
        "###/.#.", ".#./###", "#./##/#.", ".#/##/.#",
        ".##/##.", "##./.##", "#./##/.#", ".#/##/#.",
        "#./#./##", ".#/.#/##", "##/#./#.", "##/.#/.#",
        "###/#..", "###/..#", "#../###", "..#/###",
        "#####", "#/#/#/#/#",
        "###/###", "##/##/##",
    )

    val main: List<Shape> = all.filter { patterns[it.id].first in mainPatterns }

    /** Fallback shapes, smallest first, for a board where no [main] shape fits. */
    val fallback: List<Shape> = (all - main.toSet()).sortedBy { it.size }

    /** The 1x1 block. It fits on any board with an empty square. */
    val single: Shape = all[0]

    fun byId(id: Int): Shape? = all.getOrNull(id)
}

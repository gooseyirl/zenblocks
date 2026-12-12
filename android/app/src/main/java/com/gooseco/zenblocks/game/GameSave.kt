package com.gooseco.zenblocks.game

/**
 * Turns a [GameState] into one line of text for SharedPreferences, and back.
 * A hand-written format, so R8 has no reflection to worry about.
 *
 * `v1|level|placed|levelScore|total|best|combo|movesSinceClear|lines|board|tray`
 * where tray is three `shapeId:color` entries (or `-`) joined by commas.
 */
object GameSave {
    private const val VERSION = "v1"

    fun encode(game: GameState): String = listOf(
        VERSION,
        game.level, game.placedInLevel, game.levelScore, game.totalScore,
        game.bestLevelScore, game.combo, game.movesSinceClear, game.linesInLevel,
        game.board.encode(),
        game.tray.joinToString(",") { p -> if (p == null) "-" else "${p.shape.id}:${p.color}" },
    ).joinToString("|")

    /** The saved game, or null if [text] is missing or damaged (start a new game then). */
    fun decode(text: String?, generator: PieceGenerator = PieceGenerator()): GameState? {
        if (text.isNullOrBlank()) return null
        val parts = text.split('|')
        if (parts.size != 11 || parts[0] != VERSION) return null
        return try {
            val board = Board.decode(parts[9]) ?: return null
            val tray = parts[10].split(',').map { entry ->
                if (entry == "-") null else {
                    val (id, color) = entry.split(':').map { it.toInt() }
                    val shape = Shapes.byId(id) ?: return null
                    if (color !in 0 until Shapes.COLORS) return null
                    Piece(shape, color)
                }
            }
            if (tray.size != GameState.TRAY_SIZE) return null
            GameState(board, generator).apply {
                restore(
                    level = parts[1].toInt(), placed = parts[2].toInt(),
                    levelScore = parts[3].toInt(), total = parts[4].toLong(),
                    best = parts[5].toInt(), combo = parts[6].toInt(),
                    movesSinceClear = parts[7].toInt(), lines = parts[8].toInt(),
                    tray = tray,
                )
                start()
            }
        } catch (e: NumberFormatException) {
            null
        }
    }
}

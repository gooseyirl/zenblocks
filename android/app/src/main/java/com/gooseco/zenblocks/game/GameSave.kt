package com.gooseco.zenblocks.game

/**
 * Turns a [GameState] into one line of text for SharedPreferences, and back.
 * A hand-written format, so R8 has no reflection to worry about.
 *
 * `v4|level|placed|levelScore|total|combo|movesSinceClear|lines|board|tray|levelTimeMs|piecesPerLevel|records|complete`
 * where tray is three `shapeId:color` entries (or `-`) joined by commas, and
 * records is `length:bestScore:fastestMs` entries joined by commas.
 *
 * Older saves still load: `v3` (no complete flag: complete once all pieces
 * were placed), `v2` (`...|best|...|tray|levelTimeMs|fastestMs`)
 * and `v1` (no times). Their levels were 100 pieces.
 */
object GameSave {
    private const val VERSION = "v4"

    fun encode(game: GameState): String = listOf(
        VERSION,
        game.level, game.placedInLevel, game.levelScore, game.totalScore,
        game.combo, game.movesSinceClear, game.linesInLevel,
        game.board.encode(),
        game.tray.joinToString(",") { p -> if (p == null) "-" else "${p.shape.id}:${p.color}" },
        game.levelTimeMs, game.piecesPerLevel,
        (game.bestScores.keys + game.fastestTimes.keys).toSortedSet().joinToString(",") {
            "$it:${game.bestScores[it] ?: 0}:${game.fastestTimes[it] ?: 0}"
        },
        if (game.isLevelComplete) 1 else 0,
    ).joinToString("|")

    /** The saved game, or null if [text] is missing or damaged (start a new game then). */
    fun decode(text: String?, generator: PieceGenerator = PieceGenerator()): GameState? {
        if (text.isNullOrBlank()) return null
        val p = text.split('|')
        return try {
            when {
                (p[0] == VERSION && p.size == 14) || (p[0] == "v3" && p.size == 13) -> build(
                    generator, p[1], p[2], p[3], p[4], p[5], p[6], p[7], p[8], p[9],
                    levelTime = p[10].toLong(), length = p[11].toInt(), records = parseRecords(p[12]),
                    complete = if (p.size == 14) p[13] == "1" else p[2].toInt() >= p[11].toInt(),
                )
                (p[0] == "v2" && p.size == 13) || (p[0] == "v1" && p.size == 11) -> build(
                    generator, p[1], p[2], p[3], p[4], p[6], p[7], p[8], p[9], p[10],
                    levelTime = p.getOrNull(11)?.toLong() ?: 0L, length = 100,
                    records = mapOf(100 to (p[5].toInt() to (p.getOrNull(12)?.toLong() ?: 0L))),
                    complete = p[2].toInt() >= 100,
                )
                else -> null
            }
        } catch (e: NumberFormatException) {
            null
        } catch (e: IndexOutOfBoundsException) {
            null
        }
    }

    private fun parseRecords(text: String): Map<Int, Pair<Int, Long>> =
        if (text.isEmpty()) emptyMap() else text.split(',').associate { entry ->
            val (length, best, fastest) = entry.split(':')
            length.toInt() to (best.toInt() to fastest.toLong())
        }

    private fun build(
        generator: PieceGenerator,
        level: String, placed: String, levelScore: String, total: String,
        combo: String, movesSinceClear: String, lines: String, boardText: String, trayText: String,
        levelTime: Long, length: Int, records: Map<Int, Pair<Int, Long>>, complete: Boolean,
    ): GameState? {
        val board = Board.decode(boardText) ?: return null
        val tray = trayText.split(',').map { entry ->
            if (entry == "-") null else {
                val (id, color) = entry.split(':').map { it.toInt() }
                val shape = Shapes.byId(id) ?: return null
                if (color !in 0 until Shapes.COLORS) return null
                Piece(shape, color)
            }
        }
        if (tray.size != GameState.TRAY_SIZE) return null
        return GameState(board, generator).apply {
            restore(
                level = level.toInt(), placed = placed.toInt(),
                levelScore = levelScore.toInt(), total = total.toLong(),
                combo = combo.toInt(), movesSinceClear = movesSinceClear.toInt(), lines = lines.toInt(),
                tray = tray, levelTimeMs = levelTime, length = length,
                bests = records.mapValues { it.value.first },
                fastest = records.mapValues { it.value.second },
                complete = complete,
            )
            start()
        }
    }
}

import Foundation

/**
 * Turns a GameState into one line of text, and back. The same format as the
 * Android app's GameSave:
 *
 * `v4|level|placed|levelScore|total|combo|movesSinceClear|lines|board|tray|levelTimeMs|piecesPerLevel|records|complete`
 * where tray is three `shapeId:color` entries (or `-`) joined by commas, and
 * records is `length:bestScore:fastestMs` entries joined by commas.
 */
enum GameSave {
    private static let version = "v4"

    static func encode(_ game: GameState) -> String {
        let trayText = game.tray.map { p in p.map { "\($0.shape.id):\($0.color)" } ?? "-" }.joined(separator: ",")
        let lengths = Set(game.bestScores.keys).union(game.fastestTimes.keys).sorted()
        let records = lengths.map { "\($0):\(game.bestScores[$0] ?? 0):\(game.fastestTimes[$0] ?? 0)" }.joined(separator: ",")
        let parts: [String] = [
            version,
            "\(game.level)", "\(game.placedInLevel)", "\(game.levelScore)", "\(game.totalScore)",
            "\(game.combo)", "\(game.movesSinceClear)", "\(game.linesInLevel)",
            game.board.encode(),
            trayText,
            "\(game.levelTimeMs)", "\(game.piecesPerLevel)",
            records,
            game.isLevelComplete ? "1" : "0",
        ]
        return parts.joined(separator: "|")
    }

    /** The saved game, or nil if text is missing or damaged (start a new game then). */
    static func decode(_ text: String?, generator: PieceGenerator = PieceGenerator()) -> GameState? {
        guard let text, !text.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
        let p = text.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
        guard p[0] == version, p.count == 14 else { return nil }
        guard let level = Int(p[1]), let placed = Int(p[2]), let levelScore = Int(p[3]),
              let total = Int64(p[4]), let combo = Int(p[5]), let moves = Int(p[6]), let lines = Int(p[7]),
              let board = Board.decode(p[8]), let time = Int64(p[10]), let length = Int(p[11]),
              let records = parseRecords(p[12]) else { return nil }
        var tray: [Piece?] = []
        for entry in p[9].split(separator: ",", omittingEmptySubsequences: false) {
            if entry == "-" { tray.append(nil); continue }
            let bits = entry.split(separator: ":").compactMap { Int($0) }
            guard bits.count == 2, let shape = Shapes.byId(bits[0]),
                  bits[1] >= 0, bits[1] < Shapes.colors else { return nil }
            tray.append(Piece(shape: shape, color: bits[1]))
        }
        guard tray.count == GameState.traySize else { return nil }
        let game = GameState(board: board, generator: generator)
        game.restore(
            level: level, placed: placed, levelScore: levelScore, total: total,
            combo: combo, movesSinceClear: moves, lines: lines, tray: tray,
            levelTimeMs: time, length: length,
            bests: records.mapValues { $0.best }, fastest: records.mapValues { $0.fastest },
            complete: p[13] == "1"
        )
        game.start()
        return game
    }

    private static func parseRecords(_ text: String) -> [Int: (best: Int, fastest: Int64)]? {
        var out: [Int: (best: Int, fastest: Int64)] = [:]
        if text.isEmpty { return out }
        for entry in text.split(separator: ",") {
            let bits = entry.split(separator: ":").map(String.init)
            guard bits.count == 3, let length = Int(bits[0]), let best = Int(bits[1]),
                  let fastest = Int64(bits[2]) else { return nil }
            out[length] = (best, fastest)
        }
        return out
    }
}

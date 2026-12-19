@testable import ZenBlocks

extension Shapes {
    /** The catalogue shape drawn by pattern, e.g. "##/##". */
    static func shape(_ pattern: String) -> Shape {
        let cells = Shapes.cells(of: pattern)
        return Shapes.all.first { $0.cells == cells }!
    }
}

/** Plays the first piece in the tray at its first spot (or a random spot with random). */
@discardableResult
func playOne(_ game: GameState, _ random: Rand? = nil) -> MoveResult? {
    guard let slot = game.tray.indices.first(where: { game.tray[$0] != nil }) else { return nil }
    let spots = game.board.placements(game.tray[slot]!.shape)
    let spot = random.map { $0.pick(spots) } ?? spots[0]
    return game.place(slot, spot.row, spot.col)
}

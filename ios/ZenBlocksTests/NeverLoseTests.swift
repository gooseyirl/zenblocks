import XCTest
@testable import ZenBlocks

/**
 * The game's promise: every piece in the tray always has somewhere to go.
 * Plays many levels with players of different skill (including one that
 * plays as badly as it can) and checks it after every move. The same test as
 * the Android NeverLoseTest.
 */
final class NeverLoseTests: XCTestCase {

    private func assertTrayPlayable(_ game: GameState, _ context: String) {
        let pieces = game.tray.compactMap { $0 }
        XCTAssertFalse(pieces.isEmpty, "tray empty mid-level: \(context)")
        for p in pieces where !game.board.fitsAnywhere(p.shape) {
            XCTFail("\(p.shape) has nowhere to go: \(context)\n\(game.board.encode())")
        }
    }

    /** Picks a move: random, or the one that leaves the board fullest (worst play). */
    private func chooseMove(_ game: GameState, _ random: Rand, worst: Bool) -> (Int, Int, Int) {
        var moves: [(Int, Int, Int)] = []
        for slot in game.tray.indices {
            guard let p = game.tray[slot] else { continue }
            for spot in game.board.placements(p.shape) { moves.append((slot, spot.row, spot.col)) }
        }
        if !worst { return random.pick(moves) }
        var best = moves[0]
        var bestValue = Int.min
        for m in moves {
            let b = game.board.copy()
            b.place(game.tray[m.0]!.shape, color: 0, m.1, m.2)
            let value = b.filledCount * 10 + random.nextInt(10)
            if value > bestValue { bestValue = value; best = m }
        }
        return best
    }

    private func play(seed: UInt64, levels: Int, worst: Bool, lengths: [Int] = [100]) {
        let random = Rand(seed: seed)
        let game = GameState.newGame(random: Rand(seed: seed * 31 + 7), length: lengths[0])
        for lvl in 0..<levels {
            var moves = 0
            while !game.isLevelComplete {
                assertTrayPlayable(game, "seed \(seed) level \(lvl + 1) move \(moves)")
                let (slot, r, c) = chooseMove(game, random, worst: worst)
                XCTAssertNotNil(game.place(slot, r, c))
                moves += 1
            }
            XCTAssertGreaterThanOrEqual(moves, game.piecesPerLevel)
            game.startNextLevel(lengths[(lvl + 1) % lengths.count])
        }
        XCTAssertEqual(levels + 1, game.level)
    }

    func testRandomPlayerNeverGetsStuck() {
        for seed in UInt64(1)...20 { play(seed: seed, levels: 3, worst: false) }
    }

    func testWorstPossiblePlayerNeverGetsStuck() {
        for seed in UInt64(1)...8 { play(seed: seed, levels: 2, worst: true) }
    }

    func testShortAndLongLevelsNeverGetStuck() {
        for seed in UInt64(1)...10 { play(seed: seed, levels: 6, worst: seed % 2 == 0, lengths: [50, 200, 100]) }
    }
}

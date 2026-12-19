import XCTest
@testable import ZenBlocks

final class BigClearTests: XCTestCase {

    private func bestLines(_ board: Board, _ shape: Shape) -> Int {
        board.placements(shape).map { spot -> Int in
            let done = board.linesCompletedBy(shape, spot.row, spot.col)
            return done.rows.count + done.cols.count
        }.max() ?? 0
    }

    func testABoardSetUpForThreeLinesAlwaysGetsThePiece() {
        // Rows 5, 6 and 7 are full except for column 0.
        let board = Board()
        for r in 5...7 { for c in 1..<Board.defaultSize { board.place(Shapes.single, color: 0, r, c) } }
        let generator = PieceGenerator(random: Rand(seed: 3))
        for _ in 0..<100 {
            let set = generator.nextSet(board)
            XCTAssertTrue(set.contains { bestLines(board, $0.shape) >= PieceGenerator.bigClear })
        }
    }

    func testAnyPossibleClearIsAlwaysOffered() {
        // Row 7 is full except for column 0.
        let board = Board()
        for c in 1..<Board.defaultSize { board.place(Shapes.single, color: 0, 7, c) }
        let generator = PieceGenerator(random: Rand(seed: 8))
        for _ in 0..<100 {
            let set = generator.nextSet(board)
            XCTAssertTrue(set.contains { bestLines(board, $0.shape) >= 1 })
        }
    }

    func testAPlayerWhoBuildsUpGetsMultiLineClears() {
        // A simple player: takes the biggest clear on offer, otherwise a random move.
        var counts = Array(repeating: 0, count: 9)
        for seed in UInt64(1)...10 {
            let random = Rand(seed: seed)
            let game = GameState.newGame(random: Rand(seed: seed * 13 + 5))
            while !game.isLevelComplete {
                var bestMove: (Int, Int, Int)?
                var best = 0
                for slot in game.tray.indices {
                    guard let piece = game.tray[slot] else { continue }
                    for spot in game.board.placements(piece.shape) {
                        let done = game.board.linesCompletedBy(piece.shape, spot.row, spot.col)
                        if done.rows.count + done.cols.count > best {
                            best = done.rows.count + done.cols.count
                            bestMove = (slot, spot.row, spot.col)
                        }
                    }
                }
                if let m = bestMove {
                    game.place(m.0, m.1, m.2)
                } else {
                    playOne(game, random)
                }
                counts[min(best, 8)] += 1
            }
        }
        XCTAssertGreaterThan(counts[2...].reduce(0, +), 0)
    }
}

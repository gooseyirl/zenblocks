import XCTest
@testable import ZenBlocks

final class GameStateTests: XCTestCase {

    func testScoring() {
        XCTAssertEqual(4, GameState.scoreFor(blocks: 4, lines: 0, combo: 0, boardCleared: false))
        XCTAssertEqual(4 + 10, GameState.scoreFor(blocks: 4, lines: 1, combo: 1, boardCleared: false))
        XCTAssertEqual(4 + 40 * 2, GameState.scoreFor(blocks: 4, lines: 2, combo: 2, boardCleared: false))
        XCTAssertEqual(4 + 10 + 300, GameState.scoreFor(blocks: 4, lines: 1, combo: 1, boardCleared: true))
    }

    func testLevelIsOneHundredPiecesThenFreshBoard() {
        let random = Rand(seed: 3)
        let game = GameState.newGame(random: Rand(seed: 4))
        var last: MoveResult?
        while !game.isLevelComplete {
            let result = playOne(game, random)!
            XCTAssertEqual(game.placedInLevel >= 100 && result.placement.lines > 0, result.levelComplete)
            if game.placedInLevel >= 100 && !game.isLevelComplete { XCTAssertTrue(game.isFinishing) }
            last = result
        }
        XCTAssertGreaterThanOrEqual(game.placedInLevel, 100)
        // A level always ends on a clear.
        XCTAssertGreaterThan(last!.placement.lines, 0)
        XCTAssertFalse(game.isFinishing)
        XCTAssertNil(game.place(0, 0, 0), "no moves once the level is done")
        let score = game.levelScore
        XCTAssertGreaterThanOrEqual(score, 100)
        XCTAssertEqual(score, game.bestLevelScore)

        game.startNextLevel()
        XCTAssertEqual(2, game.level)
        XCTAssertEqual(0, game.placedInLevel)
        XCTAssertEqual(0, game.levelScore)
        XCTAssertTrue(game.board.isClear)
        XCTAssertEqual(3, game.tray.compactMap { $0 }.count)
    }

    func testSaveAndRestore() {
        let game = GameState.newGame(random: Rand(seed: 9))
        for _ in 0..<10 { playOne(game) }
        let text = GameSave.encode(game)
        let restored = GameSave.decode(text)
        XCTAssertNotNil(restored)
        XCTAssertEqual(text, GameSave.encode(restored!))
        XCTAssertEqual(10, restored!.placedInLevel)

        XCTAssertNil(GameSave.decode(nil))
        XCTAssertNil(GameSave.decode("v1|garbage"))
        XCTAssertNil(GameSave.decode(text.replacingOccurrences(of: "v4|", with: "v0|")))
    }

    func testReadsAnAndroidSave() {
        // A save string as the Android app writes it: same format on both platforms.
        let board = String(repeating: ".", count: 56) + "1234567."
        let text = "v4|3|12|140|900|1|0|4|\(board)|0:2,-,9:5|61000|50|50:300:120000,100:800:0|0"
        let game = GameSave.decode(text)
        XCTAssertNotNil(game)
        XCTAssertEqual(3, game!.level)
        XCTAssertEqual(50, game!.piecesPerLevel)
        XCTAssertEqual(300, game!.bestLevelScore)
        XCTAssertEqual(120_000, game!.fastestLevelMs)
        XCTAssertEqual(6, game!.board.colorAt(7, 6))
        XCTAssertNil(game!.tray[1])
        XCTAssertEqual(text, GameSave.encode(game!))
    }

    func testLevelTimerCountsUntilCompleteAndTracksFastest() {
        let game = GameState.newGame(random: Rand(seed: 5))
        game.addPlayTime(1_000)
        var moves: Int64 = 0
        while !game.isLevelComplete {
            playOne(game)
            moves += 1
            game.addPlayTime(500)
        }
        // The last 500 came after the level was complete, so it isn't counted.
        XCTAssertEqual(1_000 + (moves - 1) * 500, game.levelTimeMs)
        let firstTime = game.levelTimeMs
        XCTAssertEqual(game.levelTimeMs, game.fastestLevelMs)

        let saved = GameSave.decode(GameSave.encode(game))!
        XCTAssertEqual(game.levelTimeMs, saved.levelTimeMs)
        XCTAssertEqual(game.fastestLevelMs, saved.fastestLevelMs)

        game.startNextLevel()
        XCTAssertEqual(0, game.levelTimeMs)
        XCTAssertEqual(firstTime, game.fastestLevelMs)
    }

    private func finishLevel(_ game: GameState, msPerMove: Int64) -> Int64 {
        var moves: Int64 = 0
        while !game.isLevelComplete {
            moves += 1
            game.addPlayTime(msPerMove)
            playOne(game)
        }
        return moves
    }

    func testLevelLengthsAndRecordsPerLength() {
        XCTAssertEqual([50, 100, 200], GameState.levelLengths)
        XCTAssertEqual(100, GameState.newGame(random: Rand(seed: 1), length: 7).piecesPerLevel)

        let game = GameState.newGame(random: Rand(seed: 6), length: 50)
        XCTAssertEqual(50, game.piecesPerLevel)
        let shortMoves = finishLevel(game, msPerMove: 100)
        XCTAssertGreaterThanOrEqual(game.placedInLevel, 50)
        XCTAssertEqual(shortMoves * 100, game.fastestLevelMs)
        let shortBest = game.bestLevelScore

        game.startNextLevel(200)
        XCTAssertEqual(200, game.piecesPerLevel)
        XCTAssertEqual(0, game.fastestLevelMs, "no record yet at this length")
        XCTAssertEqual(0, game.bestLevelScore)
        let longMoves = finishLevel(game, msPerMove: 100)
        XCTAssertEqual(longMoves * 100, game.fastestLevelMs)

        let restored = GameSave.decode(GameSave.encode(game))!
        XCTAssertEqual(200, restored.piecesPerLevel)
        XCTAssertTrue(restored.isLevelComplete)
        restored.startNextLevel(50)
        XCTAssertEqual(shortMoves * 100, restored.fastestLevelMs)
        XCTAssertEqual(shortBest, restored.bestLevelScore)

        restored.restartLevel(100)
        XCTAssertEqual(100, restored.piecesPerLevel)
        XCTAssertEqual(0, restored.placedInLevel)
    }
}

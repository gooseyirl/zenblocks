import Foundation

/** The result of a move, for the view's animations, sounds and the HUD. */
struct MoveResult {
    let slot: Int
    let piece: Piece
    let placement: Placement
    let points: Int
    /** How many moves in a row have cleared a line, counting this one (0 if none). */
    let combo: Int
    /** True when the board was left completely empty by this move's clear. */
    let boardCleared: Bool
    /** True when this move used up the tray and three new pieces were dealt. */
    let newSet: Bool
    /** Tray slots whose piece was swapped because it no longer fit. */
    let replacedSlots: [Int]
    let levelComplete: Bool
}

/**
 * A whole game: the board, the tray of three pieces, the level and score.
 * A level is piecesPerLevel pieces placed (short, medium or long; see
 * levelLengths), then ends on the next move that clears a line. There is
 * no game over. A port of the Android GameState.
 */
final class GameState {
    /** Short, medium and long levels, in pieces. */
    static let levelLengths = [50, 100, 200]
    static let defaultLevelLength = 100
    static let traySize = 3
    /** A combo survives this many moves without a clear. */
    static let comboGraceMoves = 2
    static let boardClearBonus = 300

    static func validLength(_ length: Int) -> Int {
        levelLengths.contains(length) ? length : defaultLevelLength
    }

    let board: Board
    private let generator: PieceGenerator
    private(set) var tray: [Piece?] = Array(repeating: nil, count: GameState.traySize)

    private(set) var level = 1
    private(set) var placedInLevel = 0
    private(set) var levelScore = 0
    private(set) var totalScore: Int64 = 0
    private(set) var combo = 0
    private(set) var movesSinceClear = 0
    private(set) var linesInLevel = 0

    /** Time spent playing this level, counted only while the game is on screen. */
    private(set) var levelTimeMs: Int64 = 0

    /** How many pieces this level takes. Changes only when a level starts. */
    fileprivate(set) var piecesPerLevel = GameState.defaultLevelLength

    /** Best level score and fastest level time, kept separately for each level length. */
    private(set) var bestScores: [Int: Int] = [:]
    private(set) var fastestTimes: [Int: Int64] = [:]

    /** Best score for a level of the current length. */
    var bestLevelScore: Int { bestScores[piecesPerLevel] ?? 0 }

    /** Quickest completed level of the current length, or 0 if none yet. */
    var fastestLevelMs: Int64 { fastestTimes[piecesPerLevel] ?? 0 }

    /** Set once piecesPerLevel pieces are down and a move then clears a line. */
    private(set) var isLevelComplete = false

    /** All the level's pieces are placed; the level ends with the next clear. */
    var isFinishing: Bool { !isLevelComplete && placedInLevel >= piecesPerLevel }

    init(board: Board = Board(), generator: PieceGenerator = PieceGenerator()) {
        self.board = board
        self.generator = generator
    }

    static func newGame(random: Rand = Rand(), length: Int = defaultLevelLength) -> GameState {
        let game = GameState(board: Board(), generator: PieceGenerator(random: random))
        game.piecesPerLevel = validLength(length)
        game.start()
        return game
    }

    /** Deals the first tray if it is empty (a new game). */
    func start() {
        if tray.allSatisfy({ $0 == nil }) && !isLevelComplete { deal() }
        ensurePlayable()
    }

    /** Adds playing time to the current level. Ignored once the level is complete. */
    func addPlayTime(_ ms: Int64) {
        if ms > 0 && !isLevelComplete { levelTimeMs += ms }
    }

    func canPlace(_ slot: Int, _ row: Int, _ col: Int) -> Bool {
        guard tray.indices.contains(slot), let piece = tray[slot] else { return false }
        return !isLevelComplete && board.canPlace(piece.shape, row, col)
    }

    /** Places the piece in slot at row, col. Returns nil if it doesn't fit there. */
    @discardableResult
    func place(_ slot: Int, _ row: Int, _ col: Int) -> MoveResult? {
        guard canPlace(slot, row, col), let piece = tray[slot] else { return nil }
        let placement = board.place(piece.shape, color: piece.color, row, col)
        tray[slot] = nil
        placedInLevel += 1

        let lines = placement.lines
        if lines > 0 {
            combo = movesSinceClear <= Self.comboGraceMoves ? combo + 1 : 1
            movesSinceClear = 0
            linesInLevel += lines
        } else {
            movesSinceClear += 1
            if movesSinceClear > Self.comboGraceMoves { combo = 0 }
        }
        let boardCleared = lines > 0 && board.isClear
        let points = Self.scoreFor(blocks: piece.shape.size, lines: lines, combo: combo, boardCleared: boardCleared)
        levelScore += points
        totalScore += Int64(points)

        if placedInLevel >= piecesPerLevel && lines > 0 { isLevelComplete = true }
        let complete = isLevelComplete
        var newSet = false
        var replaced: [Int] = []
        if complete {
            bestScores[piecesPerLevel] = max(bestLevelScore, levelScore)
            if fastestLevelMs == 0 || (levelTimeMs >= 1 && levelTimeMs < fastestLevelMs) {
                fastestTimes[piecesPerLevel] = levelTimeMs
            }
        } else {
            if tray.allSatisfy({ $0 == nil }) {
                deal()
                newSet = true
            }
            replaced = ensurePlayable()
        }
        return MoveResult(
            slot: slot, piece: piece, placement: placement, points: points,
            combo: lines > 0 ? combo : 0, boardCleared: boardCleared,
            newSet: newSet, replacedSlots: replaced, levelComplete: complete
        )
    }

    /** Moves on after a completed level: fresh board, fresh pieces, length pieces long. */
    func startNextLevel(_ length: Int? = nil) {
        level += 1
        resetLevel(length ?? piecesPerLevel)
    }

    /** Starts the current level over from an empty board. Its score so far is dropped. */
    func restartLevel(_ length: Int? = nil) {
        totalScore = max(0, totalScore - Int64(levelScore))
        resetLevel(length ?? piecesPerLevel)
    }

    private func resetLevel(_ length: Int) {
        piecesPerLevel = Self.validLength(length)
        placedInLevel = 0
        isLevelComplete = false
        levelScore = 0
        linesInLevel = 0
        levelTimeMs = 0
        combo = 0
        movesSinceClear = 0
        board.clear()
        tray = Array(repeating: nil, count: Self.traySize)
        deal()
    }

    private func deal() {
        for (i, p) in generator.nextSet(board, count: Self.traySize).enumerated() { tray[i] = p }
    }

    /** Swaps any tray piece that has nowhere to go. Returns the swapped slots. */
    @discardableResult
    private func ensurePlayable() -> [Int] {
        if !board.hasEmptySquare { board.clear() } // can't happen: a full board has cleared
        var swapped: [Int] = []
        for i in tray.indices {
            guard let piece = tray[i] else { continue }
            if !board.fitsAnywhere(piece.shape) {
                tray[i] = generator.replacementFor(board, old: piece)
                swapped.append(i)
            }
        }
        return swapped
    }

    func restore(
        level: Int, placed: Int, levelScore: Int, total: Int64,
        combo: Int, movesSinceClear: Int, lines: Int, tray: [Piece?],
        levelTimeMs: Int64, length: Int,
        bests: [Int: Int], fastest: [Int: Int64], complete: Bool
    ) {
        piecesPerLevel = Self.validLength(length)
        self.levelTimeMs = max(0, levelTimeMs)
        bestScores = bests.filter { $0.value > 0 }
        fastestTimes = fastest.filter { $0.value > 0 }
        self.level = max(1, level)
        placedInLevel = max(0, placed)
        isLevelComplete = complete && placedInLevel >= piecesPerLevel
        self.levelScore = max(0, levelScore)
        totalScore = max(0, total)
        self.combo = max(0, combo)
        self.movesSinceClear = max(0, movesSinceClear)
        linesInLevel = max(0, lines)
        for i in self.tray.indices { self.tray[i] = i < tray.count ? tray[i] : nil }
    }

    /**
     * One point per block placed. Clearing n lines at once scores 10·n²
     * (10, 40, 90...), multiplied by the combo count. Emptying the whole
     * board adds boardClearBonus.
     */
    static func scoreFor(blocks: Int, lines: Int, combo: Int, boardCleared: Bool) -> Int {
        var points = blocks
        if lines > 0 { points += 10 * lines * lines * max(1, combo) }
        if boardCleared { points += boardClearBonus }
        return points
    }
}

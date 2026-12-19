import Foundation

/**
 * Picks the pieces the player is offered. This is where "you can't lose" is
 * kept:
 *
 * 1. A new set of three is only chosen from shapes that fit the board, and
 *    the generator prefers sets that can all be placed one after another.
 * 2. After every move, GameState asks replacementFor to swap out any piece
 *    still in the tray that no longer fits anywhere.
 *
 * It also rewards building up: shapes that would clear several lines at once
 * are picked more often, and whenever a clear is possible, a new set always
 * includes a shape that makes the biggest clear on offer.
 *
 * A board always has an empty square (a full board would be all full rows,
 * which clear), and the 1x1 block fits any empty square, so there is always
 * a shape to offer. A port of the Android PieceGenerator.
 */
final class PieceGenerator {
    static let setAttempts = 25
    static let searchBudget = 3_000

    /** Lines cleared at once that count as a big clear, always offered when possible. */
    static let bigClear = 3

    private let random: Rand

    init(random: Rand = Rand()) {
        self.random = random
    }

    /**
     * New pieces for board. Whenever some shape could clear a line, the set
     * includes one that clears as many lines at once as any shape can, so a
     * gap the player has set up always gets a piece that fills it.
     */
    func nextSet(_ board: Board, count: Int = 3) -> [Piece] {
        let candidates = self.candidates(board)
        let weighted = candidates.map { ($0.shape, $0.weight) }
        let big = candidates.filter { $0.bestLines >= 1 }
        var bigPick: Shape?
        if let most = big.map(\.bestLines).max() {
            bigPick = pick(big.filter { $0.bestLines == most }.map { ($0.shape, $0.weight) })
        }
        var best: [Shape]?
        for _ in 0..<Self.setAttempts {
            var shapes = (0..<count).map { _ in pick(weighted) }
            if let bigPick { shapes[random.nextInt(count)] = bigPick }
            if best == nil { best = shapes }
            var budget = Self.searchBudget
            if Self.canPlaceAll(board, shapes, budget: &budget) {
                return withColors(shapes)
            }
        }
        // No set found that's sure to fit together. Each piece still fits on
        // its own, and GameState replaces any that stop fitting.
        return withColors(best ?? Array(repeating: Shapes.single, count: count))
    }

    /** A piece that fits on board, unlike the old one it replaces. */
    func replacementFor(_ board: Board, old: Piece) -> Piece {
        let shape = pick(candidates(board).map { ($0.shape, $0.weight) })
        return Piece(shape: shape, color: old.color)
    }

    private func withColors(_ shapes: [Shape]) -> [Piece] {
        let colors = random.shuffled(Array(0..<Shapes.colors))
        return shapes.enumerated().map { i, s in Piece(shape: s, color: colors[i % colors.count]) }
    }

    /** A shape that fits, how many lines its best spot clears, and its pick weight. */
    private struct Candidate {
        let shape: Shape
        let bestLines: Int
        let weight: Int
    }

    /**
     * Shapes that fit, weighted towards bigger clears: a shape that can clear
     * two lines at once counts 3 times, three or more 8 times. A single-line
     * clear gets no boost, so the game leans towards building up rows and
     * clearing them together rather than one at a time.
     */
    private func candidates(_ board: Board) -> [Candidate] {
        var out: [Candidate] = []
        for shape in Shapes.all {
            let spots = board.placements(shape)
            if spots.isEmpty { continue }
            var lines = 0
            for spot in spots {
                let done = board.linesCompletedBy(shape, spot.row, spot.col)
                lines = max(lines, done.rows.count + done.cols.count)
            }
            let boost = lines >= Self.bigClear ? 8 : (lines == 2 ? 3 : 1)
            out.append(Candidate(shape: shape, bestLines: lines, weight: shape.weight * boost))
        }
        if out.isEmpty { out.append(Candidate(shape: Shapes.single, bestLines: 0, weight: 1)) }
        return out
    }

    private func pick(_ candidates: [(Shape, Int)]) -> Shape {
        var roll = random.nextInt(candidates.reduce(0) { $0 + $1.1 })
        for (shape, weight) in candidates {
            roll -= weight
            if roll < 0 { return shape }
        }
        return candidates[candidates.count - 1].0
    }

    /**
     * True if shapes can all be placed on board in some order, with clears
     * happening in between. Gives up (false) once budget runs out.
     */
    static func canPlaceAll(_ board: Board, _ shapes: [Shape], budget: inout Int) -> Bool {
        if shapes.isEmpty { return true }
        for i in shapes.indices {
            if shapes[0..<i].contains(where: { $0.id == shapes[i].id }) { continue }
            let shape = shapes[i]
            var rest = shapes
            rest.remove(at: i)
            for spot in board.placements(shape) {
                budget -= 1
                if budget < 0 { return false }
                let next = board.copy()
                next.place(shape, color: 0, spot.row, spot.col)
                if canPlaceAll(next, rest, budget: &budget) { return true }
            }
        }
        return false
    }
}

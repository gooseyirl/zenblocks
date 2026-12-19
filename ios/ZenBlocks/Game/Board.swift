import Foundation

/** What happened when a piece was put down. */
struct Placement {
    /** The squares the piece filled. */
    let placed: [Cell]
    let clearedRows: [Int]
    let clearedCols: [Int]
    /** Every square that was cleared, with the colour it had (palette index). */
    let clearedCells: [(cell: Cell, color: Int)]

    var lines: Int { clearedRows.count + clearedCols.count }
}

/**
 * The square grid. Each square holds 0 when empty, or a palette index + 1.
 * Full rows and columns are cleared together as soon as a piece is placed.
 */
final class Board {
    static let defaultSize = 8

    let size: Int
    private var cells: [Int]

    init(size: Int = Board.defaultSize) {
        self.size = size
        cells = Array(repeating: 0, count: size * size)
    }

    subscript(row: Int, col: Int) -> Int { cells[row * size + col] }

    func isEmpty(_ row: Int, _ col: Int) -> Bool { cells[row * size + col] == 0 }

    /** Palette index of the block at row, col, or -1 if empty. */
    func colorAt(_ row: Int, _ col: Int) -> Int { cells[row * size + col] - 1 }

    var filledCount: Int { cells.reduce(0) { $0 + ($1 != 0 ? 1 : 0) } }
    var isClear: Bool { cells.allSatisfy { $0 == 0 } }
    var hasEmptySquare: Bool { cells.contains(0) }

    func canPlace(_ shape: Shape, _ row: Int, _ col: Int) -> Bool {
        if row < 0 || col < 0 || row + shape.height > size || col + shape.width > size { return false }
        for c in shape.cells where cells[(row + c.row) * size + col + c.col] != 0 { return false }
        return true
    }

    /** Every top-left square where shape can go. */
    func placements(_ shape: Shape) -> [Cell] {
        var out: [Cell] = []
        if shape.height > size || shape.width > size { return out }
        for r in 0...(size - shape.height) {
            for c in 0...(size - shape.width) where canPlace(shape, r, c) {
                out.append(Cell(row: r, col: c))
            }
        }
        return out
    }

    func fitsAnywhere(_ shape: Shape) -> Bool {
        if shape.height > size || shape.width > size { return false }
        for r in 0...(size - shape.height) {
            for c in 0...(size - shape.width) where canPlace(shape, r, c) {
                return true
            }
        }
        return false
    }

    /**
     * Rows and columns that would be full if shape went at row, col.
     * Doesn't change the board. Used for the drag preview and the generator.
     */
    func linesCompletedBy(_ shape: Shape, _ row: Int, _ col: Int) -> (rows: [Int], cols: [Int]) {
        var covered = Set<Int>()
        for c in shape.cells { covered.insert((row + c.row) * size + col + c.col) }
        var touchedRows: [Int] = []
        var touchedCols: [Int] = []
        for c in shape.cells {
            if !touchedRows.contains(row + c.row) { touchedRows.append(row + c.row) }
            if !touchedCols.contains(col + c.col) { touchedCols.append(col + c.col) }
        }
        var rows: [Int] = []
        var cols: [Int] = []
        for r in touchedRows {
            var full = true
            for c in 0..<size {
                let i = r * size + c
                if cells[i] == 0 && !covered.contains(i) { full = false; break }
            }
            if full { rows.append(r) }
        }
        for c in touchedCols {
            var full = true
            for r in 0..<size {
                let i = r * size + c
                if cells[i] == 0 && !covered.contains(i) { full = false; break }
            }
            if full { cols.append(c) }
        }
        return (rows, cols)
    }

    /** Puts shape down and clears any full rows and columns. Check canPlace first. */
    @discardableResult
    func place(_ shape: Shape, color: Int, _ row: Int, _ col: Int) -> Placement {
        precondition(canPlace(shape, row, col), "\(shape) doesn't fit at \(row),\(col)")
        let placed = shape.cells.map { Cell(row: row + $0.row, col: col + $0.col) }
        for p in placed { cells[p.row * size + p.col] = color + 1 }

        let fullRows = (0..<size).filter { r in (0..<size).allSatisfy { c in cells[r * size + c] != 0 } }
        let fullCols = (0..<size).filter { c in (0..<size).allSatisfy { r in cells[r * size + c] != 0 } }
        var order: [Int] = []
        var seen = Set<Int>()
        for r in fullRows {
            for c in 0..<size where seen.insert(r * size + c).inserted { order.append(r * size + c) }
        }
        for c in fullCols {
            for r in 0..<size where seen.insert(r * size + c).inserted { order.append(r * size + c) }
        }
        let cleared = order.map { (cell: Cell(row: $0 / size, col: $0 % size), color: cells[$0] - 1) }
        for i in order { cells[i] = 0 }
        return Placement(placed: placed, clearedRows: fullRows, clearedCols: fullCols, clearedCells: cleared)
    }

    func clear() {
        for i in cells.indices { cells[i] = 0 }
    }

    func copy() -> Board {
        let b = Board(size: size)
        b.cells = cells
        return b
    }

    /** One character per square, row by row: '.' for empty, else '1'..'9'. Same as Android. */
    func encode() -> String {
        String(cells.map { $0 == 0 ? "." : Character(String($0)) })
    }

    static func decode(_ text: String, size: Int = Board.defaultSize) -> Board? {
        let chars = Array(text)
        if chars.count != size * size { return nil }
        let board = Board(size: size)
        for (i, ch) in chars.enumerated() {
            if ch == "." {
                board.cells[i] = 0
            } else if let v = ch.wholeNumberValue, v >= 1, v <= Shapes.colors, ch.isASCII {
                board.cells[i] = v
            } else {
                return nil
            }
        }
        return board
    }
}

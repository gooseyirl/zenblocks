import Foundation

/** One square of a shape or board, by row and column. */
struct Cell: Hashable {
    let row: Int
    let col: Int
}

/**
 * A piece's outline. [id] is its index in [Shapes.all] and is what the save
 * stores. [weight] is how often the generator picks it, relative to others.
 */
final class Shape: CustomStringConvertible {
    let id: Int
    let cells: [Cell]
    let weight: Int
    let width: Int
    let height: Int

    init(id: Int, cells: [Cell], weight: Int) {
        self.id = id
        self.cells = cells
        self.weight = weight
        width = (cells.map(\.col).max() ?? 0) + 1
        height = (cells.map(\.row).max() ?? 0) + 1
    }

    var size: Int { cells.count }

    var description: String { "Shape(\(id), \(width)x\(height), \(size) cells)" }
}

/** A shape in the tray, with the colour it is drawn in (an index into the palette). */
struct Piece {
    let shape: Shape
    let color: Int
}

/** The piece catalogue. Ids are saved, so only ever append to it. Same list as Android. */
enum Shapes {
    /** Number of block colours. The palette has this many entries. */
    static let colors = 7

    private static let patterns: [(String, Int)] = [
        // Lines
        ("#", 2),
        ("##", 3), ("#/#", 3),
        ("###", 3), ("#/#/#", 3),
        ("####", 2), ("#/#/#/#", 2),
        ("#####", 1), ("#/#/#/#/#", 1),
        // Squares and rectangles
        ("##/##", 4),
        ("###/###/###", 1),
        ("###/###", 2), ("##/##/##", 2),
        // Small corners
        ("##/#.", 3), ("##/.#", 3), ("#./##", 3), (".#/##", 3),
        // L shapes
        ("#./#./##", 2), (".#/.#/##", 2), ("##/#./#.", 2), ("##/.#/.#", 2),
        ("###/#..", 2), ("###/..#", 2), ("#../###", 2), ("..#/###", 2),
        // T shapes
        ("###/.#.", 2), (".#./###", 2), ("#./##/#.", 2), (".#/##/.#", 2),
        // S and Z
        (".##/##.", 2), ("##./.##", 2), ("#./##/.#", 2), (".#/##/#.", 2),
        // Big corners
        ("###/#../#..", 1), ("###/..#/..#", 1), ("#../#../###", 1), ("..#/..#/###", 1),
    ]

    static let all: [Shape] = patterns.enumerated().map { id, entry in
        Shape(id: id, cells: cells(of: entry.0), weight: entry.1)
    }

    /** The squares of a pattern like "##/#.": rows split by '/', '#' filled. */
    static func cells(of pattern: String) -> [Cell] {
        var out: [Cell] = []
        for (row, line) in pattern.split(separator: "/").enumerated() {
            for (col, ch) in line.enumerated() where ch == "#" {
                out.append(Cell(row: row, col: col))
            }
        }
        return out
    }

    /** The 1x1 block. It fits on any board with an empty square. */
    static var single: Shape { all[0] }

    static func byId(_ id: Int) -> Shape? {
        all.indices.contains(id) ? all[id] : nil
    }
}

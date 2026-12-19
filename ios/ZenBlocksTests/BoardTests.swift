import XCTest
@testable import ZenBlocks

final class BoardTests: XCTestCase {

    func testPlacingFillsSquaresAndRejectsOverlaps() {
        let board = Board()
        let square = Shapes.shape("##/##")
        board.place(square, color: 2, 0, 0)
        XCTAssertEqual(4, board.filledCount)
        XCTAssertEqual(2, board.colorAt(1, 1))
        XCTAssertFalse(board.canPlace(square, 1, 1))
        XCTAssertFalse(board.canPlace(square, 7, 7)) // off the edge
        XCTAssertTrue(board.canPlace(square, 2, 2))
    }

    func testFullRowAndColumnClearTogether() {
        let board = Board()
        for r in 0...6 { board.place(Shapes.single, color: 1, r, 0) }
        for c in 1...7 { board.place(Shapes.single, color: 2, 7, c) }
        XCTAssertEqual(14, board.filledCount)
        let placement = board.place(Shapes.single, color: 3, 7, 0)
        XCTAssertEqual([7], placement.clearedRows)
        XCTAssertEqual([0], placement.clearedCols)
        XCTAssertEqual(15, placement.clearedCells.count) // the corner counts once
        XCTAssertTrue(board.isClear)
    }

    func testPreviewMatchesActualClear() {
        let board = Board()
        let line4 = Shapes.shape("####")
        board.place(line4, color: 0, 5, 0)
        let done = board.linesCompletedBy(line4, 5, 4)
        XCTAssertEqual([5], done.rows)
        XCTAssertTrue(done.cols.isEmpty)
        let placement = board.place(line4, color: 3, 5, 4)
        XCTAssertEqual([5], placement.clearedRows)
        XCTAssertEqual(8, placement.clearedCells.count)
        XCTAssertTrue(board.isClear)
    }

    func testEncodeDecodeRoundTrip() {
        let board = Board()
        board.place(Shapes.shape("###/#.."), color: 4, 2, 3)
        let copy = Board.decode(board.encode())
        XCTAssertNotNil(copy)
        XCTAssertEqual(board.encode(), copy!.encode())
        XCTAssertNil(Board.decode("nonsense"))
    }

    func testCatalogueMatchesAndroid() {
        // Ids are saved, and saves move between versions: the catalogue must not change.
        XCTAssertEqual(37, Shapes.all.count)
        XCTAssertEqual(1, Shapes.single.size)
        XCTAssertEqual(9, Shapes.byId(10)?.size)
        XCTAssertNil(Shapes.byId(37))
    }
}

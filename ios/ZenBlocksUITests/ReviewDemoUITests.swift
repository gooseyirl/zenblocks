import XCTest

/**
 * The App Review demo video (Guideline 2.1), recorded by
 * `.github/scripts/record_ios_review_demo.sh`. Only the ReviewDemo scheme
 * runs it.
 *
 * Starts on the Home Screen and taps the app icon, so the video shows the
 * launch. The script's hook saves an empty board with a known tray (5-wide
 * line, 3-wide line, 2x2 square), so two drags clear the bottom row. Then
 * Settings. Keep it between 20 and 35 seconds.
 */
final class ReviewDemoUITests: XCTestCase {
    private let app = XCUIApplication()

    func testReviewDemo() throws {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        XCUIDevice.shared.press(.home)
        // The script starts recording when this file appears.
        if let ready = ProcessInfo.processInfo.environment["DEMO_READY_FILE"] {
            FileManager.default.createFile(atPath: ready, contents: nil)
        }
        pause(1.5)

        // Launch from the Home Screen.
        let icon = springboard.icons["Zen Blocks"]
        for _ in 0..<5 where !icon.isHittable { springboard.swipeLeft() }
        icon.tap()

        // The welcome screen drifts in.
        let begin = app.buttons["Begin"]
        XCTAssert(begin.waitForExistence(timeout: 15))
        pause(3.0)
        begin.tap()
        pause(1.5)

        // Two lines fill the bottom row and clear it, then the square.
        drag(slot: 0, width: 5, height: 1, row: 7, col: 0)
        pause(0.8)
        drag(slot: 1, width: 3, height: 1, row: 7, col: 5)
        pause(2.0)
        drag(slot: 2, width: 2, height: 2, row: 3, col: 3)
        pause(1.5)

        // Settings.
        app.buttons.matching(identifier: "Settings").allElementsBoundByIndex.first { $0.isHittable }?.tap()
        pause(2.0)
        app.swipeUp()
        pause(2.5)
    }

    /** Drags the piece in a tray slot so its top-left square lands on row, col. */
    private func drag(slot: Int, width: Int, height: Int, row: Int, col: Int) {
        let board = app.otherElements["Game board. Drag pieces from the tray onto the grid."]
        XCTAssert(board.waitForExistence(timeout: 5))
        // GameView's Debug value: board left, top, square size, then the slot centres.
        let v = (board.value as? String ?? "").split(separator: ",").compactMap { Double($0) }
        XCTAssertEqual(v.count, 9, "board value \(String(describing: board.value))")
        let (left, top, cell) = (v[0], v[1], v[2])
        let origin = app.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: board.frame.minX, dy: board.frame.minY))
        let from = origin.withOffset(CGVector(dx: v[3 + slot * 2], dy: v[4 + slot * 2]))
        // The piece floats 1.1 squares above the finger (GameView.dragPieceOrigin).
        let to = origin.withOffset(CGVector(
            dx: left + (Double(col) + Double(width) / 2) * cell,
            dy: top + (Double(row) + Double(height) + 1.1) * cell))
        from.press(forDuration: 0.15, thenDragTo: to, withVelocity: 700, thenHoldForDuration: 0.25)
    }

    private func pause(_ s: TimeInterval) { Thread.sleep(forTimeInterval: s) }
}

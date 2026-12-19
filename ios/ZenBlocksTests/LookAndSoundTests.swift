import XCTest
@testable import ZenBlocks

final class LookAndSoundTests: XCTestCase {

    func testTheTuneWandersGentlyWithinItsRange() {
        let melody = Melody(random: Rand(seed: 3))
        var last = 0
        for _ in 0..<2000 {
            let before = melody.degree
            let note = melody.next()
            XCTAssertNotEqual(last, note, "a note repeated")
            XCTAssertTrue((Melody.minDegree...Melody.maxDegree).contains(melody.degree))
            XCTAssertLessThanOrEqual(abs(melody.degree - before), 2, "jumped from \(before) to \(melody.degree)")
            // Playback rates must stay between 0.5x and 2x.
            XCTAssertTrue((-12...12).contains(note) && (-12...12).contains(melody.harmony()) && melody.harmony() != note)
            last = note
        }
    }

    func testScaleNotes() {
        XCTAssertEqual(0, Melody.semitones(0))
        XCTAssertEqual(7, Melody.semitones(3))
        XCTAssertEqual(12, Melody.semitones(5))
        XCTAssertEqual(-3, Melody.semitones(-1))
        XCTAssertEqual(-5, Melody.semitones(-2))
    }

    func testPhaseWrapsAround() {
        XCTAssertEqual(0.1, BackgroundCycle.advance(0.95, by: 0.15), accuracy: 1e-9)
        XCTAssertEqual(0.25, BackgroundCycle.advance(0, by: BackgroundCycle.stepPerLevel), accuracy: 1e-9)
        // 100 lines is one full trip round the colours.
        var p = 0.3
        for _ in 0..<100 { p = BackgroundCycle.advance(p, by: BackgroundCycle.stepPerLine) }
        XCTAssertEqual(0.3, p, accuracy: 1e-6)
    }

    func testColoursBlendSmoothly() {
        let c = BackgroundCycle.colors
        XCTAssertEqual(c[0], BackgroundCycle.colorAt(0))
        XCTAssertEqual(c[1], BackgroundCycle.colorAt(1 / Double(c.count)))
        XCTAssertEqual(c[0], BackgroundCycle.colorAt(1)) // wraps back to the start
        XCTAssertNotEqual(c[0], BackgroundCycle.colorAt(0.1))
        // A single line is only a small step.
        let oneLine = BackgroundCycle.colorAt(BackgroundCycle.stepPerLine)
        for shift: UInt32 in [0, 8, 16] {
            let diff = abs(Int((oneLine >> shift) & 0xFF) - Int((c[0] >> shift) & 0xFF))
            XCTAssertLessThanOrEqual(diff, 2, "one line changed a channel by \(diff)")
        }
    }

    func testScenesChangeEveryFewLevelsAndLoop() {
        XCTAssertEqual(.dawn, ZenScene.forLevels(0))
        XCTAssertEqual(.dawn, ZenScene.forLevels(ZenScene.levelsPerScene - 1))
        XCTAssertEqual(.rain, ZenScene.forLevels(ZenScene.levelsPerScene))
        XCTAssertEqual(.dawn, ZenScene.forLevels(ZenScene.levelsPerScene * ZenScene.allCases.count))
        let s = ZenScene.forest
        XCTAssertEqual(s.colors[0], s.colorAt(0))
        XCTAssertEqual(s.colors[1], s.colorAt(1 / Double(s.colors.count)))
    }

    func testEverySoundIsBundled() {
        var names = ["pickup", "drop_back"]
        for set in SoundFx.SoundSet.allCases {
            for sound in ["place", "clear1", "clear2", "clear3", "board_clear", "level_complete"] {
                names.append("\(set.prefix)_\(sound)")
            }
        }
        for name in names {
            XCTAssertNotNil(Bundle.main.url(forResource: name, withExtension: "m4a"), "\(name).m4a is missing")
        }
    }

    func testTimesAndDurations() {
        XCTAssertEqual("4:32", GameController.formatTime(272_000))
        XCTAssertEqual("1:02:10", GameController.formatTime(3_730_000))
        XCTAssertEqual("Under a minute", GameController.formatDuration(59_000))
        XCTAssertEqual("40 min", GameController.formatDuration(40 * 60_000))
        XCTAssertEqual("2 h 15 min", GameController.formatDuration(135 * 60_000))
    }
}

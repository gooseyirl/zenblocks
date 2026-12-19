import Foundation

/**
 * A slow, wandering tune on a major pentatonic scale, one note per line
 * clear, so a session gradually builds a melody. It moves mostly by one
 * step (sometimes two), never repeats a note straight away, stays within a
 * comfortable range, and drifts home to the root at the end of each
 * phrase-note phrase.
 */
final class Melody {
    static let phrase = 8
    static let minDegree = -2
    static let maxDegree = 4
    /** Small moves, mostly by one step. */
    private static let steps = [1, -1, 1, -1, 1, -1, 2, -2]
    private static let scale = [0, 2, 4, 7, 9]

    private let random: Rand

    /** Position on the scale: 0 is the root, 5 is the root an octave up. */
    private(set) var degree = 0
    private var count = 0

    init(random: Rand = Rand()) {
        self.random = random
    }

    /** The next note, in semitones from the root. */
    func next() -> Int {
        count += 1
        if count % Self.phrase == 0 && degree != 0 && abs(degree) <= 2 {
            degree = 0 // end the phrase at home
        } else {
            var step = Self.steps[random.nextInt(Self.steps.count)]
            // Turn back at the edges of the range.
            if degree + step > Self.maxDegree || degree + step < Self.minDegree { step = -step }
            degree += step
        }
        return Self.semitones(degree)
    }

    /**
     * A soft harmony for the current note: two scale steps above it, or two
     * below near the top of the range so the pitch stays comfortable.
     */
    func harmony() -> Int {
        Self.semitones(degree + 2 <= Self.maxDegree ? degree + 2 : degree - 2)
    }

    static func semitones(_ degree: Int) -> Int {
        let n = scale.count
        let octave = Int((Double(degree) / Double(n)).rounded(.down))
        let index = ((degree % n) + n) % n
        return 12 * octave + scale[index]
    }
}

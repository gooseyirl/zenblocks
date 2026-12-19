import Foundation

/**
 * A small, seedable random number generator (SplitMix64), so tests can replay
 * the same games. The app uses a randomly seeded one.
 */
final class Rand: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    convenience init() {
        self.init(seed: UInt64.random(in: 0...UInt64.max))
    }

    func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    /** A whole number from 0 up to, but not including, [bound]. */
    func nextInt(_ bound: Int) -> Int {
        precondition(bound > 0, "bound must be positive")
        return Int(next() % UInt64(bound))
    }

    /** A number from 0 up to, but not including, 1. */
    func nextDouble() -> Double {
        Double(next() >> 11) / Double(UInt64(1) << 53)
    }

    func pick<T>(_ items: [T]) -> T {
        items[nextInt(items.count)]
    }

    func shuffled<T>(_ items: [T]) -> [T] {
        var out = items
        if out.count > 1 {
            for i in stride(from: out.count - 1, to: 0, by: -1) {
                out.swapAt(i, nextInt(i + 1))
            }
        }
        return out
    }
}

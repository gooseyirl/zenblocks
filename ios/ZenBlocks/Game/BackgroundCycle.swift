import Foundation

/**
 * The calming background colours the game drifts through. The position in
 * the cycle ("phase") runs from 0 to 1 and wraps: each cleared line moves it
 * on stepPerLine, and each new level jumps it on stepPerLevel so the next
 * level looks clearly different. Colours are 0xAARRGGBB, as on Android.
 */
enum BackgroundCycle {
    static let stepPerLine = 0.01
    static let stepPerLevel = 0.25

    /** Top-of-screen colours, in cycle order. All dark enough for the pastel blocks to stand out. */
    static let colors: [UInt32] = [
        0xFF1D_2333, // Dusk
        0xFF13_293B, // Ocean
        0xFF12_302F, // Lagoon
        0xFF1C_2D22, // Moss
        0xFF2E_2820, // Sandstone
        0xFF2A_2135, // Twilight
    ]

    static func advance(_ phase: Double, by: Double) -> Double {
        let p = (phase + by).truncatingRemainder(dividingBy: 1)
        return p < 0 ? p + 1 : p
    }

    /** The colour at phase, blended smoothly between the two nearest colours. */
    static func colorAt(_ phase: Double) -> UInt32 {
        colorAt(phase, in: colors)
    }

    static func colorAt(_ phase: Double, in colors: [UInt32]) -> UInt32 {
        let pos = advance(phase, by: 0) * Double(colors.count)
        let i = min(max(Int(pos), 0), colors.count - 1)
        return blend(colors[i], colors[(i + 1) % colors.count], pos - Double(i))
    }

    static func blend(_ a: UInt32, _ b: UInt32, _ f: Double) -> UInt32 {
        func ch(_ shift: UInt32) -> UInt32 {
            let x = Double((a >> shift) & 0xFF)
            let y = Double((b >> shift) & 0xFF)
            return UInt32(min(max(Int(x + (y - x) * f + 0.5), 0), 255))
        }
        return 0xFF00_0000 | (ch(16) << 16) | (ch(8) << 8) | ch(0)
    }
}

import Foundation

/**
 * The quiet places the game moves through: every levelsPerScene cleared
 * levels the background changes scene. Each scene has a few top-of-screen
 * colours (the background drifts between them as lines clear, like
 * BackgroundCycle) and a gentle ambient effect drawn behind the board.
 */
enum ZenScene: Int, CaseIterable {
    case dawn, rain, forest, snow, night

    enum Ambient {
        case motes, rain, fireflies, snow, stars
    }

    static let levelsPerScene = 3

    var colors: [UInt32] {
        switch self {
        case .dawn: return [0xFF2E_2233, 0xFF38_283A, 0xFF33_262E]
        case .rain: return [0xFF1A_2430, 0xFF1E_2A37, 0xFF18_232E]
        case .forest: return [0xFF14_261F, 0xFF1C_2D22, 0xFF12_302F]
        case .snow: return [0xFF1E_2838, 0xFF25_2E40, 0xFF1B_2534]
        case .night: return [0xFF11_1A2E, 0xFF17_1B33, 0xFF1D_2333]
        }
    }

    var ambient: Ambient {
        switch self {
        case .dawn: return .motes
        case .rain: return .rain
        case .forest: return .fireflies
        case .snow: return .snow
        case .night: return .stars
        }
    }

    /** The colour at phase (0..1, wrapping), blended between this scene's colours. */
    func colorAt(_ phase: Double) -> UInt32 {
        BackgroundCycle.colorAt(phase, in: colors)
    }

    /** The scene for a player who has cleared levelsCleared levels. */
    static func forLevels(_ levelsCleared: Int) -> ZenScene {
        allCases[(max(0, levelsCleared) / levelsPerScene) % allCases.count]
    }
}

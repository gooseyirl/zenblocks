import Foundation

/** Settings, the saved game and the local stats, in UserDefaults. Same keys as the Android app. */
final class Prefs {
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    private func bool(_ key: String, _ fallback: Bool) -> Bool {
        defaults.object(forKey: key) == nil ? fallback : defaults.bool(forKey: key)
    }

    private func int(_ key: String, _ fallback: Int) -> Int {
        defaults.object(forKey: key) == nil ? fallback : defaults.integer(forKey: key)
    }

    private func int64(_ key: String) -> Int64 {
        (defaults.object(forKey: key) as? NSNumber)?.int64Value ?? 0
    }

    var soundOn: Bool {
        get { bool(Keys.sound, true) }
        set { defaults.set(newValue, forKey: Keys.sound) }
    }

    var hapticsOn: Bool {
        get { bool(Keys.haptics, true) }
        set { defaults.set(newValue, forKey: Keys.haptics) }
    }

    /** A slow breath between the end of a level and the level card. On by default. */
    var breathingOn: Bool {
        get { bool(Keys.breathing, true) }
        set { defaults.set(newValue, forKey: Keys.breathing) }
    }

    /** Index into SoundFx.SoundSet. Singing bowls (2) until the player picks one. */
    var soundSet: Int {
        get { int(Keys.soundSet, 2) }
        set { defaults.set(newValue, forKey: Keys.soundSet) }
    }

    /** -1 = changing scenes (default); otherwise a fixed colour from BackgroundCycle.colors. */
    var backgroundStatic: Int {
        get { int(Keys.backgroundStatic, -1) }
        set { defaults.set(newValue, forKey: Keys.backgroundStatic) }
    }

    /** Where the shifting background is in its colour cycle (0..1). */
    var backgroundPhase: Double {
        get { defaults.double(forKey: Keys.backgroundPhase) }
        set { defaults.set(newValue, forKey: Keys.backgroundPhase) }
    }

    /** Pieces per level: 50 (short), 100 (medium, the default) or 200 (long). */
    var levelLength: Int {
        get { GameState.validLength(int(Keys.levelLength, GameState.defaultLevelLength)) }
        set { defaults.set(GameState.validLength(newValue), forKey: Keys.levelLength) }
    }

    // Stats, kept on this device only (shown from Settings).

    var hasStats: Bool { defaults.object(forKey: Keys.statLevels) != nil }

    /** Time spent actively playing, in milliseconds. */
    var statPlayMs: Int64 {
        get { int64(Keys.statPlayMs) }
        set { defaults.set(NSNumber(value: newValue), forKey: Keys.statPlayMs) }
    }

    var statLevels: Int {
        get { defaults.integer(forKey: Keys.statLevels) }
        set { defaults.set(newValue, forKey: Keys.statLevels) }
    }

    var statLines: Int64 {
        get { int64(Keys.statLines) }
        set { defaults.set(NSNumber(value: newValue), forKey: Keys.statLines) }
    }

    var statBlocks: Int64 {
        get { int64(Keys.statBlocks) }
        set { defaults.set(NSNumber(value: newValue), forKey: Keys.statBlocks) }
    }

    /** Index of the goodbye message shown last, so the next one is different. */
    var lastGoodbye: Int {
        get { int(Keys.lastGoodbye, -1) }
        set { defaults.set(newValue, forKey: Keys.lastGoodbye) }
    }

    var savedGame: String? {
        get { defaults.string(forKey: Keys.game) }
        set { defaults.set(newValue, forKey: Keys.game) }
    }

    private enum Keys {
        static let sound = "sound"
        static let haptics = "haptics"
        static let breathing = "breathing"
        static let soundSet = "sound_set"
        static let backgroundStatic = "bg_static"
        static let backgroundPhase = "bg_phase"
        static let levelLength = "level_length"
        static let statPlayMs = "stat_play_ms"
        static let statLevels = "stat_levels"
        static let statLines = "stat_lines"
        static let statBlocks = "stat_blocks"
        static let lastGoodbye = "last_goodbye"
        static let game = "game"
    }
}

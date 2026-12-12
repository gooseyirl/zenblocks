package com.gooseco.zenblocks.settings

import android.content.Context
import com.gooseco.zenblocks.game.GameState

/** Settings and the saved game, in SharedPreferences. */
class Prefs(context: Context) {
    private val prefs = context.getSharedPreferences("zenblocks", Context.MODE_PRIVATE)

    var soundOn: Boolean
        get() = prefs.getBoolean(KEY_SOUND, true)
        set(v) = prefs.edit().putBoolean(KEY_SOUND, v).apply()

    var hapticsOn: Boolean
        get() = prefs.getBoolean(KEY_HAPTICS, true)
        set(v) = prefs.edit().putBoolean(KEY_HAPTICS, v).apply()

    /** Index into SoundFx.SoundSet. */
    var soundSet: Int
        get() = prefs.getInt(KEY_SOUND_SET, 0)
        set(v) = prefs.edit().putInt(KEY_SOUND_SET, v).apply()

    /** -1 = the background gently shifts (default); otherwise a fixed colour from BackgroundCycle.colors. */
    var backgroundStatic: Int
        get() = prefs.getInt(KEY_BG_STATIC, -1)
        set(v) = prefs.edit().putInt(KEY_BG_STATIC, v).apply()

    /** Where the shifting background is in its colour cycle (0..1). */
    var backgroundPhase: Float
        get() = prefs.getFloat(KEY_BG_PHASE, 0f)
        set(v) = prefs.edit().putFloat(KEY_BG_PHASE, v).apply()

    /** Pieces per level: 50 (short), 100 (medium, the default) or 200 (long). */
    var levelLength: Int
        get() = GameState.validLength(prefs.getInt(KEY_LEVEL_LENGTH, GameState.DEFAULT_LEVEL_LENGTH))
        set(v) = prefs.edit().putInt(KEY_LEVEL_LENGTH, GameState.validLength(v)).apply()

    var savedGame: String?
        get() = prefs.getString(KEY_GAME, null)
        set(v) = prefs.edit().putString(KEY_GAME, v).apply()

    private companion object {
        const val KEY_SOUND = "sound"
        const val KEY_HAPTICS = "haptics"
        const val KEY_SOUND_SET = "sound_set"
        const val KEY_BG_STATIC = "bg_static"
        const val KEY_BG_PHASE = "bg_phase"
        const val KEY_LEVEL_LENGTH = "level_length"
        const val KEY_GAME = "game"
    }
}

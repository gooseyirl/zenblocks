package com.gooseco.zenblocks.settings

import android.content.Context

/** Settings and the saved game, in SharedPreferences. */
class Prefs(context: Context) {
    private val prefs = context.getSharedPreferences("zenblocks", Context.MODE_PRIVATE)

    var soundOn: Boolean
        get() = prefs.getBoolean(KEY_SOUND, true)
        set(v) = prefs.edit().putBoolean(KEY_SOUND, v).apply()

    var hapticsOn: Boolean
        get() = prefs.getBoolean(KEY_HAPTICS, true)
        set(v) = prefs.edit().putBoolean(KEY_HAPTICS, v).apply()

    var savedGame: String?
        get() = prefs.getString(KEY_GAME, null)
        set(v) = prefs.edit().putString(KEY_GAME, v).apply()

    private companion object {
        const val KEY_SOUND = "sound"
        const val KEY_HAPTICS = "haptics"
        const val KEY_GAME = "game"
    }
}

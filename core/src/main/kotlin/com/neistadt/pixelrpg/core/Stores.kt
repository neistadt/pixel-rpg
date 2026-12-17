package com.neistadt.pixelrpg.core

import com.badlogic.gdx.Gdx
import com.neistadt.pixelrpg.core.game.ActionSide
import com.neistadt.pixelrpg.core.game.Tuning

/** Tuning defaults from assets, with the player's debug-panel changes saved on the device. */
class TuningStore(defaultsJson: String) {
    private val prefs = Gdx.app.getPreferences("pixelrpg-tuning")
    val defaults: Tuning = Tuning.fromJson(defaultsJson)
    private val defaultsVersion = Tuning.defaultsVersion(defaultsJson)

    /**
     * Saved values win, unless defaults.json has a newer defaultsVersion than the one the
     * values were saved under. Then the new defaults replace them.
     */
    val current: Tuning = if (prefs.getInteger(VERSION_KEY, 1) != defaultsVersion) {
        defaults.copy()
    } else {
        runCatching { Tuning.fromJson(prefs.getString(KEY, "{}"), defaults) }.getOrElse { defaults.copy() }
    }

    init {
        save()
    }

    fun save() {
        prefs.putString(KEY, current.toJson())
        prefs.putInteger(VERSION_KEY, defaultsVersion)
        prefs.flush()
    }

    fun reset() {
        current.copyFrom(defaults)
        save()
    }

    private companion object {
        const val KEY = "tuning"
        const val VERSION_KEY = "defaultsVersion"
    }
}

/** Player settings (not feel tuning). */
class Settings {
    private val prefs = Gdx.app.getPreferences("pixelrpg-settings")

    var actionSide: ActionSide
        get() = if (prefs.getString("attackSide", "RIGHT") == "LEFT") ActionSide.LEFT else ActionSide.RIGHT
        set(value) {
            prefs.putString("attackSide", value.name)
            prefs.flush()
        }

    var haptics: Boolean
        get() = prefs.getBoolean("haptics", true)
        set(value) {
            prefs.putBoolean("haptics", value)
            prefs.flush()
        }
}

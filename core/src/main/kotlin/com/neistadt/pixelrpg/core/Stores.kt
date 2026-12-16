package com.neistadt.pixelrpg.core

import com.badlogic.gdx.Gdx
import com.neistadt.pixelrpg.core.game.ActionSide
import com.neistadt.pixelrpg.core.game.Tuning

/** Tuning defaults from assets, with the player's debug-panel changes saved on the device. */
class TuningStore(defaultsJson: String) {
    private val prefs = Gdx.app.getPreferences("pixelrpg-tuning")
    val defaults: Tuning = Tuning.fromJson(defaultsJson)
    val current: Tuning = runCatching { Tuning.fromJson(prefs.getString(KEY, "{}"), defaults) }
        .getOrElse { defaults.copy() }

    fun save() {
        prefs.putString(KEY, current.toJson())
        prefs.flush()
    }

    fun reset() {
        current.copyFrom(defaults)
        save()
    }

    private companion object {
        const val KEY = "tuning"
    }
}

/** Player settings (not feel tuning). */
class Settings {
    private val prefs = Gdx.app.getPreferences("pixelrpg-settings")

    var actionSide: ActionSide
        get() = if (prefs.getString("actionSide", "LEFT") == "RIGHT") ActionSide.RIGHT else ActionSide.LEFT
        set(value) {
            prefs.putString("actionSide", value.name)
            prefs.flush()
        }

    var haptics: Boolean
        get() = prefs.getBoolean("haptics", true)
        set(value) {
            prefs.putBoolean("haptics", value)
            prefs.flush()
        }
}

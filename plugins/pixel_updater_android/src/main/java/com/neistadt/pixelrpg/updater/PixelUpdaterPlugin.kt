package com.neistadt.pixelrpg.updater

import android.app.Activity
import org.godotengine.godot.Godot
import org.godotengine.godot.plugin.GodotPlugin
import org.godotengine.godot.plugin.SignalInfo
import org.godotengine.godot.plugin.UsedByGodot

/**
 * Godot singleton "PixelUpdater": updates the app ([Updater], through Google Play in the version for it), tells how it last ended
 * ([AppReport]), keeps it from vanishing when reopened ([Reopener]) and brings the saved games over from the old app.
 * An update reports its progress with the update_status signal:
 * "downloading", "progress:<bytes>:<total bytes, or -1 if unknown>", "installing",
 * "needs_permission" or "error:<message>". [findUpdate] is answered with "available:<build>" or "none".
 */
class PixelUpdaterPlugin(godot: Godot) : GodotPlugin(godot) {

    private val updater = Updater(::status)

    /** Records how the app gets opened, hidden, closed and killed. */
    private val report = AppReport(godot.context).apply { start() }

    override fun getPluginName() = "PixelUpdater"

    private val reopener = Reopener(report).apply { start(godot.context) }

    override fun onGodotTerminating() {
        report.note("game engine ending")
        reopener.engineEnded()
    }

    /** How the app last ended, as JSON (see [AppReport.toJson]). */
    @UsedByGodot
    fun appReport(): String = report.toJson()

    /** Android's trace of one of those endings, by its index in the list. */
    @UsedByGodot
    fun exitTrace(index: Int): ByteArray = report.trace(index)

    override fun getPluginSignals(): Set<SignalInfo> = setOf(SignalInfo(STATUS_SIGNAL, String::class.java))

    @UsedByGodot
    fun downloadAndInstall(url: String) {
        updater.start(activity ?: return status("error:no activity"), url)
    }

    /** Asks Google Play for a newer build, in the version it installed. */
    @UsedByGodot
    fun findUpdate() {
        updater.find(activity ?: return)
    }

    /** Fetches the saved games from the game's old app, on its first start (see [SavesReader.bring]). */
    @UsedByGodot
    fun bringSavesOver(): String = SavesReader.bring(godot.context).also { if (it != "") report.note("moving in: $it") }

    private fun status(value: String) = emitSignal(STATUS_SIGNAL, value)

    private companion object {
        const val STATUS_SIGNAL = "update_status"
    }
}

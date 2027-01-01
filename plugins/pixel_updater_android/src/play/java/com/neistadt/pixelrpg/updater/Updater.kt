package com.neistadt.pixelrpg.updater

import android.app.Activity
import com.google.android.play.core.appupdate.AppUpdateManagerFactory
import com.google.android.play.core.appupdate.AppUpdateOptions
import com.google.android.play.core.install.model.AppUpdateType
import com.google.android.play.core.install.model.UpdateAvailability

/**
 * Has Google Play update the version it installed, without leaving the game: Play's own screen downloads and installs it and
 * starts the game again. The version from GitHub has the one in src/dev.
 */
class Updater(private val status: (String) -> Unit) {

    /** Says "available:<build>" or "none", also when Play can't be asked (no network, not installed by it). */
    fun find(act: Activity) {
        AppUpdateManagerFactory.create(act).appUpdateInfo.addOnCompleteListener { answer ->
            val info = if (answer.isSuccessful) answer.result else null
            val waits = info != null && info.isUpdateTypeAllowed(AppUpdateType.IMMEDIATE) && (
                info.updateAvailability() == UpdateAvailability.UPDATE_AVAILABLE ||
                    // Begun before and not finished: goes on where it was.
                    info.updateAvailability() == UpdateAvailability.DEVELOPER_TRIGGERED_UPDATE_IN_PROGRESS)
            status(if (waits) "available:${info!!.availableVersionCode()}" else "none")
        }
    }

    /** [url] is for the other version. An answer of Play's starts an update only once, so it is asked anew. */
    @Suppress("UNUSED_PARAMETER")
    fun start(act: Activity, url: String) {
        val play = AppUpdateManagerFactory.create(act)
        play.appUpdateInfo.addOnCompleteListener { answer ->
            if (!answer.isSuccessful) {
                status("error:${answer.exception?.message}")
                return@addOnCompleteListener
            }
            try {
                // Comes back only when the player said no or it failed: then the button is there again.
                play.startUpdateFlow(answer.result, act, AppUpdateOptions.defaultOptions(AppUpdateType.IMMEDIATE))
                    .addOnCompleteListener { find(act) }
            } catch (e: Exception) {
                status("error:${e.message}")
            }
        }
    }
}

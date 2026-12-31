package com.neistadt.pixelrpg.updater

import android.app.Activity

/** Google Play updates the version it installed, so there is nothing to do here. The real one is in src/dev. */
@Suppress("UNUSED_PARAMETER")
class Updater(status: (String) -> Unit) {
    fun start(act: Activity, url: String) = Unit
}

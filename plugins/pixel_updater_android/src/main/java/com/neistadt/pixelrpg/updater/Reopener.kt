package com.neistadt.pixelrpg.updater

import android.app.Activity
import android.app.Application
import android.content.Context
import android.os.Bundle
import org.godotengine.godot.utils.ProcessPhoenix

/**
 * Keeps the app from vanishing when it is opened after a long time in the background.
 *
 * Android can then throw away the old screen and put a new one in the same process. Godot
 * can't start twice in one process: losing the old screen ends the engine, which kills the
 * process with the new screen in it. So when that happens, ask for a clean restart before
 * the process dies (Godot's own way to restart, which goes through a small helper process).
 */
class Reopener(private val report: AppReport) : Application.ActivityLifecycleCallbacks {

    private var engineEnded = false
    private var newScreen: Activity? = null

    /** Called while the app's first screen is being set up, so only later screens are heard of. */
    fun start(context: Context) {
        (context as? Application)?.registerActivityLifecycleCallbacks(this)
    }

    /** The engine is shutting down (on the render thread); the process dies right after. */
    @Synchronized
    fun engineEnded() {
        engineEnded = true
        newScreen?.let { reopen(it) }
    }

    @Synchronized
    override fun onActivityCreated(activity: Activity, savedInstanceState: Bundle?) {
        newScreen = activity
        if (engineEnded) reopen(activity)
    }

    @Synchronized
    override fun onActivityDestroyed(activity: Activity) {
        if (activity === newScreen) newScreen = null
    }

    private fun reopen(activity: Activity) {
        newScreen = null
        report.note("new screen without an engine: restarting the app")
        ProcessPhoenix.triggerRebirth(activity)
    }

    override fun onActivityStarted(activity: Activity) = Unit
    override fun onActivityResumed(activity: Activity) = Unit
    override fun onActivityPaused(activity: Activity) = Unit
    override fun onActivityStopped(activity: Activity) = Unit
    override fun onActivitySaveInstanceState(activity: Activity, outState: Bundle) = Unit
}

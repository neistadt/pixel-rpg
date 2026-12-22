package com.neistadt.pixelrpg.updater

import android.annotation.TargetApi
import android.app.Activity
import android.app.ActivityManager
import android.app.Application
import android.app.ApplicationExitInfo
import android.content.Context
import android.os.Build
import android.os.Bundle
import android.os.Process
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/**
 * What Android knows about how the app last ended, plus a short diary of the app being opened,
 * hidden and closed, so a crash on the phone can be diagnosed without a computer.
 * Only collects: GDScript (AppCrashReport) turns it into text. Nothing leaves the device.
 */
class AppReport(private val context: Context) : Application.ActivityLifecycleCallbacks {

    private val diary = File(context.filesDir, "lifecycle.log")
    private val javaCrash = File(context.filesDir, "java_crash.txt")

    fun start() {
        quietly { if (diary.length() > MAX_DIARY) diary.writeText(diary.readLines().takeLast(KEEP_LINES).joinToString("\n", postfix = "\n")) }
        note("app process started")
        (context as? Application)?.registerActivityLifecycleCallbacks(this)
        val previous = Thread.getDefaultUncaughtExceptionHandler()
        Thread.setDefaultUncaughtExceptionHandler { thread, error ->
            quietly { javaCrash.writeText("${now()} on ${thread.name}\n${error.stackTraceToString().take(MAX_CRASH)}") }
            previous?.uncaughtException(thread, error)
        }
    }

    fun note(event: String) = quietly { diary.appendText("${now()} [${Process.myPid()}] $event\n") }

    fun toJson(): String {
        val exits = JSONArray()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            for (e in exitInfos()) {
                exits.put(
                    JSONObject()
                        .put("time", e.timestamp)
                        .put("pid", e.pid)
                        .put("reason", e.reason)
                        .put("status", e.status)
                        .put("importance", e.importance)
                        .put("process", e.processName)
                        .put("description", e.description ?: "")
                )
            }
        }
        return JSONObject()
            .put("device", "${Build.MANUFACTURER} ${Build.MODEL}, Android ${Build.VERSION.RELEASE} (API ${Build.VERSION.SDK_INT})")
            .put("exits", exits)
            .put("diary", read(diary))
            .put("javaCrash", read(javaCrash))
            .toString()
    }

    /** Android's own trace of the exit at [index] of [toJson]'s list (empty if it kept none). */
    fun trace(index: Int): ByteArray {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) return ByteArray(0)
        return try {
            exitInfos().getOrNull(index)?.traceInputStream?.use { it.readBytes() } ?: ByteArray(0)
        } catch (_: Exception) {
            ByteArray(0)
        }
    }

    @TargetApi(Build.VERSION_CODES.R)
    private fun exitInfos(): List<ApplicationExitInfo> = try {
        val manager = context.getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
        manager.getHistoricalProcessExitReasons(null, 0, MAX_EXITS)
    } catch (_: Exception) {
        emptyList()
    }

    private fun read(file: File): String = try {
        if (file.exists()) file.readText() else ""
    } catch (_: Exception) {
        ""
    }

    /** Diagnostics must never be what breaks the game. */
    private fun quietly(work: () -> Unit) {
        try {
            work()
        } catch (_: Exception) {
        }
    }

    private fun now() = SimpleDateFormat("MM-dd HH:mm:ss.SSS", Locale.US).format(Date())

    private fun name(activity: Activity) = "screen ${Integer.toHexString(System.identityHashCode(activity))}"

    override fun onActivityCreated(activity: Activity, savedInstanceState: Bundle?) =
        note("${name(activity)} created" + if (savedInstanceState != null) " (restored)" else "")

    override fun onActivityStarted(activity: Activity) = note("${name(activity)} shown")
    override fun onActivityResumed(activity: Activity) = note("${name(activity)} active")
    override fun onActivityPaused(activity: Activity) = note("${name(activity)} paused")
    override fun onActivityStopped(activity: Activity) = note("${name(activity)} hidden")
    override fun onActivitySaveInstanceState(activity: Activity, outState: Bundle) = Unit
    override fun onActivityDestroyed(activity: Activity) =
        note("${name(activity)} destroyed" + if (activity.isFinishing) " (finishing)" else " (by Android)")

    private companion object {
        const val MAX_EXITS = 10
        const val MAX_DIARY = 32_768L
        const val KEEP_LINES = 100
        const val MAX_CRASH = 6_000
    }
}

package com.neistadt.pixelrpg.updater

import android.app.Activity
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageInstaller
import android.net.Uri
import android.os.Build
import android.provider.Settings
import android.widget.Toast
import java.io.File
import java.io.IOException
import java.io.InputStream
import java.io.OutputStream
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.Executors

/**
 * Downloads a newer APK of this app and hands it to Android's installer. Only in the version from GitHub: Google Play forbids
 * apps to update themselves, so the one for Play has the Updater of src/play, which leaves it to Play.
 */
class Updater(private val status: (String) -> Unit) {

    private val worker = Executors.newSingleThreadExecutor()

    init {
        tell = status
    }

    /** Nothing: the title reads from GitHub whether there is a newer build. */
    @Suppress("UNUSED_PARAMETER")
    fun find(act: Activity) = Unit

    fun start(act: Activity, url: String) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && !act.packageManager.canRequestPackageInstalls()) {
            act.runOnUiThread {
                Toast.makeText(act, "Allow installs from Faethorne Test, then come back and tap Update", Toast.LENGTH_LONG).show()
                act.startActivity(Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:${act.packageName}")))
            }
            status("needs_permission")
            return
        }
        status("downloading")
        worker.execute {
            try {
                val apk = download(url, File(act.cacheDir, "updates"))
                install(act, apk)
                status("installing")
            } catch (e: Exception) {
                status("error:" + (e.message ?: e.javaClass.simpleName))
            }
        }
    }

    private fun download(url: String, dir: File): File {
        dir.mkdirs()
        dir.listFiles()?.forEach { it.delete() }
        val apk = File(dir, "update.apk")
        val conn = URL(url).openConnection() as HttpURLConnection
        conn.instanceFollowRedirects = true
        conn.setRequestProperty("User-Agent", "pixel-rpg-updater")
        conn.connectTimeout = 15_000
        conn.readTimeout = 60_000
        try {
            if (conn.responseCode != HttpURLConnection.HTTP_OK) throw IOException("download returned ${conn.responseCode}")
            val total = conn.contentLengthLong
            conn.inputStream.use { input -> apk.outputStream().use { output -> copyWithProgress(input, output, total) } }
        } finally {
            conn.disconnect()
        }
        return apk
    }

    /** Copies the download, reporting progress about every 1% (or 256 KB when the size is unknown). */
    private fun copyWithProgress(input: InputStream, output: OutputStream, total: Long) {
        val step = if (total > 0) maxOf(total / 100, 16_384L) else 262_144L
        val buffer = ByteArray(65_536)
        var done = 0L
        var reported = 0L
        status("progress:0:$total")
        while (true) {
            val read = input.read(buffer)
            if (read < 0) break
            output.write(buffer, 0, read)
            done += read
            if (done - reported >= step) {
                reported = done
                status("progress:$done:$total")
            }
        }
        status("progress:$done:$total")
    }

    /** Android shows its own confirm screen (see [InstallResultReceiver]). */
    private fun install(context: Context, apk: File) {
        val installer = context.packageManager.packageInstaller
        val params = PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL)
        params.setAppPackageName(context.packageName)
        val sessionId = installer.createSession(params)
        installer.openSession(sessionId).use { session ->
            session.openWrite("base.apk", 0, apk.length()).use { out ->
                apk.inputStream().use { it.copyTo(out) }
                session.fsync(out)
            }
            val intent = Intent(context, InstallResultReceiver::class.java)
            val flags = PendingIntent.FLAG_UPDATE_CURRENT or
                (if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) PendingIntent.FLAG_MUTABLE else 0)
            val pending = PendingIntent.getBroadcast(context, sessionId, intent, flags)
            session.commit(pending.intentSender)
        }
    }

    internal companion object {
        /** The one that is running, for [InstallResultReceiver]. */
        var tell: (String) -> Unit = {}
    }
}

/** Receives installer status: shows Android's confirm screen, or reports a failure. */
class InstallResultReceiver : BroadcastReceiver() {

    override fun onReceive(context: Context, intent: Intent) {
        when (val status = intent.getIntExtra(PackageInstaller.EXTRA_STATUS, PackageInstaller.STATUS_FAILURE)) {
            PackageInstaller.STATUS_PENDING_USER_ACTION -> {
                val confirm: Intent? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    intent.getParcelableExtra(Intent.EXTRA_INTENT, Intent::class.java)
                } else {
                    @Suppress("DEPRECATION")
                    intent.getParcelableExtra(Intent.EXTRA_INTENT)
                }
                confirm?.let {
                    it.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    context.startActivity(it)
                }
            }
            PackageInstaller.STATUS_SUCCESS -> Unit
            else -> {
                val message = intent.getStringExtra(PackageInstaller.EXTRA_STATUS_MESSAGE) ?: "status $status"
                Toast.makeText(context, "Update failed: $message", Toast.LENGTH_LONG).show()
                Updater.tell("error:$message")
            }
        }
    }
}

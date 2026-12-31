package com.neistadt.pixelrpg.updater

import android.content.Context
import android.content.pm.PackageManager
import android.net.Uri
import java.io.BufferedInputStream
import java.io.File
import java.io.FileNotFoundException
import java.io.IOException
import java.util.zip.ZipInputStream

/** Fetches the saved games once from the game's old app, whose last build hands them out as a zip. What is here already stays as it is. */
object SavesReader {
    private const val OLD_APP = "com.neistadt.pixelrpg"

    /** In Godot's user:// folder once everything was brought over. */
    private const val DONE = "moved_in"

    /** The zip's last entry: without it something is missing. */
    private const val END = "end"

    /** What comes besides the worlds. */
    private val FILES = listOf("equipment.json", "settings.json", "tuning.json")

    /**
     * "" if there is nothing to bring, "brought:<worlds>", "old_app_too_old" if the old app has to be updated first, or
     * "error:<message>"; after the last two it is tried again the next time.
     */
    fun bring(context: Context): String {
        val home = context.filesDir
        if (context.packageName == OLD_APP || File(home, DONE).exists() || !isInstalled(context)) return ""
        val box = File(context.cacheDir, "moving_in")
        return try {
            box.deleteRecursively()
            val zip = context.contentResolver.openInputStream(Uri.parse("content://$OLD_APP.saves/saves.zip"))
                ?: throw FileNotFoundException("no answer")
            zip.use { unpack(ZipInputStream(BufferedInputStream(it)), box) }
            val worlds = moveIn(box, home)
            File(home, DONE).createNewFile()
            "brought:$worlds"
        } catch (_: FileNotFoundException) {
            // Versions from before this have nobody to ask.
            "old_app_too_old"
        } catch (e: Exception) {
            "error:" + (e.message ?: e.javaClass.simpleName)
        } finally {
            box.deleteRecursively()
        }
    }

    private fun isInstalled(context: Context) = try {
        context.packageManager.getPackageInfo(OLD_APP, 0)
        true
    } catch (_: PackageManager.NameNotFoundException) {
        false
    }

    private fun unpack(zip: ZipInputStream, box: File) {
        while (true) {
            val entry = zip.nextEntry ?: throw IOException("the saved games didn't arrive whole")
            if (entry.name == END) return
            val file = File(box, entry.name)
            if (!file.canonicalPath.startsWith(box.canonicalPath + File.separator)) throw IOException("bad name")
            file.parentFile?.mkdirs()
            file.outputStream().use { zip.copyTo(it) }
        }
    }

    /** How many worlds came. A world is moved whole, so stopping halfway leaves none in pieces. */
    private fun moveIn(box: File, home: File): Int {
        val worlds = File(home, "worlds").apply { mkdirs() }
        val came = File(box, "worlds").listFiles().orEmpty().count { move(it, File(worlds, it.name)) }
        for (name in FILES) File(box, name).takeIf { it.isFile }?.let { move(it, File(home, name)) }
        return came
    }

    private fun move(from: File, to: File): Boolean {
        if (to.exists()) return false
        if (!from.renameTo(to)) throw IOException("${to.name} couldn't be moved")
        return true
    }
}

package com.neistadt.pixelrpg.updater

import android.content.ContentProvider
import android.content.ContentValues
import android.content.pm.PackageManager
import android.database.Cursor
import android.net.Uri
import android.os.Binder
import android.os.ParcelFileDescriptor
import android.os.Process
import java.io.BufferedOutputStream
import java.io.File
import java.io.FileNotFoundException
import java.io.FileOutputStream
import java.io.IOException
import java.util.zip.ZipEntry
import java.util.zip.ZipOutputStream

/**
 * Hands the saved games to the game's new app, which has another package name and so starts empty.
 * Android keeps other apps out of our files, so the new app asks here, for one zip. Only an app
 * signed with our own key gets it.
 */
class SavesProvider : ContentProvider() {

    override fun onCreate() = true

    override fun openFile(uri: Uri, mode: String): ParcelFileDescriptor {
        val context = context ?: throw FileNotFoundException("not ready")
        if (context.packageManager.checkSignatures(Binder.getCallingUid(), Process.myUid()) != PackageManager.SIGNATURE_MATCH)
            throw SecurityException("Only for the game's own apps")
        if (mode != "r" || uri.path != "/$ZIP") throw FileNotFoundException(uri.toString())
        val home = context.filesDir
        return openPipeHelper(uri, "application/zip", null, null) { pipe, _, _, _, _ ->
            try {
                ZipOutputStream(BufferedOutputStream(FileOutputStream(pipe.fileDescriptor))).use { zip -> pack(home, zip) }
            } catch (_: IOException) {
                // The other side went away, or sees that the zip ends too early and asks again next time.
            }
        }
    }

    private fun pack(home: File, zip: ZipOutputStream) {
        for (file in KEPT.flatMap { File(home, it).walkTopDown().filter(File::isFile) }) {
            zip.putNextEntry(ZipEntry(file.relativeTo(home).invariantSeparatorsPath))
            file.inputStream().use { it.copyTo(zip) }
            zip.closeEntry()
        }
        // Last, so that whoever reads it knows that nothing is missing.
        zip.putNextEntry(ZipEntry(END))
        zip.closeEntry()
    }

    override fun getType(uri: Uri) = "application/zip"
    override fun query(uri: Uri, columns: Array<String>?, where: String?, values: Array<String>?, order: String?): Cursor? = null
    override fun insert(uri: Uri, values: ContentValues?): Uri? = null
    override fun update(uri: Uri, values: ContentValues?, where: String?, args: Array<String>?) = 0
    override fun delete(uri: Uri, where: String?, args: Array<String>?) = 0

    companion object {
        const val ZIP = "saves.zip"
        const val END = "end"

        /** What is handed over, of Godot's user:// folder: the worlds with their games, gear, settings and TUNE values. Not the
         * pass for bug reports, which never leaves the app. */
        val KEPT = listOf("worlds", "equipment.json", "settings.json", "tuning.json")
    }
}

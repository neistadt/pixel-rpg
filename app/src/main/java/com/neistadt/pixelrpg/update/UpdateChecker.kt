package com.neistadt.pixelrpg.update

import org.json.JSONArray
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL

data class AvailableBuild(
    val buildNumber: Int,
    val apkUrl: String,
)

/** Finds the newest "build-N" release with an APK attached. */
object ReleaseParser {
    private val buildTag = Regex("^build-(\\d+)$")

    fun latestBuild(releasesJson: String): AvailableBuild? {
        val releases = JSONArray(releasesJson)
        var best: AvailableBuild? = null
        for (i in 0 until releases.length()) {
            val release = releases.getJSONObject(i)
            if (release.optBoolean("draft")) continue
            val number = buildTag.find(release.optString("tag_name"))
                ?.groupValues?.get(1)?.toIntOrNull() ?: continue
            val assets = release.optJSONArray("assets") ?: continue
            for (j in 0 until assets.length()) {
                val asset = assets.getJSONObject(j)
                if (asset.optString("name").endsWith(".apk")) {
                    if (best == null || number > best.buildNumber) {
                        best = AvailableBuild(number, asset.getString("browser_download_url"))
                    }
                    break
                }
            }
        }
        return best
    }
}

/**
 * Dev-only update check against this repo's GitHub releases.
 * The only network call the prototype makes (see docs/vision.md).
 */
class UpdateChecker(private val repo: String) {

    fun fetchLatest(): AvailableBuild? {
        val url = URL("https://api.github.com/repos/$repo/releases?per_page=20")
        val conn = url.openConnection() as HttpURLConnection
        conn.setRequestProperty("Accept", "application/vnd.github+json")
        conn.setRequestProperty("User-Agent", "pixel-rpg-updater")
        conn.connectTimeout = 10_000
        conn.readTimeout = 10_000
        try {
            if (conn.responseCode != HttpURLConnection.HTTP_OK) {
                throw IOException("GitHub returned ${conn.responseCode}")
            }
            val body = conn.inputStream.bufferedReader().use { it.readText() }
            return ReleaseParser.latestBuild(body)
        } finally {
            conn.disconnect()
        }
    }
}

package com.neistadt.pixelrpg.update

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class ReleaseParserTest {

    private fun release(tag: String, apk: String?, draft: Boolean = false): String {
        val assets = if (apk == null) "[]" else
            """[{"name":"notes.txt","browser_download_url":"https://x/notes.txt"},
                {"name":"$apk","browser_download_url":"https://x/$apk"}]"""
        return """{"tag_name":"$tag","draft":$draft,"assets":$assets}"""
    }

    @Test
    fun picksHighestBuildNumberNotListOrder() {
        val json = "[" + listOf(
            release("build-3", "a3.apk"),
            release("build-10", "a10.apk"),
            release("build-7", "a7.apk"),
        ).joinToString() + "]"

        val latest = ReleaseParser.latestBuild(json)

        assertEquals(10, latest?.buildNumber)
        assertEquals("https://x/a10.apk", latest?.apkUrl)
    }

    @Test
    fun ignoresOtherTagsDraftsAndReleasesWithoutApk() {
        val json = "[" + listOf(
            release("v2.0", "other.apk"),
            release("build-9", "draft.apk", draft = true),
            release("build-8", null),
            release("build-4", "a4.apk"),
        ).joinToString() + "]"

        assertEquals(4, ReleaseParser.latestBuild(json)?.buildNumber)
    }

    @Test
    fun returnsNullWhenNothingUsable() {
        assertNull(ReleaseParser.latestBuild("[]"))
        assertNull(ReleaseParser.latestBuild("[" + release("build-x", "a.apk") + "]"))
    }
}

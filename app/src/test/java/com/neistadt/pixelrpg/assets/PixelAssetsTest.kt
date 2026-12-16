package com.neistadt.pixelrpg.assets

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

class PixelAssetsTest {

    private fun asset(path: String) = File("src/main/assets/$path").readText()

    @Test
    fun bundledFontCoversEverythingTheUiDraws() {
        val font = PixelAssets.parseFont(asset("ui/font5x7.json"))
        val needed = "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789 :-./"
        needed.forEach { assertTrue("Missing glyph '$it'", it in font.glyphs) }
    }

    @Test
    fun bundledSwordIsValid() {
        val sprite = PixelAssets.parseSprite(asset("ui/title_sword.json"))
        assertEquals(8, sprite.width)
        assertEquals(16, sprite.pixels.size)
    }

    @Test
    fun parsesColors() {
        assertEquals(0xFF29366F.toInt(), PixelAssets.parseColor("#29366F"))
    }

    @Test(expected = IllegalArgumentException::class)
    fun rejectsPixelsWithoutPaletteEntry() {
        PixelAssets.parseSprite(
            """{"width":2,"height":1,"palette":{"1":"#000000"},"pixels":["19"]}""",
        )
    }
}

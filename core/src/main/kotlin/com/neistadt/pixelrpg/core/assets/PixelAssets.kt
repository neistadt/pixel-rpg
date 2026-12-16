package com.neistadt.pixelrpg.core.assets

import com.badlogic.gdx.utils.JsonReader

/** Fixed-size bitmap font. Each glyph is rows of '#' (on) and '.' (off), top row first. */
data class BitmapFont(
    val width: Int,
    val height: Int,
    val glyphs: Map<Char, List<String>>,
)

/** Indexed pixel sprite. '.' is transparent; other chars index the palette (ARGB ints). Top row first. */
data class IndexedSprite(
    val width: Int,
    val height: Int,
    val palette: Map<Char, Int>,
    val pixels: List<String>,
)

/** Parses the JSON art formats. Pure: no file access, so it runs in plain JVM tests and on Android. */
object PixelAssets {

    fun parseFont(json: String): BitmapFont {
        val root = JsonReader().parse(json)
        val width = root.getInt("width")
        val height = root.getInt("height")
        val glyphs = mutableMapOf<Char, List<String>>()
        for (glyph in root.get("glyphs")) {
            val key = glyph.name
            require(key.length == 1) { "Glyph key must be one character: '$key'" }
            val rows = glyph.asStringArray().toList()
            require(rows.size == height && rows.all { it.length == width }) {
                "Glyph '$key' must be ${width}x$height"
            }
            glyphs[key[0]] = rows
        }
        return BitmapFont(width, height, glyphs)
    }

    fun parseSprite(json: String): IndexedSprite {
        val root = JsonReader().parse(json)
        val width = root.getInt("width")
        val height = root.getInt("height")
        val palette = parsePalette(root.get("palette"))
        val pixels = root.get("pixels").asStringArray().toList()
        require(pixels.size == height && pixels.all { it.length == width }) {
            "Sprite pixels must be ${width}x$height"
        }
        pixels.forEach { row ->
            row.forEach { c -> require(c == '.' || c in palette) { "Pixel '$c' has no palette entry" } }
        }
        return IndexedSprite(width, height, palette, pixels)
    }

    fun parsePalette(value: com.badlogic.gdx.utils.JsonValue?): Map<Char, Int> {
        val palette = mutableMapOf<Char, Int>()
        if (value == null) return palette
        for (entry in value) {
            val key = entry.name
            require(key.length == 1 && key != ".") { "Invalid palette key: '$key'" }
            palette[key[0]] = parseColor(entry.asString())
        }
        return palette
    }

    /** "#RRGGBB" to an opaque ARGB int. */
    fun parseColor(hex: String): Int {
        val digits = hex.removePrefix("#")
        require(digits.length == 6) { "Color must be #RRGGBB: '$hex'" }
        return (0xFF000000 or digits.toLong(16)).toInt()
    }
}

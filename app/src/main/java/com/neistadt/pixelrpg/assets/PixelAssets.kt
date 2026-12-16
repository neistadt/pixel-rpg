package com.neistadt.pixelrpg.assets

import android.content.res.AssetManager
import org.json.JSONObject

/** Fixed-size bitmap font. Each glyph is rows of '#' (on) and '.' (off). */
data class BitmapFont(
    val width: Int,
    val height: Int,
    val glyphs: Map<Char, List<String>>,
)

/** Indexed pixel sprite. '.' is transparent; other chars index the palette. */
data class IndexedSprite(
    val width: Int,
    val height: Int,
    val palette: Map<Char, Int>,
    val pixels: List<String>,
)

object PixelAssets {

    fun loadFont(assets: AssetManager, path: String): BitmapFont =
        parseFont(assets.open(path).bufferedReader().use { it.readText() })

    fun loadSprite(assets: AssetManager, path: String): IndexedSprite =
        parseSprite(assets.open(path).bufferedReader().use { it.readText() })

    fun parseFont(json: String): BitmapFont {
        val root = JSONObject(json)
        val width = root.getInt("width")
        val height = root.getInt("height")
        val glyphsJson = root.getJSONObject("glyphs")
        val glyphs = mutableMapOf<Char, List<String>>()
        for (key in glyphsJson.keys()) {
            require(key.length == 1) { "Glyph key must be one character: '$key'" }
            val rows = glyphsJson.getJSONArray(key).let { arr -> List(arr.length()) { arr.getString(it) } }
            require(rows.size == height && rows.all { it.length == width }) {
                "Glyph '$key' must be ${width}x$height"
            }
            glyphs[key[0]] = rows
        }
        return BitmapFont(width, height, glyphs)
    }

    fun parseSprite(json: String): IndexedSprite {
        val root = JSONObject(json)
        val width = root.getInt("width")
        val height = root.getInt("height")
        val paletteJson = root.getJSONObject("palette")
        val palette = mutableMapOf<Char, Int>()
        for (key in paletteJson.keys()) {
            require(key.length == 1 && key != ".") { "Invalid palette key: '$key'" }
            palette[key[0]] = parseColor(paletteJson.getString(key))
        }
        val pixels = root.getJSONArray("pixels").let { arr -> List(arr.length()) { arr.getString(it) } }
        require(pixels.size == height && pixels.all { it.length == width }) {
            "Sprite pixels must be ${width}x$height"
        }
        pixels.forEach { row ->
            row.forEach { c -> require(c == '.' || c in palette) { "Pixel '$c' has no palette entry" } }
        }
        return IndexedSprite(width, height, palette, pixels)
    }

    /** "#RRGGBB" to an opaque ARGB int. */
    fun parseColor(hex: String): Int {
        val digits = hex.removePrefix("#")
        require(digits.length == 6) { "Color must be #RRGGBB: '$hex'" }
        return (0xFF000000 or digits.toLong(16)).toInt()
    }
}

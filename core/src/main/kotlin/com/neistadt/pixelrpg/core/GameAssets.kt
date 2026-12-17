package com.neistadt.pixelrpg.core

import com.badlogic.gdx.Gdx
import com.badlogic.gdx.graphics.Pixmap
import com.badlogic.gdx.graphics.Texture
import com.badlogic.gdx.graphics.g2d.Batch
import com.badlogic.gdx.utils.Disposable
import com.neistadt.pixelrpg.core.assets.BitmapFont
import com.neistadt.pixelrpg.core.assets.IndexedSprite
import com.neistadt.pixelrpg.core.assets.PixelAssets
import com.neistadt.pixelrpg.core.content.EnemyDefs

/** Loads the JSON art and content and turns sprites into GPU textures (nearest filtering). */
class GameAssets : Disposable {
    private val textures = mutableListOf<Texture>()

    val font: BitmapFont = PixelAssets.parseFont(read("ui/font5x7.json"))
    val hero = texture(sprite("sprites/hero.json"))
    val floor = texture(sprite("sprites/floor.json"))
    val wall = texture(sprite("sprites/wall.json"))
    val shield = texture(sprite("sprites/shield.json"))
    val white: Texture = solidWhite()
    val enemyDefs = EnemyDefs.parse(read("content/enemies.json"))
    val enemyTextures: Map<String, Texture> = enemyDefs.associate { def ->
        def.id to texture(sprite(def.spritePath), def.paletteOverride)
    }

    private fun read(path: String) = Gdx.files.internal(path).readString("UTF-8")

    private fun sprite(path: String) = PixelAssets.parseSprite(read(path))

    private fun texture(sprite: IndexedSprite, paletteOverride: Map<Char, Int> = emptyMap()): Texture {
        val palette = sprite.palette + paletteOverride
        val pixmap = Pixmap(sprite.width, sprite.height, Pixmap.Format.RGBA8888)
        pixmap.blending = Pixmap.Blending.None
        pixmap.setColor(0f, 0f, 0f, 0f)
        pixmap.fill()
        sprite.pixels.forEachIndexed { y, row ->
            row.forEachIndexed { x, c ->
                palette[c]?.let { argb -> pixmap.drawPixel(x, y, (argb shl 8) or (argb ushr 24)) }
            }
        }
        val tex = Texture(pixmap)
        tex.setFilter(Texture.TextureFilter.Nearest, Texture.TextureFilter.Nearest)
        pixmap.dispose()
        textures += tex
        return tex
    }

    private fun solidWhite(): Texture {
        val pixmap = Pixmap(1, 1, Pixmap.Format.RGBA8888)
        pixmap.setColor(1f, 1f, 1f, 1f)
        pixmap.fill()
        val tex = Texture(pixmap)
        pixmap.dispose()
        textures += tex
        return tex
    }

    override fun dispose() {
        textures.forEach { it.dispose() }
    }
}

/** Draws text with the 5x7 pixel font. [yTop] is the top edge, in a y-up coordinate system. */
object PixelText {
    fun width(font: BitmapFont, text: String) = if (text.isEmpty()) 0 else text.length * (font.width + 1) - 1

    fun draw(batch: Batch, white: Texture, font: BitmapFont, text: String, x: Float, yTop: Float, scale: Float) {
        text.uppercase().forEachIndexed { i, ch ->
            val glyph = font.glyphs[ch] ?: return@forEachIndexed
            val gx = x + i * (font.width + 1) * scale
            glyph.forEachIndexed { row, line ->
                line.forEachIndexed { col, c ->
                    if (c == '#') batch.draw(white, gx + col * scale, yTop - (row + 1) * scale, scale, scale)
                }
            }
        }
    }
}

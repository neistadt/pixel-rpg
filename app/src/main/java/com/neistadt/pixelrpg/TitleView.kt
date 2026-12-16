package com.neistadt.pixelrpg

import android.content.Context
import android.graphics.Canvas
import android.graphics.Paint
import android.os.SystemClock
import android.view.View
import kotlin.math.max
import kotlin.math.min

/**
 * Title card drawn entirely from pixel data: a 5x7 bitmap font and an indexed
 * sprite. Every pixel is a square scaled by a whole number, so nothing blurs.
 */
class TitleView(context: Context) : View(context) {

    private val paint = Paint().apply { isAntiAlias = false }

    override fun onDraw(canvas: Canvas) {
        super.onDraw(canvas)
        canvas.drawColor(BACKGROUND)

        val title = "PIXEL RPG"
        val subtitle = "TAP TO START"

        // Layout in "art units": sword (16) + gap (4) + title (7) + gap (6) + subtitle (7 at half scale).
        val titleUnitsWide = textWidth(title)
        val scaleByWidth = (width * 0.8f / titleUnitsWide).toInt()
        val scaleByHeight = (height * 0.85f / 37f).toInt()
        val scale = max(1, min(scaleByWidth, scaleByHeight))
        val smallScale = max(1, scale / 2)

        val totalHeight = (16 + 4 + 7 + 6) * scale + 7 * smallScale
        var y = (height - totalHeight) / 2

        // Sword
        val swordX = (width - SWORD[0].length * scale) / 2
        drawSprite(canvas, SWORD, swordX, y, scale)
        y += (16 + 4) * scale

        // Title with a one-pixel drop shadow
        val titleX = (width - titleUnitsWide * scale) / 2
        drawText(canvas, title, titleX + scale, y + scale, scale, SHADOW)
        drawText(canvas, title, titleX, y, scale, TITLE)
        y += (7 + 6) * scale

        // Blinking prompt (does nothing yet)
        val blinkOn = (SystemClock.uptimeMillis() / 600) % 2 == 0L
        if (blinkOn) {
            val subX = (width - textWidth(subtitle) * smallScale) / 2
            drawText(canvas, subtitle, subX, y, smallScale, TEXT)
        }

        postInvalidateDelayed(100)
    }

    private fun textWidth(text: String) = text.length * 6 - 1

    private fun drawText(canvas: Canvas, text: String, x: Int, y: Int, scale: Int, color: Int) {
        paint.color = color
        text.forEachIndexed { i, ch ->
            val glyph = FONT[ch] ?: return@forEachIndexed
            val gx = x + i * 6 * scale
            glyph.forEachIndexed { row, line ->
                line.forEachIndexed { col, c ->
                    if (c == '#') fillPixel(canvas, gx, y, col, row, scale)
                }
            }
        }
    }

    private fun drawSprite(canvas: Canvas, rows: List<String>, x: Int, y: Int, scale: Int) {
        rows.forEachIndexed { row, line ->
            line.forEachIndexed { col, c ->
                val color = SWORD_PALETTE[c] ?: return@forEachIndexed
                paint.color = color
                fillPixel(canvas, x, y, col, row, scale)
            }
        }
    }

    private fun fillPixel(canvas: Canvas, x: Int, y: Int, col: Int, row: Int, scale: Int) {
        val left = (x + col * scale).toFloat()
        val top = (y + row * scale).toFloat()
        canvas.drawRect(left, top, left + scale, top + scale, paint)
    }

    companion object {
        // Colors from the Sweetie 16 palette.
        private const val BACKGROUND = 0xFF29366F.toInt()
        private const val TITLE = 0xFFFFCD75.toInt()
        private const val SHADOW = 0xFFB13E53.toInt()
        private const val TEXT = 0xFFF4F4F4.toInt()

        // Indexed sprite: '.' is transparent, digits map to the palette below.
        private val SWORD_PALETTE = mapOf(
            '1' to 0xFF1A1C2C.toInt(), // outline
            '2' to 0xFFF4F4F4.toInt(), // blade highlight
            '3' to 0xFF94B0C2.toInt(), // blade shade
            '4' to 0xFFFFCD75.toInt(), // gold guard and pommel
            '5' to 0xFF8B5A2B.toInt(), // leather grip
        )

        private val SWORD = listOf(
            "...11...",
            "..1231..",
            "..1231..",
            "..1231..",
            "..1231..",
            "..1231..",
            "..1231..",
            "..1231..",
            "..1231..",
            ".111111.",
            "14444441",
            ".115511.",
            "..1551..",
            "..1551..",
            "..1441..",
            "..1111..",
        )

        private val FONT: Map<Char, List<String>> = mapOf(
            ' ' to List(7) { "....." },
            'A' to listOf(".###.", "#...#", "#...#", "#####", "#...#", "#...#", "#...#"),
            'E' to listOf("#####", "#....", "#....", "####.", "#....", "#....", "#####"),
            'G' to listOf(".###.", "#...#", "#....", "#.###", "#...#", "#...#", ".###."),
            'I' to listOf("#####", "..#..", "..#..", "..#..", "..#..", "..#..", "#####"),
            'L' to listOf("#....", "#....", "#....", "#....", "#....", "#....", "#####"),
            'O' to listOf(".###.", "#...#", "#...#", "#...#", "#...#", "#...#", ".###."),
            'P' to listOf("####.", "#...#", "#...#", "####.", "#....", "#....", "#...."),
            'R' to listOf("####.", "#...#", "#...#", "####.", "#.#..", "#..#.", "#...#"),
            'S' to listOf(".####", "#....", "#....", ".###.", "....#", "....#", "####."),
            'T' to listOf("#####", "..#..", "..#..", "..#..", "..#..", "..#..", "..#.."),
            'X' to listOf("#...#", "#...#", ".#.#.", "..#..", ".#.#.", "#...#", "#...#"),
        )
    }
}

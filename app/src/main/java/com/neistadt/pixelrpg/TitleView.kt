package com.neistadt.pixelrpg

import android.annotation.SuppressLint
import android.content.Context
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Rect
import android.os.SystemClock
import android.view.MotionEvent
import android.view.View
import com.neistadt.pixelrpg.core.assets.BitmapFont
import com.neistadt.pixelrpg.core.assets.IndexedSprite
import kotlin.math.max
import kotlin.math.min

/**
 * Title screen drawn entirely from pixel data (font + indexed sprite loaded
 * from assets). Every pixel is a square scaled by a whole number, so nothing blurs.
 */
@SuppressLint("ViewConstructor")
class TitleView(
    context: Context,
    private val font: BitmapFont,
    private val sword: IndexedSprite,
    private val footerText: String,
) : View(context) {

    var onUpdateClick: (() -> Unit)? = null

    /** Tapping anywhere outside the update button starts the game. */
    var onStartClick: (() -> Unit)? = null

    private var buttonLabel = "CHECKING..."
    private var buttonEnabled = false
    private val buttonRect = Rect()
    private val paint = Paint().apply { isAntiAlias = false }

    fun setButton(label: String, enabled: Boolean) {
        buttonLabel = label
        buttonEnabled = enabled
        invalidate()
    }

    override fun onDraw(canvas: Canvas) {
        super.onDraw(canvas)
        canvas.drawColor(BACKGROUND)

        val title = "PIXEL RPG"
        val subtitle = "TAP TO START"
        val glyphH = font.height

        // Footer sits at the bottom at a small scale.
        val tiny = max(1, min(width, height) / 180)
        val footerTop = height - (glyphH + 3) * tiny

        // Main stack, in art units of `scale`: sword 16, gap 3, title 7, gap 4,
        // subtitle (half scale), gap 4, button (half scale incl. padding).
        val titleUnits = textUnits(title)
        val byWidth = (width * 0.8f / titleUnits).toInt()
        val byHeight = (footerTop * 0.9f / 44f).toInt()
        val scale = max(1, min(byWidth, byHeight))
        val small = max(1, scale / 2)

        val buttonPadX = 4 * small
        val buttonPadY = 3 * small
        val stackHeight = (sword.height + 3 + glyphH + 4 + 4) * scale +
            glyphH * small + (glyphH * small + 2 * buttonPadY)
        var y = max(0, (footerTop - stackHeight) / 2)

        drawSprite(canvas, sword, (width - sword.width * scale) / 2, y, scale)
        y += (sword.height + 3) * scale

        val titleX = (width - titleUnits * scale) / 2
        drawText(canvas, title, titleX + scale, y + scale, scale, SHADOW)
        drawText(canvas, title, titleX, y, scale, GOLD)
        y += (glyphH + 4) * scale

        if ((SystemClock.uptimeMillis() / 600) % 2 == 0L) {
            drawText(canvas, subtitle, (width - textUnits(subtitle) * small) / 2, y, small, WHITE)
        }
        y += glyphH * small + 4 * scale

        drawButton(canvas, y, small, buttonPadX, buttonPadY)

        drawText(canvas, footerText, (width - textUnits(footerText) * tiny) / 2, footerTop, tiny, MUTED)

        postInvalidateDelayed(100)
    }

    private fun drawButton(canvas: Canvas, top: Int, scale: Int, padX: Int, padY: Int) {
        val labelW = textUnits(buttonLabel) * scale
        val w = labelW + 2 * padX
        val h = font.height * scale + 2 * padY
        val left = (width - w) / 2
        buttonRect.set(left, top, left + w, top + h)

        val border = scale
        paint.color = if (buttonEnabled) OUTLINE else MUTED
        canvas.drawRect(buttonRect, paint)
        paint.color = if (buttonEnabled) GOLD else BACKGROUND
        canvas.drawRect(
            (left + border).toFloat(), (top + border).toFloat(),
            (left + w - border).toFloat(), (top + h - border).toFloat(), paint,
        )
        drawText(canvas, buttonLabel, left + padX, top + padY, scale, if (buttonEnabled) OUTLINE else MUTED)
    }

    @SuppressLint("ClickableViewAccessibility")
    override fun onTouchEvent(event: MotionEvent): Boolean {
        val inside = buttonRect.contains(event.x.toInt(), event.y.toInt())
        if (event.actionMasked == MotionEvent.ACTION_UP) {
            when {
                inside && buttonEnabled -> onUpdateClick?.invoke()
                !inside -> onStartClick?.invoke()
            }
        }
        return true
    }

    private fun textUnits(text: String) = text.length * (font.width + 1) - 1

    private fun drawText(canvas: Canvas, text: String, x: Int, y: Int, scale: Int, color: Int) {
        paint.color = color
        text.uppercase().forEachIndexed { i, ch ->
            val glyph = font.glyphs[ch] ?: return@forEachIndexed
            val gx = x + i * (font.width + 1) * scale
            glyph.forEachIndexed { row, line ->
                line.forEachIndexed { col, c ->
                    if (c == '#') fillPixel(canvas, gx, y, col, row, scale)
                }
            }
        }
    }

    private fun drawSprite(canvas: Canvas, sprite: IndexedSprite, x: Int, y: Int, scale: Int) {
        sprite.pixels.forEachIndexed { row, line ->
            line.forEachIndexed { col, c ->
                val color = sprite.palette[c] ?: return@forEachIndexed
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

    private companion object {
        // UI colors from the Sweetie 16 palette.
        const val BACKGROUND = 0xFF29366F.toInt()
        const val GOLD = 0xFFFFCD75.toInt()
        const val SHADOW = 0xFFB13E53.toInt()
        const val WHITE = 0xFFF4F4F4.toInt()
        const val OUTLINE = 0xFF1A1C2C.toInt()
        const val MUTED = 0xFF566C86.toInt()
    }
}

package com.neistadt.pixelrpg.core.game

import kotlin.math.min

/** Screen rectangle in touch coordinates (origin top-left, y down). */
data class IntRect(val left: Int, val top: Int, val right: Int, val bottom: Int) {
    val width get() = right - left
    val height get() = bottom - top
    val centerX get() = (left + right) / 2
    val centerY get() = (top + bottom) / 2
    fun contains(x: Float, y: Float) = x >= left && x < right && y >= top && y < bottom
}

/** Which side the attack button is on. RIGHT (default) = right thumb attacks, left thumb moves. */
enum class ActionSide { LEFT, RIGHT }

/**
 * The dungeon fills the whole screen. The attack button floats over it in a bottom corner on
 * the attack side; a touch anywhere else is the movement thumb. [homeX],[homeY] is the
 * mirrored corner, used as the trackpad center in trackpad steering.
 */
data class ControlsLayout(
    val play: IntRect,
    val buttonX: Int,
    val buttonY: Int,
    val buttonRadius: Int,
    val homeX: Int,
    val homeY: Int,
) {
    val portrait get() = play.height >= play.width

    /** Generous hit area: thumbs are imprecise and can't see the button under them. */
    fun hitsButton(x: Float, y: Float): Boolean {
        val dx = x - buttonX
        val dy = y - buttonY
        val r = buttonRadius * 1.3f
        return dx * dx + dy * dy <= r * r
    }

    companion object {
        fun compute(width: Int, height: Int, side: ActionSide): ControlsLayout {
            val play = IntRect(0, 0, width, height)
            val shortSide = min(width, height)
            val r = (shortSide * 0.11f).toInt()
            val inset = (r * 1.9f).toInt()
            // Portrait thumbs rest a bit higher up the screen than landscape thumbs.
            val y = if (height >= width) height - (r * 2.6f).toInt() else height - inset
            val bx = if (side == ActionSide.RIGHT) width - inset else inset
            val hx = if (side == ActionSide.RIGHT) (shortSide * 0.3f).toInt() else width - (shortSide * 0.3f).toInt()
            return ControlsLayout(play, bx, y, r, hx, y)
        }
    }
}

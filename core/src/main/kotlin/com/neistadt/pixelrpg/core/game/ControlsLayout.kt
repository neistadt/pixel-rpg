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

/** Which side the action thumb uses. LEFT = actions under the left thumb, move with the right. */
enum class ActionSide { LEFT, RIGHT }

/**
 * Splits the screen into the play area (movement thumb) and the action zone (buttons).
 * Portrait: action strip along the bottom. Landscape: action column on the chosen side.
 */
data class ControlsLayout(
    val play: IntRect,
    val action: IntRect,
    val buttonX: Int,
    val buttonY: Int,
    val buttonRadius: Int,
    /** Resting spot for the movement thumb: the trackpad center. */
    val homeX: Int,
    val homeY: Int,
) {
    val portrait get() = action.top > 0

    /** Generous hit area: thumbs are imprecise and can't see the button under them. */
    fun hitsButton(x: Float, y: Float): Boolean {
        val dx = x - buttonX
        val dy = y - buttonY
        val r = buttonRadius * 1.3f
        return dx * dx + dy * dy <= r * r
    }

    companion object {
        fun compute(width: Int, height: Int, side: ActionSide): ControlsLayout =
            if (height >= width) {
                val zoneTop = (height * 0.75f).toInt()
                val action = IntRect(0, zoneTop, width, height)
                val play = IntRect(0, 0, width, zoneTop)
                val bx = if (side == ActionSide.LEFT) width / 4 else width * 3 / 4
                val r = min(action.height * 0.38f, width * 0.2f).toInt()
                val hx = if (side == ActionSide.LEFT) width * 3 / 4 else width / 4
                val hy = play.bottom - (play.height * 0.2f).toInt()
                ControlsLayout(play, action, bx, action.centerY, r, hx, hy)
            } else {
                val zoneW = (width * 0.24f).toInt()
                val action: IntRect
                val play: IntRect
                if (side == ActionSide.LEFT) {
                    action = IntRect(0, 0, zoneW, height)
                    play = IntRect(zoneW, 0, width, height)
                } else {
                    action = IntRect(width - zoneW, 0, width, height)
                    play = IntRect(0, 0, width - zoneW, height)
                }
                val r = min(zoneW * 0.38f, height * 0.2f).toInt()
                val inset = (min(play.width, play.height) * 0.3f).toInt()
                val hx = if (side == ActionSide.LEFT) play.right - inset else play.left + inset
                val by = (height * 0.68f).toInt()
                ControlsLayout(play, action, action.centerX, by, r, hx, by)
            }
    }
}

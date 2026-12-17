package com.neistadt.pixelrpg.core.game

/**
 * How the movement thumb becomes a direction.
 * - POINT: the hero runs toward the spot under your thumb.
 * - TRACKPAD: your thumb's offset from a fixed home point in its own corner sets the direction,
 *   so the thumb never has to cross the hero.
 * - DRAG: your thumb's offset from where it first touched sets the direction.
 */
enum class SteeringMode(val id: String) {
    POINT("point"),
    TRACKPAD("trackpad"),
    DRAG("drag");

    companion object {
        fun fromId(id: String) = entries.firstOrNull { it.id == id } ?: POINT
    }
}

object Steering {
    /**
     * Maps a thumb offset on screen (pixels, y down) to a world offset (y up), so that a thumb
     * [radiusPx] away from [centerX],[centerY] asks for full speed.
     */
    fun padOffset(
        fingerX: Float,
        fingerY: Float,
        centerX: Float,
        centerY: Float,
        radiusPx: Float,
        fullSpeedDistance: Float,
    ): Vec2 {
        val k = fullSpeedDistance / radiusPx.coerceAtLeast(1f)
        return Vec2((fingerX - centerX) * k, -(fingerY - centerY) * k)
    }
}

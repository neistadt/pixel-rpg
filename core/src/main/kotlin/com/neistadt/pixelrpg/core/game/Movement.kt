package com.neistadt.pixelrpg.core.game

import kotlin.math.acos
import kotlin.math.hypot

data class Vec2(val x: Float, val y: Float) {
    fun length() = hypot(x, y)

    companion object {
        val ZERO = Vec2(0f, 0f)
    }
}

/** The "follow your thumb" movement rules, kept pure so they can be unit tested. */
object Movement {

    /** Velocity the player wants, given the offset from player to the finger (world px). */
    fun desiredVelocity(dx: Float, dy: Float, t: Tuning): Vec2 {
        val dist = hypot(dx, dy)
        if (dist <= t.deadZone || dist == 0f) return Vec2.ZERO
        val speed = if (t.proportionalSpeed) {
            val ramp = (t.fullSpeedDistance - t.deadZone).coerceAtLeast(1f)
            t.moveSpeed * ((dist - t.deadZone) / ramp).coerceIn(0f, 1f)
        } else {
            t.moveSpeed
        }
        return Vec2(dx / dist * speed, dy / dist * speed)
    }

    /** Moves [current] toward [target] by at most [maxDelta]. */
    fun approach(current: Vec2, target: Vec2, maxDelta: Float): Vec2 {
        val dx = target.x - current.x
        val dy = target.y - current.y
        val len = hypot(dx, dy)
        if (len <= maxDelta || len == 0f) return target
        return Vec2(current.x + dx / len * maxDelta, current.y + dy / len * maxDelta)
    }

    /** True if the vector (toX, toY) is within arcDegrees centered on direction (dirX, dirY). */
    fun inArc(dirX: Float, dirY: Float, toX: Float, toY: Float, arcDegrees: Float): Boolean {
        if (arcDegrees >= 360f) return true
        val dirLen = hypot(dirX, dirY)
        val toLen = hypot(toX, toY)
        if (dirLen == 0f || toLen == 0f) return true
        val cos = ((dirX * toX + dirY * toY) / (dirLen * toLen)).coerceIn(-1f, 1f)
        val angle = Math.toDegrees(acos(cos).toDouble())
        return angle <= arcDegrees / 2.0
    }
}

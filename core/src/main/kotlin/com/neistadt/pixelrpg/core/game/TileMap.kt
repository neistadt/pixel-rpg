package com.neistadt.pixelrpg.core.game

import kotlin.math.abs
import kotlin.math.ceil
import kotlin.math.floor
import kotlin.math.max
import kotlin.random.Random

/** Grid of solid (wall/rock) and open (floor) cells. Outside the grid counts as solid. */
class TileMap(
    val width: Int,
    val height: Int,
    private val solid: BooleanArray,
    val startX: Int,
    val startY: Int,
) {
    init {
        require(solid.size == width * height)
    }

    fun isSolid(tx: Int, ty: Int) =
        tx < 0 || ty < 0 || tx >= width || ty >= height || solid[ty * width + tx]

    /** Indices (y * width + x) of all floor cells. */
    val floorCells: List<Int> by lazy { (0 until width * height).filter { !solid[it] } }

    /** A solid cell that touches floor is drawn as wall; other solid cells are empty darkness. */
    fun touchesFloor(tx: Int, ty: Int): Boolean {
        for (dy in -1..1) for (dx in -1..1) if (!isSolid(tx + dx, ty + dy)) return true
        return false
    }
}

/**
 * Carves a cave-like floor with a random walk from the center, plus occasional rooms.
 * Everything carved touches the walker's path, so the floor is always connected.
 */
object DungeonGenerator {

    fun generate(width: Int, height: Int, seed: Long, floorFraction: Float = 0.35f): TileMap {
        val solid = BooleanArray(width * height) { true }
        val rng = Random(seed)
        val target = (width * height * floorFraction).toInt()
        var floors = 0

        fun carve(cx: Int, cy: Int) {
            if (cx in 1 until width - 1 && cy in 1 until height - 1 && solid[cy * width + cx]) {
                solid[cy * width + cx] = false
                floors++
            }
        }

        var x = width / 2
        var y = height / 2
        for (dy in -1..1) for (dx in -1..1) carve(x + dx, y + dy)

        var steps = 0
        while (floors < target && steps < width * height * 50) {
            steps++
            when (rng.nextInt(4)) {
                0 -> x++
                1 -> x--
                2 -> y++
                else -> y--
            }
            x = x.coerceIn(2, width - 3)
            y = y.coerceIn(2, height - 3)
            // Two-wide paths so the player and enemies never squeeze through single cells.
            carve(x, y); carve(x + 1, y); carve(x, y + 1); carve(x + 1, y + 1)
            if (rng.nextFloat() < 0.02f) {
                val rw = 3 + rng.nextInt(6)
                val rh = 3 + rng.nextInt(6)
                for (ry in 0 until rh) for (rx in 0 until rw) carve(x + rx - rw / 2, y + ry - rh / 2)
            }
        }
        return TileMap(width, height, solid, width / 2, height / 2)
    }
}

data class MoveResult(val x: Float, val y: Float, val hitX: Boolean, val hitY: Boolean)

/** Box-vs-tile collision. Moves in 1px steps so fast knockback can't tunnel through walls. */
object Physics {
    const val TILE = 16

    fun move(map: TileMap, x: Float, y: Float, halfW: Float, halfH: Float, dx: Float, dy: Float): MoveResult {
        val steps = max(1, ceil(max(abs(dx), abs(dy))).toInt())
        val sx = dx / steps
        val sy = dy / steps
        var cx = x
        var cy = y
        var hitX = false
        var hitY = false
        repeat(steps) {
            if (!hitX && sx != 0f) {
                val nx = cx + sx
                if (overlaps(map, nx, cy, halfW, halfH)) hitX = true else cx = nx
            }
            if (!hitY && sy != 0f) {
                val ny = cy + sy
                if (overlaps(map, cx, ny, halfW, halfH)) hitY = true else cy = ny
            }
        }
        return MoveResult(cx, cy, hitX, hitY)
    }

    fun overlaps(map: TileMap, cx: Float, cy: Float, halfW: Float, halfH: Float): Boolean {
        val x0 = floor((cx - halfW) / TILE).toInt()
        val x1 = floor((cx + halfW - 0.01f) / TILE).toInt()
        val y0 = floor((cy - halfH) / TILE).toInt()
        val y1 = floor((cy + halfH - 0.01f) / TILE).toInt()
        for (ty in y0..y1) for (tx in x0..x1) if (map.isSolid(tx, ty)) return true
        return false
    }
}

package com.neistadt.pixelrpg.core

import com.neistadt.pixelrpg.core.assets.PixelAssets
import com.neistadt.pixelrpg.core.content.Behavior
import com.neistadt.pixelrpg.core.content.EnemyDefs
import com.neistadt.pixelrpg.core.game.ActionSide
import com.neistadt.pixelrpg.core.game.ControlsLayout
import com.neistadt.pixelrpg.core.game.DungeonGenerator
import com.neistadt.pixelrpg.core.game.Movement
import com.neistadt.pixelrpg.core.game.Physics
import com.neistadt.pixelrpg.core.game.Steering
import com.neistadt.pixelrpg.core.game.SteeringMode
import com.neistadt.pixelrpg.core.game.TileMap
import com.neistadt.pixelrpg.core.game.Tuning
import com.neistadt.pixelrpg.core.game.Vec2
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

private fun asset(path: String) = File("../assets/$path").readText()

private fun defaults() = Tuning.fromJson(asset("tuning/defaults.json"))

class AssetsTest {
    @Test
    fun fontCoversEverythingTheUiDraws() {
        val font = PixelAssets.parseFont(asset("ui/font5x7.json"))
        "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789 :-./".forEach {
            assertTrue("Missing glyph '$it'", it in font.glyphs)
        }
    }

    @Test
    fun allSpritesParse() {
        listOf("ui/title_sword.json", "sprites/hero.json", "sprites/slime.json", "sprites/floor.json", "sprites/wall.json")
            .forEach { PixelAssets.parseSprite(asset(it)) }
    }

    @Test
    fun enemiesParseAndReferenceRealSprites() {
        val defs = EnemyDefs.parse(asset("content/enemies.json"))
        assertTrue(defs.isNotEmpty())
        assertTrue(defs.any { it.behavior == Behavior.CHARGE })
        defs.forEach { PixelAssets.parseSprite(asset(it.spritePath)) }
    }

    @Test(expected = IllegalArgumentException::class)
    fun rejectsPixelsWithoutPaletteEntry() {
        PixelAssets.parseSprite("""{"width":2,"height":1,"palette":{"1":"#000000"},"pixels":["19"]}""")
    }
}

class TuningTest {
    @Test
    fun savedOverridesKeepDefaultsForMissingFields() {
        val base = defaults()
        val t = Tuning.fromJson("""{"moveSpeed": 123}""", base)
        assertEquals(123f, t.moveSpeed, 0.001f)
        assertEquals(base.attackRange, t.attackRange, 0.001f)
    }

    @Test
    fun roundTripsThroughJson() {
        val t = defaults().copy(autoAim = true, enemyCount = 3)
        assertEquals(t, Tuning.fromJson(t.toJson()))
    }
}

class MovementTest {
    private val t = defaults().copy(deadZone = 6f, fullSpeedDistance = 46f, moveSpeed = 100f)

    @Test
    fun insideDeadZoneStandsStill() {
        assertEquals(Vec2.ZERO, Movement.desiredVelocity(3f, 4f, t))
    }

    @Test
    fun proportionalSpeedRampsWithDistance() {
        val half = Movement.desiredVelocity(26f, 0f, t.copy(proportionalSpeed = true))
        assertEquals(50f, half.x, 0.01f)
        val full = Movement.desiredVelocity(500f, 0f, t.copy(proportionalSpeed = true))
        assertEquals(100f, full.length(), 0.01f)
    }

    @Test
    fun constantSpeedIgnoresDistance() {
        val v = Movement.desiredVelocity(0f, 10f, t.copy(proportionalSpeed = false))
        assertEquals(100f, v.y, 0.01f)
    }

    @Test
    fun approachIsLimitedByMaxDelta() {
        val v = Movement.approach(Vec2.ZERO, Vec2(100f, 0f), 10f)
        assertEquals(10f, v.x, 0.001f)
    }

    @Test
    fun arcCheck() {
        assertTrue(Movement.inArc(1f, 0f, 1f, 0.5f, 90f))
        assertFalse(Movement.inArc(1f, 0f, -1f, 0f, 120f))
        assertTrue(Movement.inArc(1f, 0f, -1f, 0f, 360f))
    }
}

class DungeonTest {
    @Test
    fun sameSeedSameMap() {
        val a = DungeonGenerator.generate(64, 64, 42)
        val b = DungeonGenerator.generate(64, 64, 42)
        assertEquals(a.floorCells, b.floorCells)
    }

    @Test
    fun bordersAreSolidAndStartIsOpen() {
        val m = DungeonGenerator.generate(64, 64, 7)
        for (i in 0 until 64) {
            assertTrue(m.isSolid(i, 0) && m.isSolid(i, 63) && m.isSolid(0, i) && m.isSolid(63, i))
        }
        assertFalse(m.isSolid(m.startX, m.startY))
    }

    @Test
    fun allFloorIsReachableFromStart() {
        val m = DungeonGenerator.generate(96, 96, 123)
        val seen = BooleanArray(m.width * m.height)
        val queue = ArrayDeque<Int>()
        val start = m.startY * m.width + m.startX
        queue.add(start)
        seen[start] = true
        while (queue.isNotEmpty()) {
            val c = queue.removeFirst()
            val x = c % m.width
            val y = c / m.width
            for ((dx, dy) in listOf(1 to 0, -1 to 0, 0 to 1, 0 to -1)) {
                val nx = x + dx
                val ny = y + dy
                val n = ny * m.width + nx
                if (!m.isSolid(nx, ny) && !seen[n]) {
                    seen[n] = true
                    queue.add(n)
                }
            }
        }
        assertEquals(m.floorCells.size, m.floorCells.count { seen[it] })
        assertTrue(m.floorCells.size > 96 * 96 / 4)
    }
}

class PhysicsTest {
    // 3x3 room of floor surrounded by walls; tile (1,1) is the only open cell.
    private val room = TileMap(3, 3, BooleanArray(9) { it != 4 }, 1, 1)

    @Test
    fun stopsAtWall() {
        val r = Physics.move(room, 24f, 24f, 5f, 5f, 50f, 0f)
        assertTrue(r.hitX)
        assertTrue(r.x + 5f <= 32f)
        assertTrue(r.x + 5f > 31f)
    }

    @Test
    fun slidesAlongWall() {
        val r = Physics.move(room, 24f, 24f, 5f, 5f, 50f, 2f)
        assertEquals(26f, r.y, 0.001f)
    }
}

class ControlsLayoutTest {
    @Test
    fun portraitPutsActionsAlongTheBottom() {
        val l = ControlsLayout.compute(1080, 2400, ActionSide.LEFT)
        assertEquals(2400, l.action.bottom)
        assertEquals(l.play.bottom, l.action.top)
        assertTrue(l.buttonX < 540)
        assertTrue(ControlsLayout.compute(1080, 2400, ActionSide.RIGHT).buttonX > 540)
    }

    @Test
    fun landscapePutsActionsOnTheChosenSide() {
        val left = ControlsLayout.compute(2400, 1080, ActionSide.LEFT)
        assertEquals(0, left.action.left)
        assertEquals(left.action.right, left.play.left)
        val right = ControlsLayout.compute(2400, 1080, ActionSide.RIGHT)
        assertEquals(2400, right.action.right)
        assertTrue(right.action.contains(right.buttonX.toFloat(), right.buttonY.toFloat()))
    }
}

class SteeringTest {
    @Test
    fun padOffsetScalesRadiusToFullSpeedAndFlipsY() {
        // Thumb a full radius right of and above center: full-speed distance right and up in the world.
        val off = Steering.padOffset(300f, 100f, 200f, 200f, 100f, 40f)
        assertEquals(40f, off.x, 0.001f)
        assertEquals(40f, off.y, 0.001f)
    }

    @Test
    fun unknownModeFallsBackToPoint() {
        assertEquals(SteeringMode.TRACKPAD, SteeringMode.fromId("trackpad"))
        assertEquals(SteeringMode.POINT, SteeringMode.fromId("nonsense"))
    }

    @Test
    fun trackpadHomeIsInPlayAreaOppositeTheButton() {
        for ((w, h) in listOf(2400 to 1080, 1080 to 2400)) {
            for (side in ActionSide.entries) {
                val l = ControlsLayout.compute(w, h, side)
                assertTrue(l.play.contains(l.homeX.toFloat(), l.homeY.toFloat()))
                assertTrue((l.homeX < w / 2) != (l.buttonX < w / 2))
            }
        }
    }
}

package com.neistadt.pixelrpg.core.game

import com.neistadt.pixelrpg.core.content.Behavior
import com.neistadt.pixelrpg.core.content.EnemyDef
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin
import kotlin.random.Random

class Player(var x: Float, var y: Float) {
    var vx = 0f
    var vy = 0f
    val maxHp = 5
    var hp = maxHp
    var invulnerable = 0f
    var facingLeft = false
    var aimX = 1f
    var aimY = 0f
    var cooldown = 0f
    var moving = false
}

enum class EnemyState { IDLE, WINDUP, DASH, REST }

class Enemy(val def: EnemyDef, var x: Float, var y: Float) {
    var hp = def.hp
    var vx = 0f
    var vy = 0f
    var flash = 0f
    var stun = 0f
    var timer = 0f
    var wanderTimer = 0f
    var state = EnemyState.IDLE
    var dirX = 0f
    var dirY = 0f
    var facingLeft = false
}

class Slash(
    val x: Float,
    val y: Float,
    val dirX: Float,
    val dirY: Float,
    val arcDegrees: Float,
    val range: Float,
) {
    var age = 0f

    companion object {
        const val DURATION = 0.15f
    }
}

/**
 * All game state and rules for the dungeon. No rendering or platform code, so it is
 * deterministic for a given seed and can be tested or run headless. World y points up.
 */
class World(
    map: TileMap,
    private val tuning: Tuning,
    private val enemyDefs: List<EnemyDef>,
    seed: Long,
) {
    var map = map
        private set
    private val rng = Random(seed)

    val player = Player(cellCenter(map.startX), cellCenter(map.startY))
    val enemies = mutableListOf<Enemy>()
    val slashes = mutableListOf<Slash>()
    private val pendingSpawns = mutableListOf<Float>()

    var shake = 0f
        private set
    var hitstop = 0f
        private set
    var cameraX = player.x
        private set
    var cameraY = player.y
        private set
    var time = 0f
        private set

    /** World position the movement thumb points at, or null when that thumb is lifted. */
    var moveTargetX: Float? = null
    var moveTargetY: Float? = null

    private var attackBuffer = 0f

    init {
        repeat(tuning.enemyCount) { spawnEnemy() }
    }

    /** Buffered briefly, so a press slightly before the cooldown ends still counts. */
    fun queueAttack() {
        attackBuffer = ATTACK_BUFFER
    }

    fun regenerate(newMap: TileMap) {
        map = newMap
        enemies.clear()
        pendingSpawns.clear()
        slashes.clear()
        respawnPlayer()
        repeat(tuning.enemyCount) { spawnEnemy() }
    }

    fun update(dt: Float) {
        time += dt
        attackBuffer -= dt
        slashes.forEach { it.age += dt }
        slashes.removeAll { it.age >= Slash.DURATION }
        shake = max(0f, shake - dt * 25f)
        if (hitstop > 0f) {
            hitstop -= dt
            return
        }
        updatePlayer(dt)
        updateEnemies(dt)
        handleContacts()
        handleSpawns(dt)
        val follow = min(1f, dt * 10f)
        cameraX += (player.x - cameraX) * follow
        cameraY += (player.y - cameraY) * follow
    }

    private fun updatePlayer(dt: Float) {
        val p = player
        val tx = moveTargetX
        val ty = moveTargetY
        val desired = if (tx != null && ty != null) Movement.desiredVelocity(tx - p.x, ty - p.y, tuning) else Vec2.ZERO
        val v = if (tuning.acceleration <= 0f) desired else Movement.approach(Vec2(p.vx, p.vy), desired, tuning.acceleration * dt)
        p.vx = v.x
        p.vy = v.y
        val r = Physics.move(map, p.x, p.y, PLAYER_HALF, PLAYER_HALF, p.vx * dt, p.vy * dt)
        p.x = r.x
        p.y = r.y
        if (r.hitX) p.vx = 0f
        if (r.hitY) p.vy = 0f
        val speed = hypot(p.vx, p.vy)
        p.moving = speed > 5f
        if (p.moving) {
            p.aimX = p.vx / speed
            p.aimY = p.vy / speed
        }
        if (abs(p.vx) > 1f) p.facingLeft = p.vx < 0f
        p.invulnerable -= dt
        p.cooldown -= dt
        if (attackBuffer > 0f && p.cooldown <= 0f) attack()
    }

    private fun attack() {
        val p = player
        attackBuffer = 0f
        p.cooldown = tuning.attackCooldown
        var dirX = p.aimX
        var dirY = p.aimY
        if (tuning.autoAim) {
            nearestEnemy(tuning.attackRange * 2.5f)?.let { e ->
                val dx = e.x - p.x
                val dy = e.y - p.y
                val d = hypot(dx, dy)
                if (d > 0.01f) {
                    dirX = dx / d
                    dirY = dy / d
                }
            }
        }
        if (abs(dirX) > 0.1f) p.facingLeft = dirX < 0f
        slashes += Slash(p.x, p.y, dirX, dirY, tuning.attackArcDegrees, tuning.attackRange)

        var landed = false
        for (e in enemies) {
            val dx = e.x - p.x
            val dy = e.y - p.y
            val d = hypot(dx, dy)
            if (d > tuning.attackRange + ENEMY_HALF) continue
            if (d > 4f && !Movement.inArc(dirX, dirY, dx, dy, tuning.attackArcDegrees)) continue
            e.hp -= 1
            e.flash = 0.12f
            e.stun = 0.25f
            e.state = EnemyState.REST
            e.timer = 0.5f
            val kx = if (d > 0.01f) dx / d else dirX
            val ky = if (d > 0.01f) dy / d else dirY
            e.vx = kx * tuning.knockback
            e.vy = ky * tuning.knockback
            landed = true
        }
        if (landed) {
            hitstop = tuning.hitstop
            shake = max(shake, tuning.screenShake)
        }
    }

    private fun nearestEnemy(maxDist: Float): Enemy? =
        enemies.minByOrNull { hypot(it.x - player.x, it.y - player.y) }
            ?.takeIf { hypot(it.x - player.x, it.y - player.y) <= maxDist }

    private fun updateEnemies(dt: Float) {
        for (e in enemies) {
            e.flash -= dt
            if (e.stun > 0f) {
                e.stun -= dt
                val friction = max(0f, 1f - dt * 8f)
                e.vx *= friction
                e.vy *= friction
            } else {
                when (e.def.behavior) {
                    Behavior.WANDER -> wander(e, dt, e.def.speed)
                    Behavior.CHARGE -> charge(e, dt)
                }
            }
            val r = Physics.move(map, e.x, e.y, ENEMY_HALF, ENEMY_HALF, e.vx * dt, e.vy * dt)
            e.x = r.x
            e.y = r.y
            if (r.hitX || r.hitY) {
                if (e.state == EnemyState.DASH) {
                    e.state = EnemyState.REST
                    e.timer = REST_TIME
                    e.vx = 0f
                    e.vy = 0f
                } else {
                    e.wanderTimer = 0f
                }
            }
            if (abs(e.vx) > 1f) e.facingLeft = e.vx < 0f
        }
        enemies.removeAll { it.hp <= 0 }
    }

    private fun wander(e: Enemy, dt: Float, speed: Float) {
        e.wanderTimer -= dt
        if (e.wanderTimer <= 0f) {
            e.wanderTimer = 1f + rng.nextFloat() * 1.5f
            if (rng.nextFloat() < 0.3f) {
                e.dirX = 0f
                e.dirY = 0f
            } else {
                val a = rng.nextFloat() * 2f * PI.toFloat()
                e.dirX = cos(a)
                e.dirY = sin(a)
            }
        }
        e.vx = e.dirX * speed
        e.vy = e.dirY * speed
    }

    /** Wander until the player is close, telegraph with a windup, dash, then rest. */
    private fun charge(e: Enemy, dt: Float) {
        e.timer -= dt
        val dx = player.x - e.x
        val dy = player.y - e.y
        val d = hypot(dx, dy)
        when (e.state) {
            EnemyState.IDLE -> {
                wander(e, dt, e.def.speed)
                if (d < CHARGE_TRIGGER) {
                    e.state = EnemyState.WINDUP
                    e.timer = WINDUP_TIME
                }
            }
            EnemyState.WINDUP -> {
                e.vx = 0f
                e.vy = 0f
                if (d > 0.01f) {
                    e.dirX = dx / d
                    e.dirY = dy / d
                }
                if (e.timer <= 0f) {
                    e.state = EnemyState.DASH
                    e.timer = DASH_TIME
                }
            }
            EnemyState.DASH -> {
                e.vx = e.dirX * e.def.chargeSpeed
                e.vy = e.dirY * e.def.chargeSpeed
                if (e.timer <= 0f) {
                    e.state = EnemyState.REST
                    e.timer = REST_TIME
                }
            }
            EnemyState.REST -> {
                e.vx = 0f
                e.vy = 0f
                if (e.timer <= 0f) e.state = EnemyState.IDLE
            }
        }
    }

    private fun handleContacts() {
        val p = player
        if (p.invulnerable > 0f) return
        for (e in enemies) {
            if (e.stun > 0f) continue
            val dx = p.x - e.x
            val dy = p.y - e.y
            val d = hypot(dx, dy)
            if (d < CONTACT_DIST) {
                p.hp -= 1
                p.invulnerable = INVULN_TIME
                val kx = if (d > 0.01f) dx / d else 1f
                val ky = if (d > 0.01f) dy / d else 0f
                p.vx = kx * 200f
                p.vy = ky * 200f
                shake = max(shake, 3f)
                if (p.hp <= 0) respawnPlayer()
                return
            }
        }
    }

    private fun respawnPlayer() {
        val p = player
        p.hp = p.maxHp
        p.x = cellCenter(map.startX)
        p.y = cellCenter(map.startY)
        p.vx = 0f
        p.vy = 0f
        p.invulnerable = 1.5f
        cameraX = p.x
        cameraY = p.y
    }

    private fun handleSpawns(dt: Float) {
        for (i in pendingSpawns.indices) pendingSpawns[i] -= dt
        val ready = pendingSpawns.count { it <= 0f }
        pendingSpawns.removeAll { it <= 0f }
        repeat(ready) { if (enemies.size < tuning.enemyCount) spawnEnemy() }
        val deficit = tuning.enemyCount - enemies.size - pendingSpawns.size
        repeat(max(0, deficit)) { pendingSpawns += RESPAWN_DELAY }
    }

    private fun spawnEnemy() {
        if (enemyDefs.isEmpty()) return
        val cells = map.floorCells
        if (cells.isEmpty()) return
        repeat(60) {
            val idx = cells[rng.nextInt(cells.size)]
            val x = cellCenter(idx % map.width)
            val y = cellCenter(idx / map.width)
            if (hypot(x - player.x, y - player.y) > MIN_SPAWN_DIST) {
                enemies += Enemy(pickDef(), x, y)
                return
            }
        }
    }

    private fun pickDef(): EnemyDef {
        val total = enemyDefs.sumOf { it.weight }
        var roll = rng.nextInt(total)
        for (def in enemyDefs) {
            roll -= def.weight
            if (roll < 0) return def
        }
        return enemyDefs.last()
    }

    private fun cellCenter(cell: Int) = cell * Physics.TILE + Physics.TILE / 2f

    companion object {
        const val PLAYER_HALF = 5f
        const val ENEMY_HALF = 6f
        const val CONTACT_DIST = 11f
        const val INVULN_TIME = 1f
        const val ATTACK_BUFFER = 0.15f
        const val CHARGE_TRIGGER = 90f
        const val WINDUP_TIME = 0.45f
        const val DASH_TIME = 0.45f
        const val REST_TIME = 0.8f
        const val RESPAWN_DELAY = 3f
        const val MIN_SPAWN_DIST = 120f
    }
}

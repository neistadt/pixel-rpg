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

class Player(override var x: Float, override var y: Float) : Body {
    override var vx = 0f
    override var vy = 0f
    override var invMass = 1f / 3f
    override val radius = World.PLAYER_RADIUS
    val maxHp = 5
    var hp = maxHp
    var invulnerable = 0f
    var facingLeft = false

    /** Direction the player is steering; attacks (without auto-aim) and the shield use it. */
    var aimX = 1f
    var aimY = 0f
    var cooldown = 0f
    var moving = false

    /** Reduced control after being knocked back. */
    var stagger = 0f

    /** Shield glints after a block. */
    var shieldFlash = 0f
}

enum class EnemyState { IDLE, WINDUP, DASH, REST }

class Enemy(val def: EnemyDef, override var x: Float, override var y: Float) : Body {
    override var vx = 0f
    override var vy = 0f
    override val invMass = def.invMass
    override val radius = def.radius
    var hp = def.hp
    var flash = 0f

    /** While stunned the AI stops steering and the enemy slides on its momentum. */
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

    /** True if an attack from direction (fromX, fromY) relative to the player hits the shield. */
    fun shieldBlocks(fromX: Float, fromY: Float): Boolean =
        tuning.shieldEnabled && Movement.inArc(player.aimX, player.aimY, fromX, fromY, tuning.shieldArcDegrees)

    fun update(dt: Float) {
        time += dt
        attackBuffer -= dt
        slashes.forEach { it.age += dt }
        slashes.removeAll { it.age >= Slash.DURATION }
        shake = max(0f, shake - dt * 25f)
        player.shieldFlash -= dt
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
        p.invMass = 1f / tuning.playerMass.coerceAtLeast(0.1f)
        val tx = moveTargetX
        val ty = moveTargetY
        val desired = if (tx != null && ty != null) Movement.desiredVelocity(tx - p.x, ty - p.y, tuning) else Vec2.ZERO
        val current = Vec2(p.vx, p.vy)
        val accel = tuning.acceleration
        // Knockback momentum carries the player for a moment before control comes back.
        val v = when {
            p.stagger > 0f -> Movement.approach(current, desired, (if (accel <= 0f) 2000f else accel) * 0.25f * dt)
            accel <= 0f -> desired
            else -> Movement.approach(current, desired, accel * dt)
        }
        p.stagger -= dt
        p.vx = v.x
        p.vy = v.y
        val r = Physics.move(map, p.x, p.y, p.radius, p.radius, p.vx * dt, p.vy * dt)
        p.x = r.x
        p.y = r.y
        if (r.hitX) p.vx = 0f
        if (r.hitY) p.vy = 0f
        p.moving = hypot(p.vx, p.vy) > 5f
        // Shield and aim follow where you are steering, not where momentum is carrying you.
        val want = desired.length()
        if (want > 1f) {
            p.aimX = desired.x / want
            p.aimY = desired.y / want
            if (abs(desired.x) > 1f) p.facingLeft = desired.x < 0f
        }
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
            if (d > tuning.attackRange + e.radius) continue
            if (d > 4f && !Movement.inArc(dirX, dirY, dx, dy, tuning.attackArcDegrees)) continue
            e.hp -= 1
            e.flash = 0.12f
            landed = true
            if (e.def.immovable) continue
            // Knockback is set for a mass of 3; heavier enemies fly less far.
            val kx = if (d > 0.01f) dx / d else dirX
            val ky = if (d > 0.01f) dy / d else dirY
            val push = tuning.knockback * (REFERENCE_MASS / e.def.mass)
            e.vx = kx * push
            e.vy = ky * push
            e.stun = 0.25f
            e.state = EnemyState.REST
            e.timer = 0.5f
        }
        if (landed) {
            hitstop = tuning.hitstop
            shake = max(shake, tuning.screenShake)
        }
    }

    private fun nearestEnemy(maxDist: Float): Enemy? =
        enemies.minByOrNull { hypot(it.x - player.x, it.y - player.y) - it.radius }
            ?.takeIf { hypot(it.x - player.x, it.y - player.y) - it.radius <= maxDist }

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
            val r = Physics.move(map, e.x, e.y, e.radius, e.radius, e.vx * dt, e.vy * dt)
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
                if (d - e.radius < CHARGE_TRIGGER) {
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

    /**
     * Player vs enemy bumps. Momentum is traded by mass (see [Collisions]). Touching only
     * hurts when the enemy is moving into the player faster than aggressionSpeed, and the
     * shield turns that into a bouncy block instead.
     */
    private fun handleContacts() {
        val p = player
        for (e in enemies) {
            var dx = p.x - e.x
            var dy = p.y - e.y
            var d = hypot(dx, dy)
            val minDist = p.radius + e.radius
            if (d >= minDist) continue
            if (d < 0.01f) {
                dx = 1f
                dy = 0f
                d = 1f
            }
            val nx = dx / d
            val ny = dy / d

            // How fast the enemy is driving into the player, before the bump changes anything.
            val enemyApproach = e.vx * nx + e.vy * ny
            val attacking = enemyApproach > tuning.aggressionSpeed
            val blocked = shieldBlocks(-nx, -ny)
            val restitution = if (blocked) tuning.shieldBounce else tuning.bumpRestitution

            val pVxBefore = p.vx
            val pVyBefore = p.vy
            val impulse = Collisions.resolve(p, e, nx, ny, restitution)

            // Push apart so they don't overlap, the lighter one moving more.
            val (pShare, eShare) = Collisions.separationShares(p, e)
            val overlap = minDist - d
            if (pShare > 0f) {
                val r = Physics.move(map, p.x, p.y, p.radius, p.radius, nx * overlap * pShare, ny * overlap * pShare)
                p.x = r.x
                p.y = r.y
            }
            if (eShare > 0f) {
                val r = Physics.move(map, e.x, e.y, e.radius, e.radius, -nx * overlap * eShare, -ny * overlap * eShare)
                e.x = r.x
                e.y = r.y
            }

            if (impulse > 0f) {
                // Enemies keep the momentum they were given instead of steering it away.
                if (e.invMass > 0f && impulse * e.invMass > 15f) {
                    e.stun = max(e.stun, 0.2f)
                    if (e.state == EnemyState.DASH) {
                        e.state = EnemyState.REST
                        e.timer = REST_TIME
                    }
                }
                val kick = hypot(p.vx - pVxBefore, p.vy - pVyBefore)
                if (kick > 40f) p.stagger = max(p.stagger, tuning.staggerTime)
            }

            if (attacking) {
                if (blocked) {
                    p.shieldFlash = 0.15f
                    shake = max(shake, 1f)
                } else if (p.invulnerable <= 0f) {
                    p.hp -= 1
                    p.invulnerable = INVULN_TIME
                    shake = max(shake, 3f)
                    if (p.hp <= 0) {
                        respawnPlayer()
                        return
                    }
                }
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
        p.stagger = 0f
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
        val def = pickDef()
        repeat(60) {
            val idx = cells[rng.nextInt(cells.size)]
            val x = cellCenter(idx % map.width)
            val y = cellCenter(idx / map.width)
            val farEnough = hypot(x - player.x, y - player.y) > MIN_SPAWN_DIST
            if (farEnough && !Physics.overlaps(map, x, y, def.radius, def.radius)) {
                enemies += Enemy(def, x, y)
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
        const val PLAYER_RADIUS = 5f
        const val REFERENCE_MASS = 3f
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

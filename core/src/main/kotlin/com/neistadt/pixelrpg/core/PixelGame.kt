package com.neistadt.pixelrpg.core

import com.badlogic.gdx.ApplicationAdapter
import com.badlogic.gdx.Gdx
import com.badlogic.gdx.Input
import com.badlogic.gdx.InputAdapter
import com.badlogic.gdx.graphics.Color
import com.badlogic.gdx.graphics.GL20
import com.badlogic.gdx.graphics.OrthographicCamera
import com.badlogic.gdx.graphics.Texture
import com.badlogic.gdx.graphics.g2d.SpriteBatch
import com.badlogic.gdx.graphics.glutils.HdpiUtils
import com.badlogic.gdx.graphics.glutils.ShaderProgram
import com.badlogic.gdx.graphics.glutils.ShapeRenderer
import com.badlogic.gdx.utils.ScreenUtils
import com.badlogic.gdx.utils.TimeUtils
import com.neistadt.pixelrpg.core.game.ActionSide
import com.neistadt.pixelrpg.core.game.ControlsLayout
import com.neistadt.pixelrpg.core.game.DungeonGenerator
import com.neistadt.pixelrpg.core.game.Enemy
import com.neistadt.pixelrpg.core.game.EnemyState
import com.neistadt.pixelrpg.core.game.Physics
import com.neistadt.pixelrpg.core.game.Slash
import com.neistadt.pixelrpg.core.game.Steering
import com.neistadt.pixelrpg.core.game.SteeringMode
import com.neistadt.pixelrpg.core.game.TileMap
import com.neistadt.pixelrpg.core.game.Tuning
import com.neistadt.pixelrpg.core.game.World
import kotlin.math.atan2
import kotlin.math.ceil
import kotlin.math.cos
import kotlin.math.floor
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt
import kotlin.math.sin
import kotlin.random.Random

/**
 * The game: a camera-following dungeon with two-thumb controls.
 * Movement thumb: touch anywhere in the play area and the hero runs toward it.
 * Action thumb: the attack button in the action zone, usable while moving.
 */
class PixelGame : ApplicationAdapter() {

    lateinit var tuningStore: TuningStore
        private set
    lateinit var settings: Settings
        private set
    val tuning: Tuning get() = tuningStore.current

    /** True once create() has run; platform UI (like the tuning panel) waits for this. */
    @Volatile
    var ready = false
        private set

    private lateinit var assets: GameAssets
    private lateinit var world: World
    private lateinit var batch: SpriteBatch
    private lateinit var shapes: ShapeRenderer
    private var flashShader: ShaderProgram? = null

    private val worldCamera = OrthographicCamera()
    private val uiCamera = OrthographicCamera()
    private var layout = ControlsLayout.compute(1, 1, ActionSide.LEFT)
    private var scale = 2
    private var screenW = 1
    private var screenH = 1

    private var tileKinds = ByteArray(0)
    private var tileKindsFor: TileMap? = null

    private var baseCamX = 0f
    private var baseCamY = 0f
    private val shakeRng = Random(7)
    private val touch = TouchInput()

    override fun create() {
        tuningStore = TuningStore(Gdx.files.internal("tuning/defaults.json").readString("UTF-8"))
        settings = Settings()
        assets = GameAssets()
        batch = SpriteBatch()
        shapes = ShapeRenderer()
        ShaderProgram.pedantic = false
        flashShader = ShaderProgram(
            Gdx.files.internal("shaders/flash.vert"),
            Gdx.files.internal("shaders/flash.frag"),
        ).let { shader ->
            if (shader.isCompiled) {
                shader
            } else {
                Gdx.app.error("PixelGame", "Flash shader failed: ${shader.log}")
                shader.dispose()
                null
            }
        }
        val seed = TimeUtils.millis()
        world = World(DungeonGenerator.generate(MAP_SIZE, MAP_SIZE, seed), tuning, assets.enemyDefs, seed)
        Gdx.input.inputProcessor = touch
        resize(Gdx.graphics.width, Gdx.graphics.height)
        ready = true
    }

    override fun resize(width: Int, height: Int) {
        screenW = max(1, width)
        screenH = max(1, height)
        relayout()
    }

    /** Recomputes the screen split. Call on the game thread (Gdx.app.postRunnable). */
    fun relayout() {
        layout = ControlsLayout.compute(screenW, screenH, settings.actionSide)
        // Whole-number pixel scale so every art pixel is the same size: about 9 tiles across the short side.
        scale = max(2, min(layout.play.width, layout.play.height) / (Physics.TILE * 9))
        worldCamera.setToOrtho(false, screenW / scale.toFloat(), screenH / scale.toFloat())
        uiCamera.setToOrtho(false, screenW.toFloat(), screenH.toFloat())
    }

    /** Generates a fresh dungeon. Call on the game thread. */
    fun newMap() {
        world.regenerate(DungeonGenerator.generate(MAP_SIZE, MAP_SIZE, TimeUtils.millis()))
    }

    override fun render() {
        val dt = min(Gdx.graphics.deltaTime, 0.05f)
        updateCameraBase()
        updateMoveTarget()
        world.update(dt)
        updateCameraBase()

        ScreenUtils.clear(OUTLINE)
        renderWorld()
        renderUi()
    }

    /**
     * Camera position that puts the hero at the play area's center, shifted away from the
     * movement thumb by the camera-offset tuning.
     */
    private fun updateCameraBase() {
        val play = layout.play
        val offset = tuning.cameraOffset
        val heroX: Float
        val heroY: Float
        if (layout.portrait) {
            heroX = play.centerX.toFloat()
            heroY = play.centerY - offset * play.height
        } else {
            val shift = offset * play.width
            heroX = play.centerX + if (settings.actionSide == ActionSide.LEFT) -shift else shift
            heroY = play.centerY.toFloat()
        }
        baseCamX = world.cameraX + (screenW / 2f - heroX) / scale
        baseCamY = world.cameraY + (screenH / 2f - (screenH - heroY)) / scale
    }

    private fun updateMoveTarget() {
        if (touch.movePointer < 0) {
            world.moveTargetX = null
            world.moveTargetY = null
            return
        }
        val p = world.player
        val shortSide = min(screenW, screenH).toFloat()
        when (SteeringMode.fromId(tuning.steeringMode)) {
            SteeringMode.POINT -> {
                world.moveTargetX = baseCamX + (touch.moveX - screenW / 2f) / scale
                world.moveTargetY = baseCamY + (screenH / 2f - touch.moveY) / scale
            }
            SteeringMode.TRACKPAD -> {
                val off = Steering.padOffset(
                    touch.moveX, touch.moveY, layout.homeX.toFloat(), layout.homeY.toFloat(),
                    tuning.trackpadSize * shortSide, tuning.fullSpeedDistance,
                )
                world.moveTargetX = p.x + off.x
                world.moveTargetY = p.y + off.y
            }
            SteeringMode.DRAG -> {
                val off = Steering.padOffset(
                    touch.moveX, touch.moveY, touch.anchorX, touch.anchorY,
                    tuning.dragSize * shortSide, tuning.fullSpeedDistance,
                )
                world.moveTargetX = p.x + off.x
                world.moveTargetY = p.y + off.y
            }
        }
    }

    // ---------------------------------------------------------------- world

    private fun renderWorld() {
        val shakeX = if (world.shake > 0f) (shakeRng.nextFloat() * 2f - 1f) * world.shake else 0f
        val shakeY = if (world.shake > 0f) (shakeRng.nextFloat() * 2f - 1f) * world.shake else 0f
        // Snap to whole screen pixels so art pixels never land between screen pixels.
        val oddX = if (screenW % 2 == 1) 0.5f / scale else 0f
        val oddY = if (screenH % 2 == 1) 0.5f / scale else 0f
        val camX = ((baseCamX + shakeX) * scale).roundToInt() / scale.toFloat() + oddX
        val camY = ((baseCamY + shakeY) * scale).roundToInt() / scale.toFloat() + oddY
        worldCamera.position.set(camX, camY, 0f)
        worldCamera.update()

        val play = layout.play
        Gdx.gl.glEnable(GL20.GL_SCISSOR_TEST)
        HdpiUtils.glScissor(play.left, screenH - play.bottom, play.width, play.height)

        batch.projectionMatrix = worldCamera.combined
        batch.begin()
        drawTiles(camX, camY)
        drawEntities()
        drawSlashes()
        batch.end()

        if (tuning.showDebugOverlay) drawDebugOverlay()
        Gdx.gl.glDisable(GL20.GL_SCISSOR_TEST)
    }

    private fun drawTiles(camX: Float, camY: Float) {
        val map = world.map
        if (tileKindsFor !== map) {
            tileKinds = ByteArray(map.width * map.height) { i ->
                val tx = i % map.width
                val ty = i / map.width
                when {
                    !map.isSolid(tx, ty) -> FLOOR
                    map.touchesFloor(tx, ty) -> WALL
                    else -> VOID
                }
            }
            tileKindsFor = map
        }
        val t = Physics.TILE.toFloat()
        val halfW = worldCamera.viewportWidth / 2f
        val halfH = worldCamera.viewportHeight / 2f
        val x0 = max(0, floor((camX - halfW) / t).toInt() - 1)
        val x1 = min(map.width - 1, ceil((camX + halfW) / t).toInt() + 1)
        val y0 = max(0, floor((camY - halfH) / t).toInt() - 1)
        val y1 = min(map.height - 1, ceil((camY + halfH) / t).toInt() + 1)
        for (ty in y0..y1) {
            for (tx in x0..x1) {
                val tex = when (tileKinds[ty * map.width + tx]) {
                    FLOOR -> assets.floor
                    WALL -> assets.wall
                    else -> null
                } ?: continue
                batch.draw(tex, tx * t, ty * t)
            }
        }
    }

    private fun drawEntities() {
        val p = world.player
        // Draw back to front: higher y is farther away (y points up).
        val sorted = world.enemies.sortedByDescending { it.y }
        var playerDrawn = false
        for (e in sorted) {
            if (!playerDrawn && e.y < p.y) {
                drawPlayer()
                playerDrawn = true
            }
            drawEnemy(e)
        }
        if (!playerDrawn) drawPlayer()
    }

    private fun drawPlayer() {
        val p = world.player
        if (p.invulnerable > 0f && (world.time * 12f).toInt() % 2 == 0) return
        val bob = if (p.moving && (world.time * 8f).toInt() % 2 == 0) 1f else 0f
        drawSprite(assets.hero, p.x, p.y + bob, p.facingLeft, flash = false)
    }

    private fun drawEnemy(e: Enemy) {
        val tex = assets.enemyTextures[e.def.id] ?: return
        val windupBlink = e.state == EnemyState.WINDUP && (world.time * 16f).toInt() % 2 == 0
        drawSprite(tex, e.x, e.y, e.facingLeft, flash = e.flash > 0f || windupBlink)
    }

    private fun drawSprite(tex: Texture, x: Float, y: Float, flipX: Boolean, flash: Boolean) {
        val left = floor(x - tex.width / 2f)
        val bottom = floor(y - tex.height / 2f)
        val shader = flashShader
        if (flash && shader != null) batch.shader = shader
        batch.draw(tex, left, bottom, tex.width.toFloat(), tex.height.toFloat(), 0, 0, tex.width, tex.height, flipX, false)
        if (flash && shader != null) batch.shader = null
    }

    /** The swing: chunky pixels along an arc, fading out. */
    private fun drawSlashes() {
        for (s in world.slashes) {
            val alpha = 1f - s.age / Slash.DURATION
            batch.setColor(1f, 1f, 1f, alpha)
            val base = atan2(s.dirY, s.dirX)
            val half = Math.toRadians(s.arcDegrees / 2.0).toFloat()
            val steps = max(3, (s.arcDegrees / 8f).toInt())
            for (i in 0..steps) {
                val a = base - half + 2f * half * i / steps
                for (rr in RADII) {
                    val r = s.range * rr
                    batch.draw(assets.white, floor(s.x + cos(a) * r), floor(s.y + sin(a) * r), 1f, 1f)
                }
            }
        }
        batch.color = Color.WHITE
    }

    /** Shows the movement math: line to the finger, dead zone, full-speed ring, attack reach. */
    private fun drawDebugOverlay() {
        val p = world.player
        shapes.projectionMatrix = worldCamera.combined
        shapes.begin(ShapeRenderer.ShapeType.Line)
        shapes.color = DEBUG
        val tx = world.moveTargetX
        val ty = world.moveTargetY
        if (tx != null && ty != null) shapes.line(p.x, p.y, tx, ty)
        shapes.circle(p.x, p.y, tuning.deadZone, 24)
        shapes.color = MUTED
        if (tuning.proportionalSpeed) shapes.circle(p.x, p.y, tuning.fullSpeedDistance, 32)
        shapes.color = SHADOW
        shapes.circle(p.x, p.y, tuning.attackRange, 24)
        shapes.end()
    }

    // ---------------------------------------------------------------- UI

    private fun renderUi() {
        val a = layout.action
        val u = max(2, min(screenW, screenH) / 180).toFloat()
        val buttonY = (screenH - layout.buttonY).toFloat()
        val r = layout.buttonRadius.toFloat()

        shapes.projectionMatrix = uiCamera.combined
        shapes.begin(ShapeRenderer.ShapeType.Filled)
        shapes.color = PANEL
        shapes.rect(a.left.toFloat(), (screenH - a.bottom).toFloat(), a.width.toFloat(), a.height.toFloat())
        shapes.color = MUTED
        when {
            layout.portrait -> shapes.rect(a.left.toFloat(), (screenH - a.top).toFloat() - u, a.width.toFloat(), u)
            a.left == 0 -> shapes.rect(a.right - u, 0f, u, screenH.toFloat())
            else -> shapes.rect(a.left.toFloat(), 0f, u, screenH.toFloat())
        }
        shapes.circle(layout.buttonX.toFloat(), buttonY, r, 48)
        shapes.color = when {
            touch.buttonPointer >= 0 -> GOLD
            world.player.cooldown > 0f -> SHADOW_DIM
            else -> SHADOW
        }
        shapes.circle(layout.buttonX.toFloat(), buttonY, r - u * 2f, 48)
        shapes.end()
        if (tuning.showDebugOverlay) drawSteeringGuide()

        batch.projectionMatrix = uiCamera.combined
        batch.begin()
        val labelScale = max(2f, floor(r / 10f))
        val label = "ATK"
        batch.color = if (touch.buttonPointer >= 0) OUTLINE else WHITE
        PixelText.draw(
            batch, assets.white, assets.font, label,
            layout.buttonX - PixelText.width(assets.font, label) * labelScale / 2f,
            buttonY + assets.font.height * labelScale / 2f,
            labelScale,
        )
        val p = world.player
        batch.color = WHITE
        PixelText.draw(
            batch, assets.white, assets.font, "HP ${p.hp}/${p.maxHp}",
            layout.play.left + u * 4f, (screenH - layout.play.top) - u * 4f, u * 2f,
        )
        batch.color = Color.WHITE
        batch.end()
    }

    /** Debug only: shows the trackpad or drag circle so you can learn where full speed is. */
    private fun drawSteeringGuide() {
        val mode = SteeringMode.fromId(tuning.steeringMode)
        if (mode == SteeringMode.POINT) return
        val shortSide = min(screenW, screenH).toFloat()
        val (cx, cy, radius) = when (mode) {
            SteeringMode.TRACKPAD -> Triple(layout.homeX.toFloat(), layout.homeY.toFloat(), tuning.trackpadSize * shortSide)
            else -> {
                if (touch.movePointer < 0) return
                Triple(touch.anchorX, touch.anchorY, tuning.dragSize * shortSide)
            }
        }
        shapes.begin(ShapeRenderer.ShapeType.Line)
        shapes.color = DEBUG
        shapes.circle(cx, screenH - cy, radius, 48)
        shapes.circle(cx, screenH - cy, 4f, 12)
        if (touch.movePointer >= 0) shapes.line(cx, screenH - cy, touch.moveX, screenH - touch.moveY)
        shapes.end()
    }

    override fun dispose() {
        batch.dispose()
        shapes.dispose()
        flashShader?.dispose()
        assets.dispose()
    }

    // ---------------------------------------------------------------- input

    /**
     * Multi-touch: the first finger that lands in the play area steers; a finger on the
     * attack button attacks. Both work at the same time. Desktop: mouse steers, Space attacks.
     */
    private inner class TouchInput : InputAdapter() {
        var movePointer = -1
        var moveX = 0f
        var moveY = 0f
        var anchorX = 0f
        var anchorY = 0f
        var buttonPointer = -1

        override fun touchDown(screenX: Int, screenY: Int, pointer: Int, button: Int): Boolean {
            val x = screenX.toFloat()
            val y = screenY.toFloat()
            if (layout.action.contains(x, y)) {
                if (layout.hitsButton(x, y)) {
                    buttonPointer = pointer
                    attack()
                }
            } else if (movePointer < 0) {
                movePointer = pointer
                moveX = x
                moveY = y
                anchorX = x
                anchorY = y
            }
            return true
        }

        override fun touchDragged(screenX: Int, screenY: Int, pointer: Int): Boolean {
            if (pointer == movePointer) {
                moveX = screenX.toFloat()
                moveY = screenY.toFloat()
            }
            return true
        }

        override fun touchUp(screenX: Int, screenY: Int, pointer: Int, button: Int): Boolean {
            release(pointer)
            return true
        }

        override fun touchCancelled(screenX: Int, screenY: Int, pointer: Int, button: Int): Boolean {
            release(pointer)
            return true
        }

        override fun keyDown(keycode: Int): Boolean {
            if (keycode == Input.Keys.SPACE || keycode == Input.Keys.J) {
                attack()
                return true
            }
            return false
        }

        private fun attack() {
            world.queueAttack()
            if (settings.haptics) Gdx.input.vibrate(12)
        }

        private fun release(pointer: Int) {
            if (pointer == movePointer) movePointer = -1
            if (pointer == buttonPointer) buttonPointer = -1
        }
    }

    private companion object {
        const val MAP_SIZE = 96
        const val VOID: Byte = 0
        const val FLOOR: Byte = 1
        const val WALL: Byte = 2
        val RADII = floatArrayOf(0.55f, 0.8f, 1f)

        // Sweetie 16 palette.
        val OUTLINE: Color = Color.valueOf("1A1C2C")
        val PANEL: Color = Color.valueOf("222436")
        val MUTED: Color = Color.valueOf("566C86")
        val GOLD: Color = Color.valueOf("FFCD75")
        val SHADOW: Color = Color.valueOf("B13E53")
        val SHADOW_DIM: Color = Color.valueOf("5D275D")
        val WHITE: Color = Color.valueOf("F4F4F4")
        val DEBUG: Color = Color.valueOf("73EFF7")
    }
}

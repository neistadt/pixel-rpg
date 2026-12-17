package com.neistadt.pixelrpg

import android.annotation.SuppressLint
import android.content.Context
import android.graphics.Color
import android.util.TypedValue
import android.widget.Button
import android.view.View
import android.widget.LinearLayout
import android.widget.RadioButton
import android.widget.RadioGroup
import android.widget.ScrollView
import android.widget.SeekBar
import android.widget.Switch
import android.widget.TextView
import com.badlogic.gdx.Gdx
import com.neistadt.pixelrpg.core.PixelGame
import com.neistadt.pixelrpg.core.game.ActionSide
import com.neistadt.pixelrpg.core.game.SteeringMode
import java.util.Locale
import kotlin.math.roundToInt

/**
 * Dev-only tuning panel (native Android views over the game). Values apply live and are
 * saved on the device. Game-thread work (save, relayout, new map) goes through postRunnable.
 */
@SuppressLint("ViewConstructor", "UseSwitchCompatOrMaterialCode", "SetTextI18n")
class DebugPanel(
    context: Context,
    private val game: PixelGame,
    private val onClose: () -> Unit,
) : ScrollView(context) {

    private val pad = dp(16)

    init {
        setBackgroundColor(0xEE1A1C2C.toInt())
        build()
    }

    private fun build() {
        removeAllViews()
        val col = LinearLayout(context).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(pad, dp(56), pad, pad)
        }
        addView(col)
        val t = game.tuning
        val settings = game.settings

        col.addView(header("Steering"))
        modePicker(col, t.steeringMode) { t.steeringMode = it }
        slider(col, "Trackpad size", 0.05f, 0.3f, 0.01f, { t.trackpadSize }) { t.trackpadSize = it }
        slider(col, "Drag distance for full speed", 0.03f, 0.2f, 0.01f, { t.dragSize }) { t.dragSize = it }
        slider(col, "Camera offset (hero away from thumb)", 0f, 0.35f, 0.01f, { t.cameraOffset }) { t.cameraOffset = it }

        col.addView(header("Movement"))
        slider(col, "Move speed", 30f, 200f, 5f, { t.moveSpeed }) { t.moveSpeed = it }
        slider(col, "Acceleration (0 = instant)", 0f, 3000f, 50f, { t.acceleration }) { t.acceleration = it }
        slider(col, "Dead zone", 0f, 32f, 1f, { t.deadZone }) { t.deadZone = it }
        slider(col, "Full-speed distance", 8f, 120f, 4f, { t.fullSpeedDistance }) { t.fullSpeedDistance = it }
        toggle(col, "Speed scales with finger distance", t.proportionalSpeed) { t.proportionalSpeed = it }

        col.addView(header("Combat"))
        slider(col, "Attack cooldown (s)", 0.1f, 1f, 0.05f, { t.attackCooldown }) { t.attackCooldown = it }
        slider(col, "Attack range", 10f, 48f, 1f, { t.attackRange }) { t.attackRange = it }
        slider(col, "Attack arc (degrees)", 30f, 360f, 10f, { t.attackArcDegrees }) { t.attackArcDegrees = it }
        toggle(col, "Auto-aim at nearest enemy", t.autoAim) { t.autoAim = it }

        col.addView(header("Shield and weight"))
        toggle(col, "Shield (faces where you steer)", t.shieldEnabled) { t.shieldEnabled = it }
        slider(col, "Shield arc (degrees)", 30f, 240f, 10f, { t.shieldArcDegrees }) { t.shieldArcDegrees = it }
        slider(col, "Shield bounce", 0f, 1.5f, 0.05f, { t.shieldBounce }) { t.shieldBounce = it }
        slider(col, "Bump bounce", 0f, 1f, 0.05f, { t.bumpRestitution }) { t.bumpRestitution = it }
        slider(col, "Player mass", 0.5f, 12f, 0.5f, { t.playerMass }) { t.playerMass = it }
        slider(col, "Aggression speed (contact hurts above)", 0f, 120f, 5f, { t.aggressionSpeed }) { t.aggressionSpeed = it }
        slider(col, "Stagger after knockback (s)", 0f, 0.6f, 0.05f, { t.staggerTime }) { t.staggerTime = it }

        col.addView(header("Juice"))
        slider(col, "Hitstop (s)", 0f, 0.2f, 0.01f, { t.hitstop }) { t.hitstop = it }
        slider(col, "Screen shake", 0f, 6f, 0.5f, { t.screenShake }) { t.screenShake = it }
        slider(col, "Knockback", 0f, 400f, 10f, { t.knockback }) { t.knockback = it }

        col.addView(header("World"))
        slider(col, "Enemy count", 0f, 40f, 1f, { t.enemyCount.toFloat() }) { t.enemyCount = it.roundToInt() }
        toggle(col, "Show debug overlay", t.showDebugOverlay) { t.showDebugOverlay = it }

        col.addView(header("Settings"))
        toggle(col, "Attack button on the left (left-handed)", settings.actionSide == ActionSide.LEFT) {
            settings.actionSide = if (it) ActionSide.LEFT else ActionSide.RIGHT
            Gdx.app.postRunnable { game.relayout() }
        }
        toggle(col, "Vibrate on attack", settings.haptics) { settings.haptics = it }

        val buttons = LinearLayout(context).apply { orientation = LinearLayout.HORIZONTAL }
        buttons.addView(button("New map") { Gdx.app.postRunnable { game.newMap() } })
        buttons.addView(button("Reset tuning") {
            t.copyFrom(game.tuningStore.defaults)
            Gdx.app.postRunnable { game.tuningStore.save() }
            build()
        })
        buttons.addView(button("Close") { onClose() })
        col.addView(buttons)
    }

    private fun slider(
        parent: LinearLayout,
        name: String,
        min: Float,
        max: Float,
        step: Float,
        get: () -> Float,
        set: (Float) -> Unit,
    ) {
        val steps = ((max - min) / step).roundToInt()
        val label = text("$name: ${format(get(), step)}")
        val bar = SeekBar(context).apply {
            this.max = steps
            progress = ((get() - min) / step).roundToInt().coerceIn(0, steps)
            setOnSeekBarChangeListener(object : SeekBar.OnSeekBarChangeListener {
                override fun onProgressChanged(seekBar: SeekBar, progress: Int, fromUser: Boolean) {
                    if (!fromUser) return
                    val value = min + progress * step
                    set(value)
                    label.text = "$name: ${format(value, step)}"
                }

                override fun onStartTrackingTouch(seekBar: SeekBar) = Unit

                override fun onStopTrackingTouch(seekBar: SeekBar) {
                    Gdx.app.postRunnable { game.tuningStore.save() }
                }
            })
        }
        parent.addView(label)
        parent.addView(bar)
    }

    private fun modePicker(parent: LinearLayout, current: String, set: (String) -> Unit) {
        val group = RadioGroup(context).apply { orientation = RadioGroup.VERTICAL }
        val modes = listOf(
            SteeringMode.POINT to "Point: run toward your thumb",
            SteeringMode.TRACKPAD to "Trackpad: thumb offset from its home spot",
            SteeringMode.DRAG to "Drag: thumb offset from where it touched",
        )
        modes.forEach { (mode, label) ->
            val rb = RadioButton(context).apply {
                id = View.generateViewId()
                text = label
                tag = mode.id
                setTextColor(Color.WHITE)
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 15f)
            }
            group.addView(rb)
            if (mode.id == SteeringMode.fromId(current).id) rb.isChecked = true
        }
        group.setOnCheckedChangeListener { g, checkedId ->
            val id = g.findViewById<RadioButton>(checkedId)?.tag as? String ?: return@setOnCheckedChangeListener
            set(id)
            Gdx.app.postRunnable { game.tuningStore.save() }
        }
        parent.addView(group)
    }

    private fun toggle(parent: LinearLayout, name: String, initial: Boolean, set: (Boolean) -> Unit) {
        val sw = Switch(context).apply {
            text = name
            isChecked = initial
            setTextColor(Color.WHITE)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 15f)
            setPadding(0, dp(8), 0, dp(8))
            setOnCheckedChangeListener { _, checked ->
                set(checked)
                Gdx.app.postRunnable { game.tuningStore.save() }
            }
        }
        parent.addView(sw)
    }

    private fun header(title: String) = TextView(context).apply {
        text = title.uppercase(Locale.US)
        setTextColor(0xFFFFCD75.toInt())
        setTextSize(TypedValue.COMPLEX_UNIT_SP, 13f)
        setPadding(0, dp(16), 0, dp(4))
    }

    private fun text(value: String) = TextView(context).apply {
        text = value
        setTextColor(Color.WHITE)
        setTextSize(TypedValue.COMPLEX_UNIT_SP, 15f)
    }

    private fun button(label: String, onClick: () -> Unit) = Button(context).apply {
        text = label
        setOnClickListener { onClick() }
    }

    private fun format(value: Float, step: Float) =
        if (step >= 1f) value.roundToInt().toString() else String.format(Locale.US, "%.2f", value)

    private fun dp(v: Int) = (v * resources.displayMetrics.density).roundToInt()
}

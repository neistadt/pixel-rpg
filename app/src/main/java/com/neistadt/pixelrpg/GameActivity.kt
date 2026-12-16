package com.neistadt.pixelrpg

import android.os.Bundle
import android.view.Gravity
import android.view.View
import android.widget.Button
import android.widget.FrameLayout
import com.badlogic.gdx.backends.android.AndroidApplication
import com.badlogic.gdx.backends.android.AndroidApplicationConfiguration
import com.neistadt.pixelrpg.core.PixelGame

/** Hosts the libGDX game, with a native tuning panel on top for dev builds. */
class GameActivity : AndroidApplication() {

    private val game = PixelGame()
    private var panel: DebugPanel? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val config = AndroidApplicationConfiguration().apply {
            useImmersiveMode = true
            useWakelock = true
            useAccelerometer = false
            useCompass = false
        }
        val gameView = initializeForView(game, config)

        val root = FrameLayout(this)
        root.addView(gameView)

        val tuneButton = Button(this).apply {
            text = "TUNE"
            alpha = 0.6f
            setOnClickListener { togglePanel(root) }
        }
        root.addView(
            tuneButton,
            FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.WRAP_CONTENT,
                FrameLayout.LayoutParams.WRAP_CONTENT,
                Gravity.TOP or Gravity.CENTER_HORIZONTAL,
            ),
        )
        setContentView(root)
    }

    private fun togglePanel(root: FrameLayout) {
        if (!game.ready) return
        val existing = panel
        if (existing != null) {
            existing.visibility = if (existing.visibility == View.VISIBLE) View.GONE else View.VISIBLE
            return
        }
        val created = DebugPanel(this, game) { panel?.visibility = View.GONE }
        // Below the TUNE button so it stays tappable.
        root.addView(created, root.childCount - 1, FrameLayout.LayoutParams(
            FrameLayout.LayoutParams.MATCH_PARENT,
            FrameLayout.LayoutParams.MATCH_PARENT,
        ))
        panel = created
    }
}

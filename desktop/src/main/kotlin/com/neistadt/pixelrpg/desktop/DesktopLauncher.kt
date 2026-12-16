package com.neistadt.pixelrpg.desktop

import com.badlogic.gdx.backends.lwjgl3.Lwjgl3Application
import com.badlogic.gdx.backends.lwjgl3.Lwjgl3ApplicationConfiguration
import com.neistadt.pixelrpg.core.PixelGame

fun main() {
    val config = Lwjgl3ApplicationConfiguration().apply {
        setTitle("Pixel RPG (desktop)")
        setWindowedMode(1280, 720)
        useVsync(true)
        setForegroundFPS(60)
    }
    Lwjgl3Application(PixelGame(), config)
}

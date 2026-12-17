package com.neistadt.pixelrpg.core.content

import com.badlogic.gdx.utils.JsonReader
import com.neistadt.pixelrpg.core.assets.PixelAssets

enum class Behavior { WANDER, CHARGE }

/** An enemy type defined as data (content/enemies.json). Palette overrides make recolored variants. */
data class EnemyDef(
    val id: String,
    val name: String,
    val spritePath: String,
    val paletteOverride: Map<Char, Int>,
    val hp: Int,
    val speed: Float,
    val behavior: Behavior,
    val chargeSpeed: Float,
    /** Spawn weight: how often this enemy appears relative to others. */
    val weight: Int,
    /** Physical mass for collisions. Ignored when [immovable]. */
    val mass: Float,
    /** Never pushed by anything; the player rebounds off it instead. */
    val immovable: Boolean,
    /** Collision radius in world px. */
    val radius: Float,
    /** Whole-number sprite scale, so big enemies look big. */
    val scale: Int,
) {
    val invMass: Float get() = if (immovable) 0f else 1f / mass
}

object EnemyDefs {
    fun parse(json: String): List<EnemyDef> {
        val root = JsonReader().parse(json)
        return root.get("enemies").map { e ->
            val def = EnemyDef(
                id = e.getString("id"),
                name = e.getString("name"),
                spritePath = e.getString("sprite"),
                paletteOverride = PixelAssets.parsePalette(e.get("palette")),
                hp = e.getInt("hp"),
                speed = e.getFloat("speed"),
                behavior = Behavior.valueOf(e.getString("behavior").uppercase()),
                chargeSpeed = e.getFloat("chargeSpeed", 0f),
                weight = e.getInt("weight", 1),
                mass = e.getFloat("mass", 2f),
                immovable = e.getBoolean("immovable", false),
                radius = e.getFloat("radius", 6f),
                scale = e.getInt("scale", 1),
            )
            require(def.hp > 0 && def.weight > 0) { "Enemy '${def.id}' needs hp and weight above 0" }
            require(def.immovable || def.mass > 0f) { "Enemy '${def.id}' needs mass above 0 or immovable" }
            require(def.radius > 0f && def.scale >= 1) { "Enemy '${def.id}' needs radius and scale" }
            require(def.behavior != Behavior.CHARGE || def.chargeSpeed > 0f) {
                "Charging enemy '${def.id}' needs chargeSpeed"
            }
            def
        }
    }
}

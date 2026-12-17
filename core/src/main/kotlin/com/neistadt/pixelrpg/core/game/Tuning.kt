package com.neistadt.pixelrpg.core.game

import com.badlogic.gdx.utils.JsonReader

/**
 * Feel-tuning values. Defaults live in assets/tuning/defaults.json; changes made in the
 * debug panel are saved on the device. Distances are in world pixels (16 per tile).
 */
data class Tuning(
    var moveSpeed: Float,
    var acceleration: Float,
    var deadZone: Float,
    var fullSpeedDistance: Float,
    var proportionalSpeed: Boolean,
    var attackCooldown: Float,
    var attackRange: Float,
    var attackArcDegrees: Float,
    var autoAim: Boolean,
    var hitstop: Float,
    var screenShake: Float,
    var knockback: Float,
    var enemyCount: Int,
    var showDebugOverlay: Boolean,
    /** "point", "trackpad" or "drag". See [SteeringMode]. */
    var steeringMode: String,
    /** Trackpad radius as a fraction of the screen's short side. */
    var trackpadSize: Float,
    /** Drag distance for full speed, as a fraction of the screen's short side. */
    var dragSize: Float,
    /** Shifts the hero up the screen, away from the thumbs, as a fraction of screen height. */
    var cameraOffset: Float,
    var shieldEnabled: Boolean,
    /** How wide the shield covers, centered on the steering direction. */
    var shieldArcDegrees: Float,
    /** Bounciness of a shield block (0 = dead stop, 1 = perfectly elastic). */
    var shieldBounce: Float,
    /** Bounciness of an ordinary body-to-body bump. */
    var bumpRestitution: Float,
    var playerMass: Float,
    /** Contact only hurts if the enemy is moving into you faster than this (world px/s). */
    var aggressionSpeed: Float,
    /** Seconds of reduced control after being knocked back. */
    var staggerTime: Float,
) {
    fun copyFrom(o: Tuning) {
        moveSpeed = o.moveSpeed
        acceleration = o.acceleration
        deadZone = o.deadZone
        fullSpeedDistance = o.fullSpeedDistance
        proportionalSpeed = o.proportionalSpeed
        attackCooldown = o.attackCooldown
        attackRange = o.attackRange
        attackArcDegrees = o.attackArcDegrees
        autoAim = o.autoAim
        hitstop = o.hitstop
        screenShake = o.screenShake
        knockback = o.knockback
        enemyCount = o.enemyCount
        showDebugOverlay = o.showDebugOverlay
        steeringMode = o.steeringMode
        trackpadSize = o.trackpadSize
        dragSize = o.dragSize
        cameraOffset = o.cameraOffset
        shieldEnabled = o.shieldEnabled
        shieldArcDegrees = o.shieldArcDegrees
        shieldBounce = o.shieldBounce
        bumpRestitution = o.bumpRestitution
        playerMass = o.playerMass
        aggressionSpeed = o.aggressionSpeed
        staggerTime = o.staggerTime
    }

    fun toJson(): String = """
        {"formatVersion":1,"moveSpeed":$moveSpeed,"acceleration":$acceleration,"deadZone":$deadZone,
        "fullSpeedDistance":$fullSpeedDistance,"proportionalSpeed":$proportionalSpeed,
        "attackCooldown":$attackCooldown,"attackRange":$attackRange,"attackArcDegrees":$attackArcDegrees,
        "autoAim":$autoAim,"hitstop":$hitstop,"screenShake":$screenShake,"knockback":$knockback,
        "enemyCount":$enemyCount,"showDebugOverlay":$showDebugOverlay,"steeringMode":"$steeringMode",
        "trackpadSize":$trackpadSize,"dragSize":$dragSize,"cameraOffset":$cameraOffset,
        "shieldEnabled":$shieldEnabled,"shieldArcDegrees":$shieldArcDegrees,"shieldBounce":$shieldBounce,
        "bumpRestitution":$bumpRestitution,"playerMass":$playerMass,"aggressionSpeed":$aggressionSpeed,
        "staggerTime":$staggerTime}
    """.trimIndent()

    companion object {
        /** With no [base], every field is required. With a base, missing fields keep the base value. */
        fun fromJson(json: String, base: Tuning? = null): Tuning {
            val r = JsonReader().parse(json)
            fun f(key: String, b: Float?) = if (b == null) r.getFloat(key) else r.getFloat(key, b)
            fun bool(key: String, b: Boolean?) = if (b == null) r.getBoolean(key) else r.getBoolean(key, b)
            fun i(key: String, b: Int?) = if (b == null) r.getInt(key) else r.getInt(key, b)
            fun str(key: String, b: String?) = if (b == null) r.getString(key) else r.getString(key, b)
            return Tuning(
                moveSpeed = f("moveSpeed", base?.moveSpeed),
                acceleration = f("acceleration", base?.acceleration),
                deadZone = f("deadZone", base?.deadZone),
                fullSpeedDistance = f("fullSpeedDistance", base?.fullSpeedDistance),
                proportionalSpeed = bool("proportionalSpeed", base?.proportionalSpeed),
                attackCooldown = f("attackCooldown", base?.attackCooldown),
                attackRange = f("attackRange", base?.attackRange),
                attackArcDegrees = f("attackArcDegrees", base?.attackArcDegrees),
                autoAim = bool("autoAim", base?.autoAim),
                hitstop = f("hitstop", base?.hitstop),
                screenShake = f("screenShake", base?.screenShake),
                knockback = f("knockback", base?.knockback),
                enemyCount = i("enemyCount", base?.enemyCount),
                showDebugOverlay = bool("showDebugOverlay", base?.showDebugOverlay),
                steeringMode = str("steeringMode", base?.steeringMode),
                trackpadSize = f("trackpadSize", base?.trackpadSize),
                dragSize = f("dragSize", base?.dragSize),
                cameraOffset = f("cameraOffset", base?.cameraOffset),
                shieldEnabled = bool("shieldEnabled", base?.shieldEnabled),
                shieldArcDegrees = f("shieldArcDegrees", base?.shieldArcDegrees),
                shieldBounce = f("shieldBounce", base?.shieldBounce),
                bumpRestitution = f("bumpRestitution", base?.bumpRestitution),
                playerMass = f("playerMass", base?.playerMass),
                aggressionSpeed = f("aggressionSpeed", base?.aggressionSpeed),
                staggerTime = f("staggerTime", base?.staggerTime),
            )
        }

        /** Bumped in defaults.json when new defaults should replace values saved on devices. */
        fun defaultsVersion(json: String): Int = JsonReader().parse(json).getInt("defaultsVersion", 1)
    }
}

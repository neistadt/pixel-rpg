import org.jetbrains.kotlin.gradle.dsl.JvmTarget

// Godot Android plugin (v2): the in-app updater, app reports, and moving in from the old app.
// Build: ./gradlew assembleRelease -> build/outputs/aar/pixel_updater-dev-release.aar and, for Google Play,
// pixel_updater-play-release.aar, which has Play do the updating. CI copies them to res://addons/pixel_updater/bin/, where the export plugin picks it up.

plugins {
    id("com.android.library") version "8.10.1"
    id("org.jetbrains.kotlin.android") version "2.1.21"
}

android {
    namespace = "com.neistadt.pixelrpg.updater"
    compileSdk = 35

    defaultConfig {
        minSdk = 24
    }

    flavorDimensions += "store"
    productFlavors {
        create("dev") { dimension = "store" }
        create("play") { dimension = "store" }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
}

kotlin {
    compilerOptions {
        jvmTarget.set(JvmTarget.JVM_17)
    }
}

dependencies {
    // Provided by the Godot app at runtime; must match the engine version in CI (GODOT_VERSION).
    compileOnly("org.godotengine:godot:4.8.0.stable")
    // Google Play's in-app updates. The export plugin adds it to the app (addons/pixel_updater/export_plugin.gd): same version there.
    "playCompileOnly"("com.google.android.play:app-update:2.1.0")
}

import org.jetbrains.kotlin.gradle.dsl.JvmTarget

// Godot Android plugin (v2) for the dev-only in-app updater.
// Build: ./gradlew assembleRelease -> build/outputs/aar/pixel_updater-release.aar
// CI copies the AAR to res://addons/pixel_updater/bin/, where the export plugin picks it up.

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
}

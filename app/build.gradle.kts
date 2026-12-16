import org.jetbrains.kotlin.gradle.dsl.JvmTarget

plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
}

// CI sets these so every build gets a higher version code and a real timestamp.
val buildNumber = (System.getenv("GITHUB_RUN_NUMBER") ?: "1").toInt()
val buildTimeMillis = System.getenv("BUILD_TIME_MILLIS")?.toLong() ?: System.currentTimeMillis()

// Permanent signing key, provided by CI from GitHub Secrets. Never committed.
val signingKeystorePath: String? = System.getenv("SIGNING_KEYSTORE_PATH")
val signingPassword: String? = System.getenv("SIGNING_PASSWORD")
val hasPermanentKey = signingKeystorePath != null && signingPassword != null

android {
    namespace = "com.neistadt.pixelrpg"
    compileSdk = 35

    defaultConfig {
        applicationId = "com.neistadt.pixelrpg"
        minSdk = 24
        targetSdk = 35
        versionCode = buildNumber
        versionName = "0.0.$buildNumber"
        buildConfigField("long", "BUILD_TIME_MILLIS", "${buildTimeMillis}L")
        buildConfigField("String", "GITHUB_REPO", "\"neistadt/pixel-rpg\"")
    }

    buildFeatures {
        buildConfig = true
    }

    signingConfigs {
        if (hasPermanentKey) {
            create("permanent") {
                storeFile = file(signingKeystorePath!!)
                storePassword = signingPassword
                keyAlias = "pixelrpg"
                keyPassword = signingPassword
            }
        }
    }

    buildTypes {
        release {
            isMinifyEnabled = false
            // Without the permanent key (local builds, PRs) fall back to debug signing.
            signingConfig = signingConfigs.getByName(if (hasPermanentKey) "permanent" else "debug")
        }
    }

    lint {
        // Prototype: don't let lint block release builds.
        checkReleaseBuilds = false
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
    testImplementation("junit:junit:4.13.2")
    // Real org.json for JVM unit tests (Android's copy is stubbed there).
    testImplementation("org.json:json:20240303")
}

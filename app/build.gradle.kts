import org.jetbrains.kotlin.gradle.dsl.JvmTarget

plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
}

val gdxVersion: String by project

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

    sourceSets {
        getByName("main") {
            // Game assets are shared with the desktop build.
            assets.srcDir("../assets")
            // libGDX native libraries, copied by copyAndroidNatives below.
            jniLibs.srcDir("libs")
        }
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

val natives: Configuration by configurations.creating

dependencies {
    implementation(project(":core"))
    implementation("com.badlogicgames.gdx:gdx-backend-android:$gdxVersion")
    natives("com.badlogicgames.gdx:gdx-platform:$gdxVersion:natives-armeabi-v7a")
    natives("com.badlogicgames.gdx:gdx-platform:$gdxVersion:natives-arm64-v8a")
    natives("com.badlogicgames.gdx:gdx-platform:$gdxVersion:natives-x86")
    natives("com.badlogicgames.gdx:gdx-platform:$gdxVersion:natives-x86_64")

    testImplementation("junit:junit:4.13.2")
    // Real org.json for JVM unit tests (Android's copy is stubbed there).
    testImplementation("org.json:json:20240303")
}

// Unpack libGDX's .so files into libs/<abi>/ so they are packaged in the APK.
val copyAndroidNatives by tasks.registering {
    val nativeJars = natives
    doFirst {
        val abis = listOf("armeabi-v7a", "arm64-v8a", "x86_64", "x86")
        nativeJars.files.forEach { jar ->
            val abi = abis.firstOrNull { jar.name.endsWith("natives-$it.jar") } ?: return@forEach
            val outDir = file("libs/$abi")
            outDir.mkdirs()
            project.copy {
                from(project.zipTree(jar))
                into(outDir)
                include("*.so")
            }
        }
    }
}

tasks.matching { it.name.contains("merge") && it.name.contains("JniLibFolders") }.configureEach {
    dependsOn(copyAndroidNatives)
}

package com.neistadt.pixelrpg

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.view.View
import android.view.WindowInsets
import android.view.WindowInsetsController
import android.view.WindowManager
import android.widget.Toast
import com.neistadt.pixelrpg.core.assets.PixelAssets
import com.neistadt.pixelrpg.update.AvailableBuild
import com.neistadt.pixelrpg.update.UpdateChecker
import com.neistadt.pixelrpg.update.UpdateInstaller
import java.io.File
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.concurrent.Executors

class MainActivity : Activity() {

    private val worker = Executors.newSingleThreadExecutor()
    private val mainThread = Handler(Looper.getMainLooper())
    private lateinit var titleView: TitleView

    private var availableBuild: AvailableBuild? = null
    private var updating = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)

        val builtAt = SimpleDateFormat("yyyy-MM-dd HH:mm", Locale.US)
            .format(Date(BuildConfig.BUILD_TIME_MILLIS))
        titleView = TitleView(
            context = this,
            font = PixelAssets.parseFont(readAsset("ui/font5x7.json")),
            sword = PixelAssets.parseSprite(readAsset("ui/title_sword.json")),
            footerText = "BUILD ${BuildConfig.VERSION_CODE} - $builtAt",
        )
        titleView.onUpdateClick = ::onUpdateTapped
        titleView.onStartClick = {
            if (!updating) startActivity(Intent(this, GameActivity::class.java))
        }
        setContentView(titleView)
    }

    override fun onResume() {
        super.onResume()
        if (!updating) checkForUpdate()
    }

    private fun readAsset(path: String) = assets.open(path).bufferedReader().use { it.readText() }

    override fun onDestroy() {
        worker.shutdownNow()
        super.onDestroy()
    }

    private fun checkForUpdate() {
        titleView.setButton("CHECKING...", false)
        worker.execute {
            val result = runCatching { UpdateChecker(BuildConfig.GITHUB_REPO).fetchLatest() }
            mainThread.post {
                result.onSuccess { latest ->
                    if (latest != null && latest.buildNumber > BuildConfig.VERSION_CODE) {
                        availableBuild = latest
                        titleView.setButton("UPDATE TO BUILD ${latest.buildNumber}", true)
                    } else {
                        availableBuild = null
                        titleView.setButton("UP TO DATE", false)
                    }
                }.onFailure {
                    availableBuild = null
                    titleView.setButton("CHECK FAILED - RETRY", true)
                }
            }
        }
    }

    private fun onUpdateTapped() {
        val build = availableBuild ?: return checkForUpdate()

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && !packageManager.canRequestPackageInstalls()) {
            Toast.makeText(this, "Allow installs from Pixel RPG, then come back and tap Update", Toast.LENGTH_LONG).show()
            startActivity(Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:$packageName")))
            return
        }

        updating = true
        titleView.setButton("DOWNLOADING...", false)
        worker.execute {
            val result = runCatching {
                val apk = UpdateInstaller.download(build, File(cacheDir, "updates"))
                UpdateInstaller.install(this, apk)
            }
            mainThread.post {
                updating = false
                result.onSuccess { titleView.setButton("INSTALLING...", false) }
                    .onFailure { titleView.setButton("UPDATE FAILED - RETRY", true) }
            }
        }
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus) hideSystemBars()
    }

    private fun hideSystemBars() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            window.insetsController?.let {
                it.hide(WindowInsets.Type.systemBars())
                it.systemBarsBehavior = WindowInsetsController.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
            }
        } else {
            @Suppress("DEPRECATION")
            window.decorView.systemUiVisibility = (
                View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY
                    or View.SYSTEM_UI_FLAG_FULLSCREEN
                    or View.SYSTEM_UI_FLAG_HIDE_NAVIGATION
                    or View.SYSTEM_UI_FLAG_LAYOUT_STABLE
                    or View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN
                    or View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION
                )
        }
    }
}

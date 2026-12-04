package cn.studycert.word_flutter

import android.graphics.Color
import android.os.Build
import android.os.Bundle
import android.view.WindowInsetsController
import androidx.core.splashscreen.SplashScreen.Companion.installSplashScreen
import androidx.core.view.WindowCompat
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.renderer.FlutterUiDisplayListener
import io.flutter.plugin.common.MethodChannel

/// FragmentActivity：相册选图等 Activity Result 更稳
class MainActivity : FlutterFragmentActivity() {
    @Volatile
    private var keepSplash = true

    /** 最近一次 Flutter 请求的状态栏图标颜色；onResume 再钉一次 */
    @Volatile
    private var lastDarkIcons: Boolean? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        val splash = installSplashScreen()
        splash.setKeepOnScreenCondition { keepSplash }
        splash.setOnExitAnimationListener { provider ->
            provider.remove()
        }
        super.onCreate(savedInstanceState)

        WindowCompat.setDecorFitsSystemWindows(window, false)
        window.statusBarColor = Color.TRANSPARENT
        window.navigationBarColor = Color.TRANSPARENT
        // 默认浅色页：黑色状态栏图标
        applyStatusBarDarkIcons(darkIcons = true, force = true)
    }

    override fun onResume() {
        super.onResume()
        lastDarkIcons?.let { applyStatusBarDarkIcons(darkIcons = it, force = true) }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            CHANNEL,
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "setStatusBarDarkIcons" -> {
                    val darkIcons = call.argument<Boolean>("darkIcons") ?: true
                    val force = call.argument<Boolean>("force") ?: false
                    applyStatusBarDarkIcons(darkIcons = darkIcons, force = force)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }

        flutterEngine.renderer.addIsDisplayingFlutterUiListener(
            object : FlutterUiDisplayListener {
                override fun onFlutterUiDisplayed() {
                    keepSplash = false
                    lastDarkIcons?.let {
                        applyStatusBarDarkIcons(darkIcons = it, force = true)
                    }
                    flutterEngine.renderer.removeIsDisplayingFlutterUiListener(this)
                }

                override fun onFlutterUiNoLongerDisplayed() {}
            },
        )
    }

    /**
     * @param darkIcons true = 黑色时间/电量（浅色底）；false = 白色图标（深色底）
     * @param force 先写入反色再写目标色，修复「深色切回浅色后粘在白色」的 OEM 问题
     */
    private fun applyStatusBarDarkIcons(darkIcons: Boolean, force: Boolean) {
        lastDarkIcons = darkIcons
        val decor = window.decorView
        decor.post {
            if (force) {
                setAppearanceLightStatusBars(!darkIcons)
            }
            decor.post {
                setAppearanceLightStatusBars(darkIcons)
                // 再延迟一帧，挡住 Flutter edge-to-edge 清 flag 后的回弹
                decor.postDelayed({
                    if (lastDarkIcons == darkIcons) {
                        setAppearanceLightStatusBars(darkIcons)
                    }
                }, 48L)
            }
        }
    }

    private fun setAppearanceLightStatusBars(lightBars: Boolean) {
        WindowCompat.getInsetsController(window, window.decorView).apply {
            isAppearanceLightStatusBars = lightBars
            isAppearanceLightNavigationBars = lightBars
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            val mask =
                WindowInsetsController.APPEARANCE_LIGHT_STATUS_BARS or
                    WindowInsetsController.APPEARANCE_LIGHT_NAVIGATION_BARS
            val appearance = if (lightBars) mask else 0
            window.insetsController?.setSystemBarsAppearance(appearance, mask)
        }
    }

    companion object {
        private const val CHANNEL = "cn.studycert.word/system_ui"
    }
}

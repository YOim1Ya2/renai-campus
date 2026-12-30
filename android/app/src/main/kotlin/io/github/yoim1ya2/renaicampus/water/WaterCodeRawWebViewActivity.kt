package io.github.yoim1ya2.renaicampus.water

import android.app.Activity
import android.content.res.ColorStateList
import android.content.res.Configuration
import android.graphics.Color
import android.graphics.drawable.ColorDrawable
import android.os.Build
import android.os.Bundle
import android.view.Gravity
import android.view.View
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.view.WindowInsets
import android.webkit.CookieManager
import android.webkit.RenderProcessGoneDetail
import android.webkit.WebResourceRequest
import android.webkit.WebView
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.ProgressBar
import android.widget.TextView
import android.widget.Toast
import android.window.OnBackInvokedDispatcher
import androidx.core.view.WindowCompat
import androidx.webkit.WebSettingsCompat
import androidx.webkit.WebViewFeature
import kotlin.math.roundToInt

@Suppress("DEPRECATION")
class WaterCodeRawWebViewActivity : Activity() {
    companion object {
        const val EXTRA_IS_DARK = "isDark"
    }

    private var page: WebView? = null
    private fun dp(value: Int) = (value * resources.displayMetrics.density).roundToInt()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val systemDark = (resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK) ==
            Configuration.UI_MODE_NIGHT_YES
        val isDark = if (intent.hasExtra(EXTRA_IS_DARK)) {
            intent.getBooleanExtra(EXTRA_IS_DARK, systemDark)
        } else {
            systemDark
        }
        val bg = if (isDark) Color.rgb(20, 20, 19) else Color.rgb(247, 245, 240)
        val ink = if (isDark) Color.rgb(242, 240, 235) else Color.rgb(27, 26, 24)
        val accent = if (isDark) Color.rgb(110, 168, 254) else Color.rgb(42, 123, 246)

        window.setBackgroundDrawable(ColorDrawable(bg))
        window.statusBarColor = bg
        window.navigationBarColor = bg
        val baseFlags = View.SYSTEM_UI_FLAG_LAYOUT_STABLE or View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN
        window.decorView.systemUiVisibility = if (isDark) {
            baseFlags
        } else {
            baseFlags or View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR
        }
        WindowCompat.getInsetsController(window, window.decorView).apply {
            isAppearanceLightStatusBars = !isDark
            isAppearanceLightNavigationBars = !isDark
        }

        val prefs = WaterCodePrefs(this)
        val primaryUrl = prefs.getUrl()
        val initialUrl = prefs.getUsableCachedEntryUrl() ?: primaryUrl
        if (initialUrl == null) {
            finish()
            return
        }
        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setBackgroundColor(bg)
            setOnApplyWindowInsetsListener { view, insets ->
                if (Build.VERSION.SDK_INT >= 30) {
                    val safe = insets.getInsets(WindowInsets.Type.systemBars() or WindowInsets.Type.displayCutout())
                    view.setPadding(safe.left, safe.top, safe.right, safe.bottom)
                } else {
                    view.setPadding(insets.systemWindowInsetLeft, insets.systemWindowInsetTop,
                        insets.systemWindowInsetRight, insets.systemWindowInsetBottom)
                }
                insets
            }
        }
        val web = try {
            WebView(this).also { wv ->
                wv.setBackgroundColor(bg)
                wv.configureWaterPage()
                runCatching {
                    if (WebViewFeature.isFeatureSupported(WebViewFeature.ALGORITHMIC_DARKENING)) {
                        WebSettingsCompat.setAlgorithmicDarkeningAllowed(wv.settings, isDark)
                    } else if (WebViewFeature.isFeatureSupported(WebViewFeature.FORCE_DARK)) {
                        WebSettingsCompat.setForceDark(
                            wv.settings,
                            if (isDark) WebSettingsCompat.FORCE_DARK_ON else WebSettingsCompat.FORCE_DARK_OFF,
                        )
                    }
                }
            }
        } catch (_: Exception) {
            Toast.makeText(this, "无法打开系统网页组件", Toast.LENGTH_SHORT).show()
            finish()
            return
        }
        page = web
        fun label(title: String, size: Float, action: (() -> Unit)? = null) = TextView(this).apply {
            text = title
            textSize = size
            gravity = Gravity.CENTER
            setTextColor(if (action == null) ink else accent)
            setPadding(dp(6), 0, dp(6), 0)
            isSingleLine = true
            if (action != null) setOnClickListener { action() }
        }
        val bar = FrameLayout(this)
        val leftActions = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
        }
        leftActions.addView(label("‹", 32f, ::goBack).apply { contentDescription = "返回" },
            LinearLayout.LayoutParams(dp(44), MATCH_PARENT))
        leftActions.addView(label("关闭", 13f) { finish() }.apply { contentDescription = "关闭原网页" },
            LinearLayout.LayoutParams(dp(48), MATCH_PARENT))
        bar.addView(leftActions,
            FrameLayout.LayoutParams(android.view.ViewGroup.LayoutParams.WRAP_CONTENT, MATCH_PARENT, Gravity.START))
        val title = label("原网页", 17f)
        bar.addView(title, FrameLayout.LayoutParams(dp(72), MATCH_PARENT, Gravity.CENTER))
        bar.addView(label("刷新", 13f) { web.loadUrl(prefs.getUsableCachedEntryUrl() ?: primaryUrl ?: initialUrl) },
            FrameLayout.LayoutParams(dp(60), MATCH_PARENT, Gravity.END))
        root.addView(bar, MATCH_PARENT, dp(52))
        val loading = ProgressBar(this, null, android.R.attr.progressBarStyleHorizontal).apply {
            progressTintList = ColorStateList.valueOf(accent)
            progressBackgroundTintList = ColorStateList.valueOf(Color.TRANSPARENT)
        }
        root.addView(loading, MATCH_PARENT, dp(2))
        root.addView(web, LinearLayout.LayoutParams(MATCH_PARENT, 0, 1f))
        setContentView(root)
        web.webViewClient = object : WaterPageClient() {
            private fun captureEntryIfValid(url: String?) {
                if (url.isNullOrBlank()) return
                if (WaterCodePrefs.isPrimaryWaterEntryUrl(url)) {
                    prefs.saveCachedUwcEntryUrl(url, System.currentTimeMillis())
                    prefs.clearWafCircuit()
                }
            }

            override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest): Boolean {
                captureEntryIfValid(request.url?.toString())
                return super.shouldOverrideUrlLoading(view, request)
            }

            override fun onPageFinished(view: WebView, url: String?) {
                super.onPageFinished(view, url)
                captureEntryIfValid(url)
            }

            override fun onRenderProcessGone(view: WebView, detail: RenderProcessGoneDetail): Boolean {
                page?.releaseWaterPage()
                page = null
                Toast.makeText(this@WaterCodeRawWebViewActivity, "网页渲染进程已重置，请重新打开", Toast.LENGTH_SHORT).show()
                finish()
                return true
            }
        }
        web.webChromeClient = object : WaterChromeClient() {
            override fun onProgressChanged(view: WebView, newProgress: Int) {
                loading.progress = newProgress
                loading.visibility = if (newProgress == 100) View.INVISIBLE else View.VISIBLE
            }
        }
        if (Build.VERSION.SDK_INT >= 33) {
            onBackInvokedDispatcher.registerOnBackInvokedCallback(
                OnBackInvokedDispatcher.PRIORITY_DEFAULT, ::goBack,
            )
        }
        web.loadUrl(initialUrl)
    }

    private fun goBack() {
        val web = page
        if (web != null && web.canGoBack()) web.goBack() else finish()
    }

    @Deprecated("For Android 12 and earlier")
    override fun onBackPressed() = goBack()

    override fun onPause() {
        super.onPause()
        if (page != null) CookieManager.getInstance().flush()
    }

    override fun onDestroy() {
        page?.releaseWaterPage()
        page = null
        super.onDestroy()
    }
}

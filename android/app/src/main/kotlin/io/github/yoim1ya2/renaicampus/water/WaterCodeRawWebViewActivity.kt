package io.github.yoim1ya2.renaicampus.water

import android.app.Activity
import android.content.res.ColorStateList
import android.graphics.Color
import android.os.Build
import android.os.Bundle
import android.view.Gravity
import android.view.View
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.view.WindowInsets
import android.webkit.CookieManager
import android.webkit.WebView
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.ProgressBar
import android.widget.TextView
import android.widget.Toast
import android.window.OnBackInvokedDispatcher
import kotlin.math.roundToInt

@Suppress("DEPRECATION")
class WaterCodeRawWebViewActivity : Activity() {
    private var page: WebView? = null
    private val paper = Color.rgb(247, 245, 240)
    private val blue = Color.rgb(42, 123, 246)
    private fun dp(value: Int) = (value * resources.displayMetrics.density).roundToInt()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val prefs = WaterCodePrefs(this)
        val url = WaterCodePrefs.validatedUrl(intent.getStringExtra("url")) ?: prefs.getUrl()
        if (url == null) {
            finish()
            return
        }
        window.statusBarColor = paper
        window.decorView.systemUiVisibility = View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR or
            View.SYSTEM_UI_FLAG_LAYOUT_STABLE or View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN
        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setBackgroundColor(paper)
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
            WebView(this).also { it.configureWaterPage() }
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
            setTextColor(if (action == null) Color.rgb(27, 26, 24) else blue)
            setPadding(dp(6), 0, dp(6), 0)
            isSingleLine = true
            if (action != null) setOnClickListener { action() }
        }
        val bar = FrameLayout(this)
        bar.addView(label("‹", 32f, ::goBack).apply { contentDescription = "返回" },
            FrameLayout.LayoutParams(dp(48), MATCH_PARENT, Gravity.START))
        val title = label("原网页", 17f)
        bar.addView(title, FrameLayout.LayoutParams(dp(72), MATCH_PARENT, Gravity.CENTER))
        val actions = LinearLayout(this).apply {
            addView(label("刷新", 13f) { web.reload() }, -2, MATCH_PARENT)
            addView(label("设为直达页", 13f) {
                val saved = prefs.saveUrl(web.url.orEmpty())
                Toast.makeText(context, if (saved) "已设为直达页" else "暂时无法设置", Toast.LENGTH_SHORT).show()
            }, -2, MATCH_PARENT)
        }
        bar.addView(actions, FrameLayout.LayoutParams(-2, MATCH_PARENT, Gravity.END))
        bar.addOnLayoutChangeListener { _, _, _, _, _, _, _, _, _ ->
            title.translationX = minOf(0, actions.left - title.right).toFloat()
        }
        root.addView(bar, MATCH_PARENT, dp(52))
        val loading = ProgressBar(this, null, android.R.attr.progressBarStyleHorizontal).apply {
            progressTintList = ColorStateList.valueOf(blue)
            progressBackgroundTintList = ColorStateList.valueOf(Color.TRANSPARENT)
        }
        root.addView(loading, MATCH_PARENT, dp(2))
        root.addView(web, LinearLayout.LayoutParams(MATCH_PARENT, 0, 1f))
        setContentView(root)
        web.webViewClient = WaterPageClient()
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
        web.loadUrl(url)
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

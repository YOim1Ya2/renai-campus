package io.github.yoim1ya2.renaicampus.water

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.view.MotionEvent
import android.view.View
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.webkit.CookieManager
import android.widget.FrameLayout
import io.github.yoim1ya2.renaicampus.web.WebSessionCleaner
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory
import io.flutter.plugin.platform.PlatformViewRegistry

internal class WaterCodeModuleBridge(
    private val activity: Activity,
    messenger: BinaryMessenger,
    registry: PlatformViewRegistry,
) : EventChannel.StreamHandler {
    private val methods = MethodChannel(messenger, "renai_campus/water_code_webview")
    private val events = EventChannel(messenger, "renai_campus/water_code_webview_events")
    private val prefs = WaterCodePrefs(activity)
    private var sink: EventChannel.EventSink? = null
    private var sinkToken: Int = 0
    private val engine = WaterCodeWebEngine(activity, prefs) { sink?.success(it) }
    private var host: FrameLayout? = null
    private var requested = false
    private var suspended = false

    init {
        registry.registerViewFactory("renai_campus/water_background", object : PlatformViewFactory(null) {
            override fun create(context: Context, viewId: Int, args: Any?): PlatformView {
                // Flutter places this platform view beneath the opaque, interactive page.
                val container = object : FrameLayout(context) {
                    // Only direct dispatch to the WebView may initiate a gesture.
                    override fun dispatchTouchEvent(event: MotionEvent) = false
                }.apply {
                    layoutParams = FrameLayout.LayoutParams(MATCH_PARENT, MATCH_PARENT)
                    visibility = View.VISIBLE
                    importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS
                }
                if (host != null && host !== container) {
                    engine.stopSession()
                }
                host = container
                return object : PlatformView {
                    override fun getView() = container
                    override fun dispose() {
                        if (host === container) {
                            stop()
                            host = null
                        }
                    }
                }
            }
        })
        methods.setMethodCallHandler(::handle)
        events.setStreamHandler(this)
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
        sinkToken++
        sink = events
    }

    override fun onCancel(arguments: Any?) {
        val currentToken = sinkToken
        if (sinkToken == currentToken) {
            sink = null
            stop()
        }
    }

    private fun stop(): Boolean {
        requested = false
        engine.stopSession()
        return true
    }

    fun onPause() {
        suspended = true
        if (requested) engine.pause()
    }

    fun onResume() {
        val restart = suspended && requested
        suspended = false
        if (restart && !engine.resume()) start()
    }

    private fun start(refresh: Boolean = false): Boolean {
        val url = prefs.getEffectiveEntryUrl() ?: return false
        val container = host ?: return false
        requested = true
        if (suspended) return true
        if (refresh && engine.loadEntry(url, manualRetry = true)) return true
        return engine.startSession(container, url, manualRetry = refresh)
    }

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        try {
            val value: Any? = when (call.method) {
                "getSavedUrl" -> prefs.getEffectiveEntryUrl()
                "saveUrl" -> prefs.saveUrl(call.argument<String>("url").orEmpty()).also {
                    if (it) engine.resetExchangeState()
                }
                "clearUrl" -> {
                    val urlsToClear = buildList {
                        prefs.getUrl()?.let(::add)
                        prefs.getCachedUwcEntryUrl()?.let(::add)
                        add("https://ykt.tjrac.edu.cn/")
                        add("https://open.xiaofubao.com/")
                    }
                    prefs.clearUrl().also {
                        if (it) {
                            engine.resetExchangeState()
                            stop()
                            runCatching {
                                WebSessionCleaner.clearCookiesForUrls(
                                    cookieManager = CookieManager.getInstance(),
                                    urls = urlsToClear,
                                    includeParentDomain = false,
                                )
                            }
                        }
                    }
                }
                "getDiagnostics" -> engine.getDiagnostics()
                "startSession" -> start()
                "stopSession" -> stop()
                "refresh" -> start(refresh = true)
                "triggerAction" -> !suspended && engine.triggerAction(call.argument("action"))
                "openRawWebView" -> openRaw(call.argument<Boolean>("isDark"))
                else -> return result.notImplemented()
            }
            result.success(value)
        } catch (_: Exception) {
            result.error("water_unavailable", "用水码暂时不可用", null)
        }
    }

    private fun openRaw(isDark: Boolean?): Boolean {
        if (prefs.getEffectiveEntryUrl() == null) return false
        val intent = Intent(activity, WaterCodeRawWebViewActivity::class.java).apply {
            if (isDark != null) putExtra(WaterCodeRawWebViewActivity.EXTRA_IS_DARK, isDark)
        }
        activity.startActivity(intent)
        return true
    }

    fun dispose() {
        stop()
        sink = null
        methods.setMethodCallHandler(null)
        events.setStreamHandler(null)
    }
}

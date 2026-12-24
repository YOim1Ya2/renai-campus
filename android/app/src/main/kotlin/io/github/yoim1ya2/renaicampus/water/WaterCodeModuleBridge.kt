package io.github.yoim1ya2.renaicampus.water

import android.app.Activity
import android.content.Intent
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

internal class WaterCodeModuleBridge(
    private val activity: Activity,
    messenger: BinaryMessenger,
) : EventChannel.StreamHandler {
    private val methods = MethodChannel(messenger, "renai_campus/water_code_webview")
    private val events = EventChannel(messenger, "renai_campus/water_code_webview_events")
    private val prefs = WaterCodePrefs(activity)
    private var sink: EventChannel.EventSink? = null
    private val engine = WaterCodeWebEngine(activity) { sink?.success(it) }
    private var requested = false
    private var suspended = false

    init {
        methods.setMethodCallHandler(::handle)
        events.setStreamHandler(this)
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
        sink = events
    }

    override fun onCancel(arguments: Any?) {
        sink = null
        stop()
    }

    private fun stop(): Boolean {
        requested = false
        engine.stopSession()
        return true
    }

    fun onPause() {
        suspended = true
        if (requested) engine.stopSession()
    }

    fun onResume() {
        val restart = suspended && requested
        suspended = false
        if (restart) start()
    }

    private fun start(): Boolean {
        val url = prefs.getUrl() ?: return false
        requested = true
        return suspended || engine.startSession(url)
    }

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        try {
            val value: Any? = when (call.method) {
                "getSavedUrl" -> prefs.getUrl()
                "saveUrl" -> prefs.saveUrl(call.argument<String>("url").orEmpty())
                "clearUrl" -> prefs.clearUrl().also { if (it) stop() }
                "startSession" -> start()
                "stopSession" -> stop()
                "refresh" -> engine.refresh() || start()
                "pinCurrentUrl" -> prefs.saveUrl(engine.currentUrl().orEmpty())
                "triggerAction" -> return engine.triggerAction(call.argument("action"), result::success)
                "openRawWebView" -> openRaw(call.argument("url"))
                else -> return result.notImplemented()
            }
            result.success(value)
        } catch (_: Exception) {
            result.error("water_unavailable", "用水码暂时不可用", null)
        }
    }

    private fun openRaw(raw: String?): Boolean {
        val url = if (raw != null) WaterCodePrefs.validatedUrl(raw) else engine.currentUrl() ?: prefs.getUrl()
        if (url == null) return false
        activity.startActivity(Intent(activity, WaterCodeRawWebViewActivity::class.java).putExtra("url", url))
        return true
    }

    fun dispose() {
        stop()
        sink = null
        methods.setMethodCallHandler(null)
        events.setStreamHandler(null)
    }
}

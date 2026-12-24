package io.github.yoim1ya2.renaicampus.water

import android.app.Activity
import android.graphics.Bitmap
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.security.NetworkSecurityPolicy
import android.view.View
import android.view.ViewGroup
import android.webkit.JsResult
import android.webkit.RenderProcessGoneDetail
import android.webkit.WebResourceError
import android.webkit.WebResourceRequest
import android.webkit.WebView
import org.json.JSONObject

/** All calls, WebView callbacks and scheduled work run on the main looper. */
internal class WaterCodeWebEngine(
    private val activity: Activity,
    private val emit: (Map<String, Any?>) -> Unit,
) {
    private val handler = Handler(Looper.getMainLooper())
    private val script by lazy {
        activity.assets.open("water/dom.js").bufferedReader().use { it.readText() }
    }
    private var web: WebView? = null
    private var revision = 0
    private var entered = false
    private var prefix = ""
    private var last: Map<String, Any?>? = null
    private var pending: ((Boolean) -> Unit)? = null
    private var confirmUntil = 0L
    private var burst = 0
    private var waiting = false
    private val poll = Runnable { sync() }
    private val timeout = Runnable { manual() }

    fun currentUrl(): String? = WaterCodePrefs.validatedUrl(web?.url)

    fun startSession(url: String): Boolean {
        stopSession()
        return try {
            val root = activity.findViewById<ViewGroup>(android.R.id.content) ?: return false
            val view = WebView(activity)
            web = view
            view.apply {
                configureWaterPage()
                alpha = 0f
                isClickable = false
                isLongClickable = false
                isFocusableInTouchMode = false
                isFocusable = false
                importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS
                webViewClient = Client()
                webChromeClient = Chrome()
            }
            root.addView(view, 0, ViewGroup.LayoutParams(1, 1))
            loading()
            view.loadUrl(url)
            true
        } catch (_: Exception) {
            stopSession()
            publish("error")
            false
        }
    }

    fun stopSession() {
        revision++
        handler.removeCallbacksAndMessages(null)
        waiting = false
        resolveAction(false)
        val old = web
        web = null
        old?.releaseWaterPage()
        last = null
        entered = false
        prefix = ""
        burst = 0
        confirmUntil = 0
    }

    fun refresh(): Boolean {
        val view = web ?: return false
        entered = false
        waiting = false
        loading()
        view.reload()
        return true
    }

    private fun loading() {
        revision++
        handler.removeCallbacks(poll)
        confirmUntil = 0
        resolveAction(false)
        if (!waiting) {
            waiting = true
            handler.removeCallbacks(timeout)
            handler.postDelayed(timeout, 10_000)
        }
        publish("loading")
    }

    private fun manual(message: String = "请在原网页完成验证或查看用水码") {
        revision++
        handler.removeCallbacksAndMessages(null)
        waiting = false
        resolveAction(false)
        publish("need_manual", message = message)
    }

    private fun publish(status: String, data: JSONObject? = null, message: String? = null) {
        val state = mapOf(
            "status" to status,
            "prefix" to if (status == "active" || status == "ended") prefix else "",
            "suffix" to (data?.optString("suffix") ?: ""),
            "remainingUses" to data?.optInt("remainingUses", -1)?.takeIf { it >= 0 },
            "validityText" to (data?.opt("validityText") as? String),
            "cooldownSeconds" to (data?.optInt("cooldownSeconds") ?: 0),
            "message" to message,
        )
        if (last != state) emit(state)
        last = state
    }

    private fun sync() {
        val view = web ?: return
        val ticket = ++revision
        handler.removeCallbacks(poll)
        // Only one evaluation at a time. Slow pages keep their original deadline.
        if (!waiting) handler.postDelayed(timeout, 10_000)
        view.evaluateJavascript("$script(null, ${!entered})") { result ->
            if (ticket != revision) return@evaluateJavascript
            val data = runCatching { JSONObject(result.orEmpty()) }.getOrNull()
            if (data?.optBoolean("entered") == true) entered = true
            val status = data?.optString("status")
            if (status == "active" || status == "ended") {
                waiting = false
                handler.removeCallbacks(timeout)
                val value = data.optString("prefix")
                if (value.matches(Regex("[0-9]{2}"))) prefix = value
                publish(status, data)
            } else if (!waiting) {
                loading()
            }
            handler.postDelayed(poll, if (burst > 0) 180 else 900)
            if (burst > 0) burst--
        }
    }

    private fun resolveAction(ok: Boolean) {
        val callback = pending
        pending = null
        callback?.invoke(ok)
    }

    fun triggerAction(action: String?, reply: (Boolean) -> Unit) {
        val view = web
        val allowed = when (action) {
            "acquire" -> last?.get("status") == "ended"
            "reacquire" -> last?.get("status") == "active" && last?.get("cooldownSeconds") == 0
            "end" -> last?.get("status") == "active"
            else -> false
        }
        if (view == null || !allowed || pending != null) return reply(false)
        pending = reply
        val ticket = ++revision
        handler.removeCallbacks(poll)
        handler.removeCallbacks(timeout)
        handler.postDelayed(timeout, 10_000)
        if (action == "end") confirmUntil = SystemClock.uptimeMillis() + 1200
        view.evaluateJavascript("$script('$action', false)") { result ->
            if (ticket != revision) return@evaluateJavascript
            handler.removeCallbacks(timeout)
            resolveAction(result == "true")
            if (result != "true") {
                manual()
            } else {
                burst = 6
                sync()
            }
        }
    }

    private inner class Client : WaterPageClient() {
        override fun onPageStarted(view: WebView, url: String?, favicon: Bitmap?) {
            if (view === web) loading()
        }

        override fun onPageFinished(view: WebView, url: String?) {
            if (view === web && waiting && pending == null) sync()
        }

        override fun onReceivedError(view: WebView, request: WebResourceRequest, error: WebResourceError) {
            if (view !== web || !request.isForMainFrame) return
            val uri = request.url
            val host = uri.host
            if (uri.scheme == "http" && host != null &&
                !NetworkSecurityPolicy.getInstance().isCleartextTrafficPermitted(host)
            ) {
                manual("系统已拦截明文网页，请更换为 HTTPS 链接")
            } else {
                manual()
            }
        }

        override fun onRenderProcessGone(view: WebView, detail: RenderProcessGoneDetail): Boolean {
            if (view === web) {
                stopSession()
                publish("error")
            }
            return true
        }
    }

    private inner class Chrome : WaterChromeClient() {
        override fun onJsAlert(view: WebView, url: String?, message: String?, result: JsResult): Boolean {
            result.confirm()
            return true
        }

        override fun onJsConfirm(view: WebView, url: String?, message: String?, result: JsResult): Boolean {
            if (SystemClock.uptimeMillis() < confirmUntil && message?.contains("结束") == true) {
                result.confirm()
            } else {
                result.cancel()
            }
            confirmUntil = 0
            return true
        }
    }
}

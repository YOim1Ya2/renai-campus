package io.github.yoim1ya2.renaicampus.water

import android.app.Activity
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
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
    private companion object {
        const val MAX_ENTRY_ATTEMPTS = 3
        const val ENTRY_RETRY_DELAY_MS = 1800L
        const val SESSION_TIMEOUT_MS = 15_000L
    }

    private val handler = Handler(Looper.getMainLooper())
    private val script by lazy {
        activity.assets.open("water/dom.js").bufferedReader().use { it.readText() }
    }
    private var web: WebView? = null
    private var revision = 0
    private var entryAttempts = 0
    private var nextEntryAt = 0L
    private var prefix = ""
    private var last: Map<String, Any?>? = null
    private var paused = false
    private var polling = false
    private var clicked = false
    private var goal = "initial"
    private var confirmUntil = 0L
    private val poll = Runnable { sync() }
    private val timeout = Runnable { manual() }

    fun startSession(container: ViewGroup, url: String): Boolean {
        stopSession()
        return try {
            val view = WebView(container.context)
            web = view
            view.apply {
                configureWaterPage()
                alpha = 0.01f
                isClickable = false
                isLongClickable = false
                isFocusableInTouchMode = false
                isFocusable = false
                importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS
                webViewClient = Client()
                webChromeClient = Chrome()
            }
            container.addView(view, ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT)
            loadEntry(url)
        } catch (_: Exception) {
            stopSession()
            publish("error")
            false
        }
    }

    // Refresh from the original entry even if the SPA has changed the current URL.
    fun loadEntry(url: String): Boolean {
        val view = web ?: return false
        cancelWork()
        polling = false
        prefix = ""
        entryAttempts = 0
        nextEntryAt = 0L
        publish("loading")
        // Bound stalled navigation separately. SPA transitions share one poll deadline.
        handler.postDelayed(timeout, SESSION_TIMEOUT_MS)
        view.loadUrl(url)
        return true
    }

    private fun cancelWork() {
        revision++
        handler.removeCallbacksAndMessages(null)
        confirmUntil = 0
    }

    fun stopSession() {
        cancelWork()
        val old = web
        web = null
        old?.releaseWaterPage()
        last = null
        polling = false
        paused = false
        prefix = ""
        entryAttempts = 0
        nextEntryAt = 0L
    }

    fun pause() {
        paused = true
        handler.removeCallbacksAndMessages(null)
        web?.onPause()
    }

    fun resume(): Boolean {
        val view = web ?: return false
        paused = false
        view.onResume()
        if (polling) {
            schedule()
        } else {
            when (last?.get("status")) {
                "loading" -> begin("initial")
                "active", "ended" -> begin("observe")
            }
        }
        return true
    }

    private fun begin(action: String) {
        goal = action
        entryAttempts = 0
        nextEntryAt = 0L
        clicked = false
        polling = true
        schedule()
    }

    private fun schedule() {
        cancelWork()
        handler.postDelayed(timeout, SESSION_TIMEOUT_MS)
        handler.post(poll)
    }

    private fun finish(status: String, data: JSONObject? = null, message: String? = null) {
        cancelWork()
        polling = false
        entryAttempts = 0
        nextEntryAt = 0L
        val value = data?.optString("prefix").orEmpty()
        if (value.matches(Regex("[0-9]{2}"))) prefix = value
        publish(status, data, message)
    }

    private fun manual(message: String = "请在原网页完成验证或查看用水码") {
        finish("need_manual", message = message)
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
        last = state
        emit(state)
    }

    private fun sync() {
        val view = web ?: return
        if (paused || !polling) return
        val ticket = revision
        val command = if (clicked) "observe" else goal
        if (command == "end") confirmUntil = SystemClock.uptimeMillis() + 1200
        val allowEntry = entryAttempts < MAX_ENTRY_ATTEMPTS &&
            SystemClock.uptimeMillis() >= nextEntryAt
        view.evaluateJavascript("$script('$command', $allowEntry)") { result ->
            if (ticket != revision) return@evaluateJavascript
            val data = runCatching { JSONObject(result.orEmpty()) }.getOrNull()
            when (data?.optString("status")) {
                "missing_auth" -> return@evaluateJavascript finish("missing_auth")
                "entered" -> {
                    entryAttempts = minOf(entryAttempts + 1, MAX_ENTRY_ATTEMPTS)
                    nextEntryAt = SystemClock.uptimeMillis() + ENTRY_RETRY_DELAY_MS
                }
                "clicked" -> clicked = true
                "need_manual" -> {
                    val message = data?.optString("message")?.takeIf { it.isNotBlank() }
                        ?: "请在原网页完成验证或查看用水码"
                    return@evaluateJavascript manual(message)
                }
                "ended" -> if (goal == "end" || goal == "observe") {
                    return@evaluateJavascript finish("ended", data)
                }
                "active" -> {
                    val unchanged = goal == "reacquire" &&
                        data?.optString("prefix").orEmpty() == prefix &&
                        data?.optString("suffix") == last?.get("suffix")
                    // The previous code can stay visible while the request is in flight.
                    if (goal != "end" && !unchanged) {
                        return@evaluateJavascript finish("active", data)
                    }
                }
            }
            if (!paused) handler.postDelayed(poll, 350)
        }
    }

    fun triggerAction(action: String?): Boolean {
        if (web == null || paused || polling || action == null) return false
        val allowed = when (action) {
            "acquire" -> last?.get("status") == "ended"
            "reacquire", "end" -> last?.get("status") == "active"
            else -> false
        }
        if (allowed) begin(action)
        return allowed
    }

    private inner class Client : WaterPageClient() {
        override fun onPageFinished(view: WebView, url: String?) {
            if (view === web && !paused && !polling && last?.get("status") == "loading") {
                begin("initial")
            }
        }

        override fun onReceivedError(view: WebView, request: WebResourceRequest, error: WebResourceError) {
            if (view === web && request.isForMainFrame && last?.get("status") != "missing_auth") {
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
        private fun missingAuth(view: WebView, message: String?): Boolean {
            if (view !== web || message == null ||
                !Regex("缺少必要参数|融合\\s*token", RegexOption.IGNORE_CASE).containsMatchIn(message)
            ) return false
            finish("missing_auth")
            return true
        }

        override fun onJsAlert(view: WebView, url: String?, message: String?, result: JsResult): Boolean {
            result.confirm()
            missingAuth(view, message)
            return true
        }

        override fun onJsConfirm(view: WebView, url: String?, message: String?, result: JsResult): Boolean {
            if (!missingAuth(view, message) && view === web &&
                SystemClock.uptimeMillis() < confirmUntil && message?.contains("结束") == true
            ) {
                result.confirm()
            } else {
                result.cancel()
            }
            confirmUntil = 0
            return true
        }
    }
}

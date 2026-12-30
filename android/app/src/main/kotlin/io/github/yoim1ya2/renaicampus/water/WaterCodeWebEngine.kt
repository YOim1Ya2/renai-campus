package io.github.yoim1ya2.renaicampus.water

import android.app.Activity
import android.graphics.Bitmap
import android.net.http.SslError
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.view.InputDevice
import android.view.MotionEvent
import android.view.View
import android.view.ViewGroup
import android.webkit.JsResult
import android.webkit.RenderProcessGoneDetail
import android.webkit.SslErrorHandler
import android.webkit.WebResourceError
import android.webkit.WebResourceRequest
import android.webkit.WebResourceResponse
import android.webkit.WebView
import java.util.concurrent.atomic.AtomicBoolean
import kotlin.math.roundToInt
import org.json.JSONObject

/** All calls, WebView callbacks and scheduled work run on the main looper. */
internal class WaterCodeWebEngine(
    private val activity: Activity,
    private val prefs: WaterCodePrefs,
    private val emit: (Map<String, Any?>) -> Unit,
) {
    private companion object {
        const val MAX_ATTEMPTS = 4
        const val RETRY_DELAY_MS = 2000L
        const val SESSION_TIMEOUT_MS = 15_000L
        const val END_CONFIRM_WINDOW_MS = 7_000L
        const val POST_END_ACQUIRE_COOLDOWN_MS = 3_000L
        const val ACQUIRE_SOFT_RESET_DELAY_MS = 2_500L
        const val MAX_EXCHANGE_RETRIES = 1
        const val WAF_BLOCKED_MESSAGE = "访问被防火墙拦截，请关闭 VPN 并切换国内网络后点击重试"
        val BLOCKED_PATTERN = Regex(
            "因权限问题或行为非法|您的访问被拒绝|访问被拒绝|禁止访问|403\\s*forbidden|防火墙拦截|安全拦截",
            RegexOption.IGNORE_CASE,
        )
        val AUTH_EXPIRED_PATTERN = Regex(
            "缺少必要参数|融合\\s*token|用户\\s*token\\s*为空|token\\s*(?:已)?(?:失效|过期|无效)|登录已过期|请先登录|重新登录",
            RegexOption.IGNORE_CASE,
        )
    }

    private val handler = Handler(Looper.getMainLooper())
    private val script by lazy {
        activity.assets.open("water/dom.js").bufferedReader().use { it.readText() }
    }
    private val exchangeLock = AtomicBoolean(false)
    private var web: WebView? = null
    private var revision = 0

    private class Attempts {
        var count = 0
            private set
        private var nextAt = 0L

        fun ready(now: Long) = count < MAX_ATTEMPTS && now >= nextAt

        fun record(now: Long) {
            count++
            nextAt = now + RETRY_DELAY_MS
        }

        fun delayUntil(at: Long) {
            if (at > nextAt) nextAt = at
        }
    }

    private var entry = Attempts()
    private var action = Attempts()
    private var confirmAction = Attempts()
    private var diagnostics = WaterDiagnostics()
    private var cancelTouch: (() -> Unit)? = null
    private var prefix = ""
    private var reacquireBaselinePrefix = ""
    private var reacquireBaselineSuffix = ""
    private var last: Map<String, Any?>? = null
    private var paused = false
    private var polling = false
    private var goal = "initial"
    private var confirmUntil = 0L
    private var primaryEntryUrl = ""
    private var isAuthExchangeEntry = false
    private var usingAuthExchange = false
    private var cacheHit = false
    private var exchangeRetriesUsed = 0
    private var sessionBlocked = false
    private var timeoutResetForLanded = false
    private var pendingUserAction: String? = null
    private var acquireAllowedAt = 0L
    private var acquireSoftResetUsed = false
    private var acquireMissingBtnSince = 0L
    private val poll = Runnable { sync() }
    private val timeout = Runnable {
        updateDiagnosticsMeta(errorCode = "timeout")
        manual()
    }

    private fun releaseExchangeLock() {
        exchangeLock.set(false)
    }

    private fun updateDiagnosticsMeta(errorCode: String = "", nowMs: Long = System.currentTimeMillis()) {
        diagnostics.sessionMeta(
            isAuthExchange = isAuthExchangeEntry,
            cacheHit = cacheHit,
            jwtState = prefs.describeCachedJwtState(nowMs),
            cooldownActive = !prefs.canExchangeNow(nowMs),
            circuitOpen = prefs.isWafCircuitOpen(nowMs),
            exchangeRetries = exchangeRetriesUsed,
            blocked = sessionBlocked,
            errorCode = errorCode,
        )
    }

    fun getDiagnostics(): String {
        web?.let(diagnostics::size)
        updateDiagnosticsMeta()
        return diagnostics.snapshot(goal, entry.count, action.count)
    }

    fun resetExchangeState() {
        releaseExchangeLock()
        exchangeRetriesUsed = 0
        sessionBlocked = false
        usingAuthExchange = false
        cacheHit = false
        timeoutResetForLanded = false
        pendingUserAction = null
    }

    fun startSession(container: ViewGroup, url: String, manualRetry: Boolean = false): Boolean {
        stopSession()
        return try {
            val view = WebView(container.context)
            web = view
            view.apply {
                configureWaterPage()
                alpha = 0.01f
                visibility = View.VISIBLE
                isEnabled = true
                isClickable = true
                isLongClickable = false
                isFocusableInTouchMode = false
                isFocusable = false
                importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS
                webViewClient = Client()
                webChromeClient = Chrome()
            }
            container.addView(view, ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT)
            loadEntry(url, manualRetry = manualRetry)
        } catch (_: Exception) {
            stopSession()
            diagnostics = WaterDiagnostics()
            diagnostics.location(url)
            goal = "initial"
            entry = Attempts()
            action = Attempts()
            updateDiagnosticsMeta(errorCode = "web_error")
            publish("error")
            false
        }
    }

    private fun cooldownMessage(nowMs: Long): String {
        val sec = ((prefs.exchangeCooldownRemainingMs(nowMs) + 999L) / 1000L).coerceAtLeast(1L)
        return "换票冷却中，请约 ${sec} 秒后再点击重试"
    }

    // Load from primary entry (or valid cached uwc_webapp entry for open.xiaofubao.com).
    fun loadEntry(url: String, manualRetry: Boolean = false): Boolean {
        if (web == null) return false
        val nowMs = System.currentTimeMillis()
        primaryEntryUrl = url
        isAuthExchangeEntry = WaterCodePrefs.isAuthExchangeUrl(url)
        exchangeRetriesUsed = 0
        timeoutResetForLanded = false
        pendingUserAction = null
        acquireAllowedAt = 0L
        acquireSoftResetUsed = false
        acquireMissingBtnSince = 0L
        diagnostics = WaterDiagnostics()

        val cached = if (isAuthExchangeEntry) prefs.getUsableCachedEntryUrl(nowMs) else null
        reacquireBaselinePrefix = ""
        reacquireBaselineSuffix = ""

        if (manualRetry) {
            // 用户手动点击重试时优先清除 WAF 熔断并允许立即重换票，避免 10 分钟/90 秒死锁
            prefs.clearWafCircuit()
            sessionBlocked = false
        }
        if (prefs.isWafCircuitOpen(nowMs)) {
            sessionBlocked = true
            usingAuthExchange = false
            cacheHit = false
            releaseExchangeLock()
            diagnostics.location(url)
            updateDiagnosticsMeta(errorCode = "waf_circuit_open", nowMs = nowMs)
            finish("need_manual", message = WAF_BLOCKED_MESSAGE)
            return true
        }
        sessionBlocked = false

        val targetUrl = if (isAuthExchangeEntry) {
            if (cached != null) {
                releaseExchangeLock()
                usingAuthExchange = false
                cacheHit = true
                cached
            } else {
                if (!manualRetry && !prefs.canExchangeNow(nowMs)) {
                    usingAuthExchange = false
                    cacheHit = false
                    diagnostics.location(url)
                    updateDiagnosticsMeta(errorCode = "exchange_cooldown", nowMs = nowMs)
                    finish("need_manual", message = cooldownMessage(nowMs))
                    return true
                }
                if (!exchangeLock.compareAndSet(false, true)) {
                    diagnostics.location(url)
                    updateDiagnosticsMeta(errorCode = "exchange_in_flight", nowMs = nowMs)
                    return true
                }
                prefs.recordExchangeAttempt(nowMs)
                usingAuthExchange = true
                cacheHit = false
                url
            }
        } else {
            releaseExchangeLock()
            usingAuthExchange = false
            cacheHit = false
            url
        }
        return loadResolvedUrl(targetUrl)
    }

    private fun startOnDemandExchange(pendingAction: String?, nowMs: Long): Boolean {
        if (prefs.isWafCircuitOpen(nowMs)) {
            sessionBlocked = true
            updateDiagnosticsMeta(errorCode = "waf_circuit_open", nowMs = nowMs)
            finish("need_manual", message = WAF_BLOCKED_MESSAGE)
            return true
        }
        if (!prefs.canExchangeNow(nowMs)) {
            updateDiagnosticsMeta(errorCode = "exchange_cooldown", nowMs = nowMs)
            finish("need_manual", message = cooldownMessage(nowMs))
            return true
        }
        if (!exchangeLock.compareAndSet(false, true)) {
            updateDiagnosticsMeta(errorCode = "exchange_in_flight", nowMs = nowMs)
            return true
        }
        pendingUserAction = pendingAction
        prefs.recordExchangeAttempt(nowMs)
        usingAuthExchange = true
        cacheHit = false
        timeoutResetForLanded = false
        return loadResolvedUrl(primaryEntryUrl)
    }

    private fun stripFragment(url: String?): String = url?.substringBefore('#').orEmpty()

    private fun resolveSoftResetUrl(currentUrl: String?): String? {
        val cached = prefs.getCachedUwcEntryUrl()
        if (cached != null) return cached
        if (!isAuthExchangeEntry && primaryEntryUrl.isNotBlank()) return primaryEntryUrl
        val current = WaterCodePrefs.validatedUrl(currentUrl)
        if (current != null && !WaterCodePrefs.isAuthExchangeUrl(current)) return current
        return null
    }

    private fun triggerAcquireSoftReset(): Boolean {
        if (acquireSoftResetUsed || sessionBlocked) return false
        val view = web ?: return false
        val targetUrl = resolveSoftResetUrl(view.url) ?: return false
        acquireSoftResetUsed = true
        acquireMissingBtnSince = 0L
        pendingUserAction = "acquire"
        diagnostics.location(targetUrl)
        updateDiagnosticsMeta(errorCode = "acquire_soft_reset")
        return loadResolvedUrl(targetUrl, forceReload = true)
    }

    private fun loadResolvedUrl(targetUrl: String, forceReload: Boolean = false): Boolean {
        val view = web ?: return false
        cancelWork()
        polling = false
        prefix = ""
        entry = Attempts()
        action = Attempts()
        confirmAction = Attempts()
        acquireMissingBtnSince = 0L
        goal = "initial"
        diagnostics.location(targetUrl)
        updateDiagnosticsMeta()
        publish("loading")
        // Bound stalled navigation separately. SPA transitions share one poll deadline.
        handler.postDelayed(timeout, SESSION_TIMEOUT_MS)
        // PlatformView creation can precede attachment and the first Android layout.
        fun loadWhenReady() {
            if (view !== web || paused || last?.get("status") != "loading") return
            diagnostics.size(view)
            if (view.isAttachedToWindow && view.isShown && view.width > 0 && view.height > 0) {
                if (forceReload) {
                    val currentUrl = view.url
                    val sameBase = stripFragment(currentUrl) == stripFragment(targetUrl)
                    view.stopLoading()
                    if (currentUrl == targetUrl) {
                        view.reload()
                    } else {
                        view.loadUrl(targetUrl)
                        if (sameBase) {
                            handler.postDelayed({
                                if (view === web && !paused && !polling && !sessionBlocked && last?.get("status") == "loading") {
                                    view.reload()
                                }
                            }, 120L)
                        }
                    }
                    // Safety kick in case an SPA hash-only transition does not trigger onPageFinished.
                    handler.postDelayed({
                        if (view === web && !paused && !polling && !sessionBlocked && last?.get("status") == "loading") {
                            val nextGoal = pendingUserAction ?: "initial"
                            pendingUserAction = null
                            begin(nextGoal)
                        }
                    }, 1500L)
                } else {
                    view.loadUrl(targetUrl)
                }
            } else {
                handler.postDelayed({ loadWhenReady() }, 50)
            }
        }
        loadWhenReady()
        return true
    }

    private fun capturePrimaryEntryUrl(url: String?) {
        if (!isAuthExchangeEntry || url.isNullOrBlank()) return
        if (!WaterCodePrefs.isPrimaryWaterEntryUrl(url)) return
        // Only cache the first-level uwc_webapp entry; never overwrite saved_url.
        prefs.saveCachedUwcEntryUrl(url, System.currentTimeMillis())
        releaseExchangeLock()
        if (usingAuthExchange) {
            usingAuthExchange = false
            if (!timeoutResetForLanded && last?.get("status") == "loading") {
                timeoutResetForLanded = true
                handler.removeCallbacks(timeout)
                handler.postDelayed(timeout, SESSION_TIMEOUT_MS)
            }
        }
        updateDiagnosticsMeta()
    }

    private fun finishBlocked(
        errorCode: String = "waf_blocked",
        message: String = WAF_BLOCKED_MESSAGE,
    ) {
        val nowMs = System.currentTimeMillis()
        releaseExchangeLock()
        pendingUserAction = null
        sessionBlocked = true
        prefs.recordWafBlocked(nowMs)
        if (isAuthExchangeEntry) prefs.clearCachedEntry()
        updateDiagnosticsMeta(errorCode = errorCode, nowMs = nowMs)
        finish("need_manual", message = message)
    }

    private fun handleAuthExpired(fallbackStatus: String = "missing_auth", fallbackMessage: String? = null) {
        if (sessionBlocked) return
        val nowMs = System.currentTimeMillis()
        if (!isAuthExchangeEntry) {
            updateDiagnosticsMeta(errorCode = "missing_auth", nowMs = nowMs)
            finish(fallbackStatus, message = fallbackMessage)
            return
        }
        prefs.clearCachedEntry()
        if (!usingAuthExchange && exchangeRetriesUsed < MAX_EXCHANGE_RETRIES) {
            if (prefs.isWafCircuitOpen(nowMs)) {
                sessionBlocked = true
                updateDiagnosticsMeta(errorCode = "waf_circuit_open", nowMs = nowMs)
                finish("need_manual", message = WAF_BLOCKED_MESSAGE)
                return
            }
            if (!prefs.canExchangeNow(nowMs)) {
                sessionBlocked = true
                updateDiagnosticsMeta(errorCode = "exchange_cooldown", nowMs = nowMs)
                finish("need_manual", message = cooldownMessage(nowMs))
                return
            }
            if (!exchangeLock.compareAndSet(false, true)) {
                updateDiagnosticsMeta(errorCode = "exchange_in_flight", nowMs = nowMs)
                return
            }
            if (pendingUserAction == null && goal in setOf("acquire", "reacquire", "end")) {
                pendingUserAction = goal
            }
            exchangeRetriesUsed++
            prefs.recordExchangeAttempt(nowMs)
            usingAuthExchange = true
            cacheHit = false
            timeoutResetForLanded = false
            loadResolvedUrl(primaryEntryUrl)
            return
        }
        releaseExchangeLock()
        pendingUserAction = null
        sessionBlocked = true
        updateDiagnosticsMeta(errorCode = "auth_expired", nowMs = nowMs)
        finish("missing_auth", message = fallbackMessage ?: "授权凭证已失效，请重新粘贴有效链接")
    }

    private fun cancelWork() {
        revision++
        cancelTouch?.invoke()
        cancelTouch = null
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
        reacquireBaselinePrefix = ""
        reacquireBaselineSuffix = ""
        acquireAllowedAt = 0L
        acquireSoftResetUsed = false
        acquireMissingBtnSince = 0L
        resetExchangeState()
    }

    fun pause() {
        paused = true
        cancelWork()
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
                "loading" -> return false
                "active", "ready", "ended" -> begin("observe")
            }
        }
        return true
    }

    private fun begin(command: String) {
        goal = command
        entry = Attempts()
        action = Attempts()
        confirmAction = Attempts()
        acquireMissingBtnSince = 0L
        if (command == "acquire" && acquireAllowedAt > 0L) {
            action.delayUntil(acquireAllowedAt)
        }
        polling = true
        schedule()
    }

    private fun schedule() {
        cancelWork()
        // Complete manual actions before Flutter's 13 s fallback can show failure controls.
        val delay = if (goal == "initial" || goal == "idle" || goal == "observe") SESSION_TIMEOUT_MS else 12_000L
        handler.postDelayed(timeout, delay)
        handler.post(poll)
    }

    private fun finish(status: String, data: JSONObject? = null, message: String? = null) {
        val finishedGoal = goal
        cancelWork()
        releaseExchangeLock()
        pendingUserAction = null
        acquireMissingBtnSince = 0L
        polling = false
        if (status == "active" || status == "ready" || status == "ended") {
            entry = Attempts()
            action = Attempts()
            confirmAction = Attempts()
        }
        reacquireBaselinePrefix = ""
        reacquireBaselineSuffix = ""
        var readyCooldownSeconds = 0
        if (status == "ready") {
            prefix = ""
            if (finishedGoal == "end") {
                acquireAllowedAt = SystemClock.uptimeMillis() + POST_END_ACQUIRE_COOLDOWN_MS
                readyCooldownSeconds = (POST_END_ACQUIRE_COOLDOWN_MS / 1000L).toInt()
            }
        } else if (status == "active" || status == "ended") {
            val value = data?.optString("prefix").orEmpty()
            if (value.matches(Regex("[0-9]{2}"))) prefix = value
        }
        publish(status, data, message, readyCooldownSeconds)
    }

    private fun manual(message: String = "请在原网页完成验证或查看用水码") {
        finish("need_manual", message = message)
    }

    private fun publish(
        status: String,
        data: JSONObject? = null,
        message: String? = null,
        readyCooldownSeconds: Int = 0,
    ) {
        val cooldownSeconds = when (status) {
            "active" -> data?.optInt("cooldownSeconds") ?: 0
            "ready", "ended" -> readyCooldownSeconds
            else -> 0
        }
        val state = mapOf(
            "status" to status,
            "prefix" to if (status == "active" || status == "ended") prefix else "",
            "suffix" to if (status == "active") (data?.optString("suffix") ?: "") else "",
            "remainingUses" to if (status == "active") data?.optInt("remainingUses", -1)?.takeIf { it >= 0 } else null,
            "validityText" to if (status == "active") (data?.opt("validityText") as? String) else null,
            "cooldownSeconds" to cooldownSeconds,
            "message" to message,
        )
        last = state
        emit(state)
    }

    private fun formatCoord(v: Double): String = if (v.isFinite()) v.roundToInt().toString() else "-1"

    private fun resolveTapPoint(view: WebView, data: JSONObject): Triple<Double, Double, String> {
        val rawX = data.optDouble("x")
        val rawY = data.optDouble("y")
        val vw = data.optDouble("vw")
        val vh = data.optDouble("vh")
        val dpr = data.optDouble("dpr")
        val useViewport = vw.isFinite() && vh.isFinite() && vw > 0.0 && vh > 0.0
        val px = when {
            !rawX.isFinite() -> Double.NaN
            useViewport -> (rawX / vw) * view.width
            dpr.isFinite() && dpr > 0.0 -> rawX * dpr
            else -> Double.NaN
        }
        val py = when {
            !rawY.isFinite() -> Double.NaN
            useViewport -> (rawY / vh) * view.height
            dpr.isFinite() && dpr > 0.0 -> rawY * dpr
            else -> Double.NaN
        }
        val coord = "${formatCoord(rawX)},${formatCoord(rawY)}/" +
            "${formatCoord(if (useViewport) vw else 0.0)},${formatCoord(if (useViewport) vh else 0.0)}" +
            "->${formatCoord(px)},${formatCoord(py)}"
        return Triple(px, py, coord)
    }

    private fun nativeTap(view: WebView, data: JSONObject): Boolean {
        if (!view.isAttachedToWindow) {
            diagnostics.tap("native_not_attached", "")
            return false
        }
        if (!view.isShown) {
            diagnostics.tap("native_not_shown", "")
            return false
        }
        if (!view.isEnabled) {
            diagnostics.tap("native_disabled", "")
            return false
        }
        if (view.width < 2 || view.height < 2) {
            diagnostics.tap("native_zero_size", "")
            return false
        }
        val (px, py, coord) = resolveTapPoint(view, data)
        if (!px.isFinite() || !py.isFinite() ||
            px !in 0.0..view.width.toDouble() || py !in 0.0..view.height.toDouble()
        ) {
            diagnostics.tap("native_oob", coord)
            return false
        }
        val x = px.toFloat().coerceIn(1f, view.width - 1f)
        val y = py.toFloat().coerceIn(1f, view.height - 1f)
        val down = SystemClock.uptimeMillis()
        val finger = MotionEvent.PointerProperties().apply {
            id = 0
            toolType = MotionEvent.TOOL_TYPE_FINGER
        }
        val point = MotionEvent.PointerCoords().also {
            it.x = x
            it.y = y
            it.size = 1f
        }
        fun dispatch(type: Int): Boolean {
            point.pressure = if (type == MotionEvent.ACTION_DOWN) 1f else 0f
            val event = MotionEvent.obtain(
                down, SystemClock.uptimeMillis(), type, 1, arrayOf(finger), arrayOf(point),
                0, 0, 1f, 1f, 0, 0, InputDevice.SOURCE_TOUCHSCREEN, 0,
            )
            return try {
                view.dispatchTouchEvent(event)
            } finally {
                event.recycle()
            }
        }
        if (!dispatch(MotionEvent.ACTION_DOWN)) {
            diagnostics.tap("native_down_rejected", coord)
            return false
        }
        diagnostics.tap("native_ok", coord)
        cancelTouch = { dispatch(MotionEvent.ACTION_CANCEL) }
        handler.postDelayed({
            cancelTouch = null
            dispatch(if (view.isAttachedToWindow) MotionEvent.ACTION_UP else MotionEvent.ACTION_CANCEL)
        }, 45L)
        return true
    }

    private fun tap(view: WebView, data: JSONObject) {
        val kind = data.optString("kind")
        val attempts = when {
            kind == "entry" -> entry
            kind == "end_confirm" && goal == "end" -> confirmAction
            kind == goal && kind in setOf("acquire", "reacquire", "end") -> action
            else -> return
        }
        val now = SystemClock.uptimeMillis()
        if (!attempts.ready(now)) return
        attempts.record(now)
        if (kind == "end" || kind == "end_confirm") confirmUntil = now + END_CONFIRM_WINDOW_MS
        // Alternate methods instead of double-tapping a potentially slow page.
        val preferFallback = data.optBoolean("preferFallback")
        val forceFallback = attempts.count == 2 || preferFallback
        if (forceFallback || !nativeTap(view, data)) {
            if (forceFallback) {
                val (_, _, coord) = resolveTapPoint(view, data)
                diagnostics.tap("fallback", coord)
            }
            view.evaluateJavascript("window.__renaiWaterFallback && window.__renaiWaterFallback('$kind')", null)
        }
    }

    private fun sync() {
        val view = web ?: return
        if (paused || !polling) return
        val ticket = revision
        val now = SystemClock.uptimeMillis()
        val args = "'$goal', ${entry.ready(now)}, ${action.ready(now)}, ${entry.count}, ${action.count}"
        view.evaluateJavascript("$script($args)") { result ->
            if (ticket != revision || view !== web || paused) return@evaluateJavascript
            val data = runCatching { JSONObject(result.orEmpty()) }.getOrNull()
            diagnostics.size(view)
            diagnostics.location(view.url)
            capturePrimaryEntryUrl(view.url)
            if (data != null) {
                diagnostics.record(data)
                val status = data.optString("status")
                val baselinePrefix = reacquireBaselinePrefix.ifEmpty { prefix }
                val baselineSuffix = reacquireBaselineSuffix.ifEmpty { (last?.get("suffix") as? String).orEmpty() }
                val hasBaseline = baselinePrefix.isNotEmpty() || baselineSuffix.isNotEmpty()
                val changed = if (hasBaseline) {
                    data.optString("prefix") != baselinePrefix || data.optString("suffix") != baselineSuffix
                } else {
                    action.count > 0
                }
                // A new code can arrive between retries while the same button remains visible.
                if (goal == "reacquire" && changed && data.has("suffix") &&
                    (status == "active" || status == "need_tap")
                ) return@evaluateJavascript finish("active", data)
                when (status) {
                    "blocked" -> return@evaluateJavascript finishBlocked(
                        errorCode = "waf_blocked",
                        message = data.optString("message").ifBlank { WAF_BLOCKED_MESSAGE },
                    )
                    "missing_auth" -> return@evaluateJavascript handleAuthExpired(
                        "missing_auth",
                        data.optString("message").takeIf { it.isNotBlank() },
                    )
                    "need_tap" -> tap(view, data)
                    "need_manual" -> {
                        if (data.optString("reason") == "missing_auth") {
                            return@evaluateJavascript handleAuthExpired(
                                "need_manual",
                                data.optString("message").ifBlank { "链接缺少融合凭证，请重新粘贴最初的一级入口链接" },
                            )
                        }
                        return@evaluateJavascript manual(
                            data.optString("message").ifBlank { "请在原网页完成验证或查看用水码" },
                        )
                    }
                    "ready", "ended" -> if (goal == "initial" || goal == "idle" || goal == "end" || goal == "observe") {
                        return@evaluateJavascript finish("ready", data)
                    }
                    "active" -> if (goal != "end" && goal != "reacquire") {
                        return@evaluateJavascript finish("active", data)
                    }
                }
                val inDetailPage = data.optBoolean("inDetail") ||
                    (!data.optBoolean("hasEntryBtn") && status in setOf("waiting", "ready", "ended"))
                if (goal == "acquire" &&
                    status in setOf("waiting", "ready", "ended") &&
                    action.count == 0 &&
                    !data.optBoolean("hasAcquireBtn") &&
                    !data.optBoolean("hasEntryBtn") &&
                    inDetailPage &&
                    !acquireSoftResetUsed
                ) {
                    if (acquireMissingBtnSince == 0L) {
                        acquireMissingBtnSince = now
                    } else if (now - acquireMissingBtnSince >= ACQUIRE_SOFT_RESET_DELAY_MS) {
                        if (triggerAcquireSoftReset()) return@evaluateJavascript
                    }
                } else {
                    acquireMissingBtnSince = 0L
                }
            }
            if (ticket == revision) handler.postDelayed(poll, 350)
        }
    }

    fun triggerAction(action: String?): Boolean {
        if (web == null || paused || polling || action == null) return false
        val allowed = when (action) {
            "acquire" -> last?.get("status") in setOf("ready", "ended")
            "reacquire", "end" -> last?.get("status") == "active"
            else -> false
        }
        if (!allowed) return false
        if (action == "reacquire") {
            reacquireBaselinePrefix = prefix
            reacquireBaselineSuffix = (last?.get("suffix") as? String).orEmpty()
        }
        if (isAuthExchangeEntry && action in setOf("acquire", "reacquire")) {
            val nowMs = System.currentTimeMillis()
            if (prefs.getUsableCachedEntryUrl(nowMs) == null) {
                return startOnDemandExchange(pendingAction = action, nowMs = nowMs)
            }
        }
        begin(action)
        return true
    }

    private inner class Client : WaterPageClient() {
        override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest): Boolean {
            if (view === web) capturePrimaryEntryUrl(request.url?.toString())
            return super.shouldOverrideUrlLoading(view, request)
        }

        @Deprecated("For older WebViews")
        @Suppress("DEPRECATION")
        override fun shouldOverrideUrlLoading(view: WebView, url: String): Boolean {
            if (view === web) capturePrimaryEntryUrl(url)
            return super.shouldOverrideUrlLoading(view, url)
        }

        override fun onPageStarted(view: WebView, url: String?, favicon: Bitmap?) {
            if (view !== web) return
            diagnostics.location(url)
            capturePrimaryEntryUrl(url)
        }

        override fun doUpdateVisitedHistory(view: WebView, url: String?, isReload: Boolean) {
            if (view !== web) return
            diagnostics.location(url)
            capturePrimaryEntryUrl(url)
        }

        // A slow subresource may delay onPageFinished even though the menu is ready.
        override fun onPageCommitVisible(view: WebView, url: String?) = pageReady(view, url)

        override fun onPageFinished(view: WebView, url: String?) = pageReady(view, url)

        private fun pageReady(view: WebView, url: String?) {
            if (view !== web) return
            diagnostics.location(url)
            capturePrimaryEntryUrl(url)
            if (!paused && !polling && !sessionBlocked && last?.get("status") == "loading") {
                val nextGoal = pendingUserAction ?: "initial"
                pendingUserAction = null
                begin(nextGoal)
            }
        }

        override fun onReceivedError(view: WebView, request: WebResourceRequest, error: WebResourceError) {
            if (view !== web) return
            diagnostics.error("onReceivedError", error.errorCode)
            if (request.isForMainFrame && !sessionBlocked && last?.get("status") != "missing_auth") {
                updateDiagnosticsMeta(errorCode = "web_error")
                manual()
            }
        }

        override fun onReceivedHttpError(
            view: WebView, request: WebResourceRequest, errorResponse: WebResourceResponse,
        ) {
            if (view !== web) return
            diagnostics.error("onReceivedHttpError", errorResponse.statusCode)
            if (!request.isForMainFrame || sessionBlocked) return
            when (errorResponse.statusCode) {
                401 -> handleAuthExpired("missing_auth")
                403, 429 -> {
                    val code = if (errorResponse.statusCode == 403) "http_403" else "http_429"
                    finishBlocked(errorCode = code, message = WAF_BLOCKED_MESSAGE)
                }
                in 500..599 -> {
                    updateDiagnosticsMeta(errorCode = "http_${errorResponse.statusCode}")
                    manual("水控服务暂时异常，请稍后重试或查看原网页")
                }
            }
        }

        override fun onReceivedSslError(view: WebView, handler: SslErrorHandler, error: SslError) {
            handler.cancel()
            if (view === web) {
                diagnostics.error("onReceivedSslError", error.primaryError)
                if (!sessionBlocked) {
                    updateDiagnosticsMeta(errorCode = "ssl_error")
                    manual("网页证书校验失败，请检查网络或关闭代理后重试")
                }
            }
        }

        override fun onRenderProcessGone(view: WebView, detail: RenderProcessGoneDetail): Boolean {
            if (view === web) {
                stopSession()
                updateDiagnosticsMeta(errorCode = "render_gone")
                publish("error")
            }
            return true
        }
    }

    private inner class Chrome : WaterChromeClient() {
        private fun handleDialogMessage(message: String?): Boolean {
            if (message.isNullOrBlank()) return false
            if (BLOCKED_PATTERN.containsMatchIn(message)) {
                finishBlocked(errorCode = "waf_blocked", message = WAF_BLOCKED_MESSAGE)
                return true
            }
            if (AUTH_EXPIRED_PATTERN.containsMatchIn(message)) {
                handleAuthExpired("missing_auth")
                return true
            }
            return false
        }

        override fun onJsAlert(view: WebView, url: String?, message: String?, result: JsResult): Boolean {
            result.confirm()
            if (view === web) handleDialogMessage(message)
            return true
        }

        override fun onJsConfirm(view: WebView, url: String?, message: String?, result: JsResult): Boolean {
            if (view !== web) {
                result.cancel()
                return true
            }
            if (handleDialogMessage(message)) {
                result.cancel()
                return true
            }
            val ending = goal == "end" && (polling || SystemClock.uptimeMillis() < confirmUntil)
            if (ending) {
                result.confirm()
            } else {
                result.cancel()
            }
            return true
        }
    }
}

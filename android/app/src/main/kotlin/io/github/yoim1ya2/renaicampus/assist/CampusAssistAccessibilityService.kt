package io.github.yoim1ya2.renaicampus.assist

import android.accessibilityservice.AccessibilityService
import android.accessibilityservice.GestureDescription
import android.app.KeyguardManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Path
import android.graphics.Rect
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.provider.Settings
import android.text.TextUtils
import android.util.Log
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityNodeInfo
import android.view.accessibility.AccessibilityWindowInfo
import android.view.inputmethod.InputMethodManager
import java.text.Normalizer
import java.util.Locale

private const val MAX_SCAN_NODES = 600
private const val MAX_SCAN_DEPTH = 40
private const val MAX_CHILDREN_PER_NODE = 200
/** 全局前台会话的广告处理窗口：从确认新应用进入前台起算（4.5s 短窗口）。 */
private const val GLOBAL_SCAN_WINDOW_MS = 4_500L
private const val GLOBAL_POLL_MS = 180L
private const val GLOBAL_SKIP_COOLDOWN_MS = 2_000L
private const val GLOBAL_GESTURE_FALLBACK_DELAY_MS = 250L
private const val GLOBAL_GESTURE_VERIFY_DELAY_MS = 200L
private const val GLOBAL_VERIFY_NULL_ROOT_RETRY_MS = 150L
private const val GLOBAL_VERIFY_MAX_NULL_RETRIES = 2
private const val GLOBAL_POSITION_TOLERANCE_PX = 48
private const val GLOBAL_SKIP_MAX_TEXT_LEN = 8
private const val GLOBAL_CLICK_MAX_PARENT_HOPS = 3
private const val TAG_AD_SKIP = "RenaiAdSkip"
private const val TAP_DURATION_MS = 50L

private enum class SensitiveKind { LOGIN, PAYMENT, AUTHORIZATION }

/** 只规范化空白、换行与全半角（NFKC），供完整标签比较。 */
private fun normalizeLabel(raw: String): String =
    Normalizer.normalize(raw, Normalizer.Form.NFKC).filterNot { it.isWhitespace() }

private val LOGIN_EXACT_TEXTS = setOf(
    "登录", "立即登录", "登录/注册", "手机号登录", "验证码登录", "密码登录", "账号登录",
    "一键登录", "账号密码登录", "微信登录", "QQ登录",
).map(::normalizeLabel).toSet()
private val LOGIN_HINT_TEXTS = listOf(
    "请输入手机号", "请输入账号", "请输入密码", "请输入验证码", "获取验证码", "忘记密码",
).map(::normalizeLabel)
private val STRONG_PAYMENT_TEXTS = setOf(
    "确认支付", "立即支付", "请输入支付密码", "输入支付密码", "支付密码", "指纹支付", "面容支付",
    "刷脸支付", "收银台", "向商家付款", "出示付款码", "付款码加载失败", "支付中", "正在支付",
    "支付验证", "验证支付", "支付校验", "确认扣款", "确认转账",
).map(::normalizeLabel).toSet()
private val WEAK_PAYMENT_TITLES = setOf("付款码", "我的付款码", "收付款", "一码付", "付款二维码")
    .map(::normalizeLabel).toSet()
private val PAYMENT_CONFIRM_TEXTS = setOf(
    "确认充值", "立即充值", "充值确认", "确认提现", "立即提现", "提现确认", "充值订单确认",
    "确认付款", "立即付款", "确认转账", "立即转账", "确认购买", "立即购买", "余额支付",
).map(::normalizeLabel).toSet()
private val AUTH_TEXTS = setOf(
    "身份验证", "身份认证", "人脸识别", "人脸验证", "指纹验证", "面容验证", "手势验证", "安全验证",
    "请输入验证码", "输入验证码", "验证身份", "请验证身份", "授权登录", "授权确认", "授权申请",
    "第三方授权", "用户授权", "允许授权", "权限申请", "申请权限",
).map(::normalizeLabel).toSet()
private val TUTORIAL_TEXTS = setOf(
    "新手指引", "新手引导", "操作引导", "使用教程", "跳过教程", "开始体验", "立即体验",
).map(::normalizeLabel).toSet()
private val MEDIA_TEXTS = setOf("上一首", "下一首", "播放", "暂停", "继续播放")
    .map(::normalizeLabel).toSet()

private val DIGIT_RUN_REGEX = Regex("\\d+")

private class UiNode(
    val node: AccessibilityNodeInfo,
    val parentIndex: Int,
    val depth: Int,
    val text: String,
    val description: String,
    val viewId: String,
    val className: String,
    val pkg: String,
    val clickable: Boolean,
    val enabled: Boolean,
    val visible: Boolean,
    val editable: Boolean,
    val password: Boolean,
    val focused: Boolean,
    val bounds: Rect,
)

/** 仅保存窗口几何副本；原始 AccessibilityWindowInfo 在扫描结束时统一释放。 */
private class WindowGeometry(
    val id: Int,
    val layer: Int,
    val type: Int,
    val displayId: Int,
    val bounds: Rect,
    val visible: Boolean,
) {
    fun isInputMethod(): Boolean = type == AccessibilityWindowInfo.TYPE_INPUT_METHOD
}

/** 单个窗口的可操作节点快照；原始节点只在当前评估周期内持有，结束时统一释放。 */
private class WindowScan(
    val windowId: Int,
    val layer: Int,
    val windowBounds: Rect,
    val displayId: Int,
    val type: Int,
    val nodes: ArrayList<UiNode>,
    val clickableCounts: IntArray,
    val allWindows: List<WindowGeometry>,
) {
    val pkg: String get() = nodes.firstOrNull()?.pkg.orEmpty()
    private var released = false

    fun release() {
        if (released) return
        released = true
        for (n in nodes) recycleNodeSafe(n.node)
        nodes.clear()
    }
}

/** 一次窗口集合扫描结果。windows 仅包含前台同包可扫描窗口；几何列表包含全部窗口用于遮挡判断。 */
private class ServiceScan(
    val foregroundPackage: String,
    val windows: List<WindowScan>,
    val geometry: List<WindowGeometry>,
    val topOperable: WindowScan?,
    val regularImePresent: Boolean,
) {
    private var released = false

    fun release() {
        if (released) return
        released = true
        for (w in windows) w.release()
    }
}

/**
 * 全局开屏跳过纯文本匹配器（无 Android 依赖，供单测直接校验）。
 * 规则：NFKC 归一化、忽略大小写、去首尾空白，原文长度 <= 8；
 * 仅命中「跳过广告 / 关闭广告 / 跳过 / skip」及其合法倒计时形态，排除正文与引导文案。
 */
internal object GlobalAdSkipMatcher {
    private val SKIP_AD_REGEX = Regex(
        "^(?:(?:点击)?跳过广告(?:\\d{1,2}(?:s|秒)?)?|\\d{1,2}(?:s|秒)?后?跳过广告)$",
    )
    private val CLOSE_AD_REGEX = Regex(
        "^(?:关闭广告(?:\\d{1,2}(?:s|秒)?)?|\\d{1,2}(?:s|秒)?后?关闭广告)$",
    )
    private val SKIP_CN_REGEX = Regex(
        "^(?:(?:点击)?跳过(?:\\d{1,2}(?:s|秒)?)?|\\d{1,2}(?:s|秒)?后?跳过)$",
    )
    private val SKIP_EN_REGEX = Regex(
        "^(?:skip(?:ad)?(?:\\d{1,2}s?)?|\\d{1,2}s?skip(?:ad)?)$",
    )

    data class Result(val rule: String, val score: Int)

    fun matchTextAndDesc(text: String, description: String): Result? {
        val textMatch = matchSingle(text, "text", sourceBonus = 2)
        val descMatch = matchSingle(description, "desc", sourceBonus = 0)
        return when {
            textMatch == null -> descMatch
            descMatch == null -> textMatch
            textMatch.score >= descMatch.score -> textMatch
            else -> descMatch
        }
    }

    internal fun matchSingle(raw: String, source: String, sourceBonus: Int = 0): Result? {
        if (raw.isEmpty()) return null
        val trimmed = Normalizer.normalize(raw, Normalizer.Form.NFKC).trim()
        if (trimmed.isEmpty() || trimmed.length > GLOBAL_SKIP_MAX_TEXT_LEN) return null
        val compact = trimmed.lowercase(Locale.ROOT).filterNot { ch ->
            ch.isWhitespace() || ch == '|' || ch == '丨' || ch == '·' || ch == '•' ||
                ch == '(' || ch == ')' || ch == '（' || ch == '）' ||
                ch == '>' || ch == '›' || ch == '»'
        }
        if (compact.isEmpty()) return null
        return when {
            SKIP_AD_REGEX.matches(compact) -> Result("$source:skip_ad", 40 + sourceBonus)
            CLOSE_AD_REGEX.matches(compact) -> Result("$source:close_ad", 35 + sourceBonus)
            SKIP_CN_REGEX.matches(compact) -> Result("$source:skip_cn", 30 + sourceBonus)
            SKIP_EN_REGEX.matches(compact) -> Result("$source:skip_en", 25 + sourceBonus)
            else -> null
        }
    }

    fun isAreaWithinQuarter(
        width: Int,
        height: Int,
        screenWidth: Int,
        screenHeight: Int,
    ): Boolean {
        if (width <= 0 || height <= 0 || screenWidth <= 0 || screenHeight <= 0) return false
        val nodeArea = width.toLong() * height.toLong()
        val screenArea = screenWidth.toLong() * screenHeight.toLong()
        return nodeArea > 0L && screenArea > 0L && nodeArea * 4L <= screenArea
    }
}

private class GlobalSkipMatch(
    val index: Int,
    val rule: String,
    val score: Int,
    val signature: String,
    val bounds: Rect,
)

private class GlobalSkipPending(
    val sessionId: Long,
    val packageName: String,
    val rule: String,
    val signature: String,
    val bounds: Rect,
    val clickedAtMs: Long,
) {
    var actionClickAccepted: Boolean = false
    var gestureAttempted: Boolean = false
    var gestureToken: Long = 0L
    var gestureCompleted: Boolean = false
    var nullRootRetries: Int = 0
    var counted: Boolean = false
}

class CampusAssistAccessibilityService : AccessibilityService() {

    companion object {
        @Volatile
        private var connectedInstance: CampusAssistAccessibilityService? = null

        internal fun connectedService(): CampusAssistAccessibilityService? {
            val instance = connectedInstance ?: return null
            return if (instance.initialized) instance else null
        }

        fun isConnected(): Boolean = connectedService() != null

        /** 按完整组件名核对系统启用列表；启用不等于已经连接。 */
        fun isEnabledInSettings(context: Context): Boolean {
            return try {
                val resolver = context.applicationContext.contentResolver
                val enabled = Settings.Secure.getInt(
                    resolver, Settings.Secure.ACCESSIBILITY_ENABLED, 0,
                )
                if (enabled != 1) return false
                val services = Settings.Secure.getString(
                    resolver, Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES,
                ) ?: return false
                val expected = ComponentName(
                    context.applicationContext,
                    CampusAssistAccessibilityService::class.java,
                )
                val splitter = TextUtils.SimpleStringSplitter(':')
                splitter.setString(services)
                while (splitter.hasNext()) {
                    val component = ComponentName.unflattenFromString(splitter.next()) ?: continue
                    val className = if (component.className.startsWith(".")) {
                        component.packageName + component.className
                    } else {
                        component.className
                    }
                    if (component.packageName == expected.packageName && className == expected.className) {
                        return true
                    }
                }
                false
            } catch (_: Exception) {
                false
            }
        }
    }

    private val prefs: CampusAssistPrefs get() = CampusAssistPrefs.getInstance(applicationContext)
    private val mainHandler = Handler(Looper.getMainLooper())

    private var initialized = false

    // ---- 前台会话：从确认真实应用进入前台开始，到确认切离/锁屏/服务断开结束 ----
    private var baselineEstablished = false
    private var currentForegroundPkg: String? = null
    private var foregroundChangedAtMs = 0L
    private var sessionId = 0L

    // ---- 全局开屏跳过短窗口状态 ----
    private var globalWindowActive = false
    private var globalWindowPkg: String? = null
    private var globalWindowSessionId = -1L
    private var globalWindowStartedAtMs = 0L
    private var globalWindowEndMs = 0L
    private var globalPollRunnable: Runnable? = null
    private var globalVerifyRunnable: Runnable? = null
    private var globalPendingSkip: GlobalSkipPending? = null
    private val globalSkipCooldownUntilMs = HashMap<String, Long>()
    private val globalFailedTargetKeys = HashSet<String>()

    private var imePackages: Set<String> = emptySet()
    private var imeCacheAtMs = 0L

    // 定时器、待处理手势与节点引用都不落盘，也不长期持有。
    private var evaluatePending = false
    private var gestureCounter = 0L
    private var gestureInFlightToken = 0L
    private var gestureInFlightSession = -1L
    private var gestureInFlightSinceMs = 0L

    private val isDebugBuild: Boolean
        get() = (applicationInfo.flags and android.content.pm.ApplicationInfo.FLAG_DEBUGGABLE) != 0

    // ---- 生命周期 ----

    override fun onServiceConnected() {
        super.onServiceConnected()
        initialized = true
        connectedInstance = this
        cancelScheduledEvaluate()
        stopGlobalAdWindow("service_connected")
        invalidateGesture()
        imePackages = emptySet()
        imeCacheAtMs = 0L

        // 全局跳广告关闭时不对窗口树做任何读取；仅当已开启时建立前台基线。
        if (prefs.isAdSkipEnabled()) {
            val rootPackage = readRootPackage()
            if (rootPackage != null && isRealAppPackage(rootPackage)) {
                baselineEstablished = true
                currentForegroundPkg = rootPackage
            } else {
                baselineEstablished = false
                currentForegroundPkg = null
            }
        } else {
            baselineEstablished = false
            currentForegroundPkg = null
        }
        foregroundChangedAtMs = 0L
        sessionId = 0L
    }

    override fun onUnbind(intent: Intent?): Boolean {
        handleServiceGoingAway()
        return super.onUnbind(intent)
    }

    override fun onDestroy() {
        handleServiceGoingAway()
        super.onDestroy()
    }

    override fun onInterrupt() {
        cancelScheduledEvaluate()
        stopGlobalAdWindow("interrupted")
        invalidateGesture()
    }

    private fun handleServiceGoingAway() {
        initialized = false
        cancelScheduledEvaluate()
        stopGlobalAdWindow("service_destroyed")
        invalidateGesture()
        endForegroundSessionInternal()
        baselineEstablished = false
        currentForegroundPkg = null
        foregroundChangedAtMs = 0L
        sessionId = 0L
        if (connectedInstance === this) connectedInstance = null
    }

    // ---- 事件与前台会话 ----

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        if (!initialized || event == null) return
        // 全局跳广告关闭：不读取根节点、不扫描、不调度任何复查。
        if (!prefs.isAdSkipEnabled()) return
        val type = event.eventType
        if (type != AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED &&
            type != AccessibilityEvent.TYPE_WINDOW_CONTENT_CHANGED
        ) {
            return
        }
        val now = SystemClock.elapsedRealtime()
        // 内容变化事件仅在全局开屏跳过窗口处于开启期才处理，避免后台常驻 IPC 耗电。
        if (type == AccessibilityEvent.TYPE_WINDOW_CONTENT_CHANGED) {
            if (!globalWindowActive || now >= globalWindowEndMs) {
                return
            }
        }
        if (isDeviceLocked()) {
            // 锁屏结束当前前台会话；解锁后必须重新确认进入前台。
            endForegroundSessionOnLock()
            return
        }

        val root = safeRootNode()
        var rootPackage: String? = null
        if (root != null) {
            rootPackage = try {
                root.packageName?.toString()
            } catch (_: Exception) {
                null
            }
            recycleNodeSafe(root)
        }
        if (rootPackage != null && isRealAppPackage(rootPackage)) {
            if (rootPackage != currentForegroundPkg) switchForeground(rootPackage, now)
        } else if (rootPackage == null && type == AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED) {
            val eventPackage = event.packageName?.toString()
            if (eventPackage != null && isRealAppPackage(eventPackage) &&
                eventPackage != currentForegroundPkg
            ) {
                switchForeground(eventPackage, now)
            }
        }
        scheduleEvaluate(0L)
    }

    /**
     * 真实前台应用切换：生成新会话并按规则打开全局开屏跳过短窗口。
     * 输入法、系统浮层、权限弹窗不会调用本方法，因此不会重置前台计时。
     */
    private fun switchForeground(packageName: String, now: Long) {
        if (!initialized) return
        if (!baselineEstablished) {
            baselineEstablished = true
            currentForegroundPkg = packageName
            foregroundChangedAtMs = 0L
            sessionId = 0L
            scheduleEvaluate(0L)
            return
        }
        if (packageName == currentForegroundPkg) return

        invalidateGesture()
        stopGlobalAdWindow("pkg_switch")
        currentForegroundPkg = packageName
        foregroundChangedAtMs = now
        sessionId += 1L
        maybeStartGlobalAdWindow(packageName, now)
        scheduleEvaluate(0L)
    }

    private fun endForegroundSessionInternal() {
        stopGlobalAdWindow("session_end")
        invalidateGesture()
        currentForegroundPkg = null
        foregroundChangedAtMs = 0L
        sessionId += 1L
        cancelScheduledEvaluate()
    }

    private fun endForegroundSessionOnLock() {
        if (currentForegroundPkg == null) return
        // 锁屏后解锁时即使回到同一包名，也必须重新从“进入前台”开始计新会话。
        baselineEstablished = true
        endForegroundSessionInternal()
    }

    // ---- 桥接层调用（主线程） ----

    fun onAdSkipDisabled() {
        stopGlobalAdWindow("disabled")
        cancelScheduledEvaluate()
        invalidateGesture()
    }

    fun onWhitelistChanged() {
        val pkg = currentForegroundPkg
        if (pkg != null && prefs.isWhitelisted(pkg)) {
            stopGlobalAdWindow("whitelisted")
            cancelScheduledEvaluate()
            invalidateGesture()
        } else if (initialized) {
            scheduleEvaluate(0L)
        }
    }

    // ---- 调度 ----

    private val evaluateCallback = Runnable {
        evaluatePending = false
        if (initialized) evaluateGlobal(SystemClock.elapsedRealtime())
    }

    private fun scheduleEvaluate(delayMs: Long) {
        if (!initialized) return
        if (evaluatePending) {
            if (delayMs > 0L) return
            mainHandler.removeCallbacks(evaluateCallback)
            evaluatePending = false
        }
        val delay = if (delayMs > 0L) delayMs else 0L
        evaluatePending = true
        mainHandler.postDelayed(evaluateCallback, delay)
    }

    private fun cancelScheduledEvaluate() {
        mainHandler.removeCallbacks(evaluateCallback)
        evaluatePending = false
    }

    // ---- 全局开屏跳过 ----

    private fun logAdSkip(message: String) {
        if (isDebugBuild) {
            Log.i(TAG_AD_SKIP, message)
        }
    }

    private fun isGlobalEligiblePackage(packageName: String): Boolean {
        if (packageName.isBlank()) return false
        if (packageName == applicationContext.packageName) return false
        if (packageName == CampusAssistPrefs.SYSTEM_UI_PACKAGE) return false
        if (packageName.lowercase(Locale.ROOT).startsWith("com.android.systemui.")) return false
        if (!isRealAppPackage(packageName)) return false
        if (prefs.isDefaultHomePackage(packageName)) return false
        if (prefs.isWhitelisted(packageName)) return false
        return true
    }

    private fun pruneGlobalCooldowns(now: Long) {
        val it = globalSkipCooldownUntilMs.entries.iterator()
        while (it.hasNext()) {
            if (now >= it.next().value) it.remove()
        }
    }

    private fun maybeStartGlobalAdWindow(packageName: String, now: Long) {
        if (!initialized || !prefs.isAdSkipEnabled()) return
        if (!baselineEstablished || sessionId <= 0L) return
        if (isDeviceLocked()) return
        if (!isGlobalEligiblePackage(packageName)) return

        pruneGlobalCooldowns(now)
        val cooldownUntil = globalSkipCooldownUntilMs[packageName] ?: 0L
        if (now < cooldownUntil) {
            logAdSkip("skip_cooldown pkg=$packageName remainMs=${cooldownUntil - now}")
            return
        }

        stopGlobalAdWindow("restart")
        globalWindowActive = true
        globalWindowPkg = packageName
        globalWindowSessionId = sessionId
        globalWindowStartedAtMs = now
        globalWindowEndMs = now + GLOBAL_SCAN_WINDOW_MS
        globalFailedTargetKeys.clear()
        logAdSkip("window_open pkg=$packageName windowMs=$GLOBAL_SCAN_WINDOW_MS pollMs=$GLOBAL_POLL_MS")
        ensureGlobalPollScheduled(now)
    }

    private fun stopGlobalAdWindow(reason: String) {
        globalPollRunnable?.let(mainHandler::removeCallbacks)
        globalPollRunnable = null
        globalVerifyRunnable?.let(mainHandler::removeCallbacks)
        globalVerifyRunnable = null
        val wasActive = globalWindowActive
        val pkg = globalWindowPkg
        val startedAt = globalWindowStartedAtMs
        globalWindowActive = false
        globalWindowPkg = null
        globalWindowSessionId = -1L
        globalWindowStartedAtMs = 0L
        globalWindowEndMs = 0L
        globalPendingSkip = null
        globalFailedTargetKeys.clear()
        clearGestureInFlight()
        if (wasActive && pkg != null && reason != "timeout" && reason != "skipped") {
            val elapsed = (SystemClock.elapsedRealtime() - startedAt).coerceAtLeast(0L)
            logAdSkip("window_close pkg=$pkg reason=$reason elapsedMs=$elapsed")
        }
    }

    private fun ensureGlobalPollScheduled(now: Long) {
        if (!initialized || !globalWindowActive) return
        if (globalPollRunnable != null) return
        if (now >= globalWindowEndMs) return
        val runnable = object : Runnable {
            override fun run() {
                globalPollRunnable = null
                if (!initialized || !globalWindowActive) return
                val tickNow = SystemClock.elapsedRealtime()
                if (!prefs.isAdSkipEnabled()) {
                    stopGlobalAdWindow("disabled")
                    return
                }
                if (isDeviceLocked()) {
                    stopGlobalAdWindow("locked")
                    return
                }
                val pkg = globalWindowPkg
                if (pkg == null || pkg != currentForegroundPkg || sessionId != globalWindowSessionId) {
                    stopGlobalAdWindow("pkg_switch")
                    return
                }
                if (!isGlobalEligiblePackage(pkg)) {
                    stopGlobalAdWindow("ineligible")
                    return
                }
                if (globalPendingSkip == null && tickNow >= globalWindowEndMs) {
                    logAdSkip("window_timeout pkg=$pkg elapsedMs=${tickNow - globalWindowStartedAtMs}")
                    stopGlobalAdWindow("timeout")
                    return
                }
                if (globalPendingSkip == null) {
                    evaluateGlobal(tickNow)
                }
                val afterNow = SystemClock.elapsedRealtime()
                if (globalWindowActive && afterNow < globalWindowEndMs) {
                    globalPollRunnable = this
                    mainHandler.postDelayed(this, GLOBAL_POLL_MS)
                } else if (globalWindowActive && globalPendingSkip == null) {
                    logAdSkip("window_timeout pkg=$pkg elapsedMs=${afterNow - globalWindowStartedAtMs}")
                    stopGlobalAdWindow("timeout")
                }
            }
        }
        globalPollRunnable = runnable
        mainHandler.postDelayed(runnable, GLOBAL_POLL_MS)
    }

    private fun evaluateGlobal(now: Long) {
        if (!initialized || !prefs.isAdSkipEnabled()) return
        if (!globalWindowActive) return
        if (!baselineEstablished || sessionId <= 0L) {
            stopGlobalAdWindow("suppressed")
            return
        }
        if (isDeviceLocked()) {
            endForegroundSessionOnLock()
            return
        }
        val packageName = globalWindowPkg ?: run {
            stopGlobalAdWindow("no_pkg")
            return
        }
        if (packageName != currentForegroundPkg || sessionId != globalWindowSessionId) {
            stopGlobalAdWindow("pkg_switch")
            return
        }
        if (!isGlobalEligiblePackage(packageName)) {
            stopGlobalAdWindow("ineligible")
            return
        }
        // 已有待验证/在途手势的跳过动作：等待 250ms 验证或回调，避免连点。
        if (globalPendingSkip != null) return
        if (now >= globalWindowEndMs) {
            logAdSkip("window_timeout pkg=$packageName elapsedMs=${now - globalWindowStartedAtMs}")
            stopGlobalAdWindow("timeout")
            return
        }
        val cooldownUntil = globalSkipCooldownUntilMs[packageName] ?: 0L
        if (now < cooldownUntil) {
            stopGlobalAdWindow("cooldown")
            return
        }

        val root = safeRootNode() ?: return
        var serviceScan: ServiceScan? = null
        var rootHandedOver = false
        try {
            val rootPackage = root.packageName?.toString() ?: return
            if (rootPackage != packageName) {
                if (isRealAppPackage(rootPackage)) switchForeground(rootPackage, now)
                return
            }
            val scan = buildServiceScan(root, packageName)
                ?: buildFallbackRootScan(root, packageName)
                ?: return
            rootHandedOver = true
            serviceScan = scan
            // 存在顶层遮挡窗口（权限弹窗/系统对话框）时 topOperable 为 null，不得回退穿透点击。
            val top = scan.topOperable ?: return
            if (detectSensitivePage(top) != null ||
                isInputActive(top, scan.regularImePresent) ||
                isTutorialOrMediaPage(top)
            ) return

            val dm = resources.displayMetrics
            val screenW = dm.widthPixels
            val screenH = dm.heightPixels
            val match = findGlobalSkipMatch(top, packageName, screenW, screenH) ?: return
            val targetKey = globalTargetKey(match.signature, match.bounds)
            if (globalFailedTargetKeys.contains(targetKey)) return

            val b = match.bounds
            logAdSkip(
                "hit pkg=$packageName rule=${match.rule} " +
                    "bounds=[${b.left},${b.top},${b.right},${b.bottom}] size=${b.width()}x${b.height()}",
            )

            val nowAction = SystemClock.elapsedRealtime()
            val pending = GlobalSkipPending(
                sessionId = sessionId,
                packageName = packageName,
                rule = match.rule,
                signature = match.signature,
                bounds = Rect(b),
                clickedAtMs = nowAction,
            )

            // 一级点击：自身或向上最多 3 层可点击父节点（父节点同样受面积 <= 1/4 约束）。
            val clickable = findGlobalClickableTarget(
                scan = top,
                startIndex = match.index,
                expectedPackage = packageName,
                screenWidth = screenW,
                screenHeight = screenH,
                maxHops = GLOBAL_CLICK_MAX_PARENT_HOPS,
            )
            if (clickable != null) {
                val (clickableIndex, hops) = clickable
                val ok = tryNodeClick(top.nodes[clickableIndex].node)
                logAdSkip("click pkg=$packageName method=ACTION_CLICK hops=$hops rule=${match.rule} ok=$ok")
                if (ok) {
                    pending.actionClickAccepted = true
                    globalPendingSkip = pending
                    scheduleGlobalVerify(pending, GLOBAL_GESTURE_FALLBACK_DELAY_MS)
                    return
                }
            }

            // 二级兜底：无可用可点击节点或 ACTION_CLICK 返回 false，立即降级为手势中心短按（50ms）。
            val safeBounds = safeGestureBoundsForGlobal(b, top.windowBounds, screenW, screenH)
            if (safeBounds == null) {
                globalFailedTargetKeys.add(targetKey)
                return
            }
            val reason = if (clickable != null) "action_click_false" else "no_clickable_node"
            globalPendingSkip = pending
            dispatchGlobalGestureFallback(pending, safeBounds, reason, targetKey)
        } catch (_: Exception) {
            // 失效节点或窗口切换：本轮忽略，等待下一次事件/180ms 轮询。
        } finally {
            val s = serviceScan
            if (s != null) {
                s.release()
            } else if (!rootHandedOver) {
                recycleNodeSafe(root)
            }
        }
    }

    private fun buildFallbackRootScan(root: AccessibilityNodeInfo, expectedPackage: String): ServiceScan? {
        val rect = Rect()
        try {
            root.getBoundsInScreen(rect)
        } catch (_: Exception) {
            rect.setEmpty()
        }
        if (rect.width() <= 0 || rect.height() <= 0) {
            val dm = resources.displayMetrics
            if (dm.widthPixels > 0 && dm.heightPixels > 0) {
                rect.set(0, 0, dm.widthPixels, dm.heightPixels)
            } else {
                return null
            }
        }
        val geom = WindowGeometry(
            id = try { root.windowId } catch (_: Exception) { 0 },
            layer = 0,
            type = AccessibilityWindowInfo.TYPE_APPLICATION,
            displayId = 0,
            bounds = rect,
            visible = try { root.isVisibleToUser } catch (_: Exception) { true },
        )
        val ws = scanWindow(root, geom, listOf(geom))
        return ServiceScan(expectedPackage, listOf(ws), listOf(geom), ws, false)
    }

    private fun passesGlobalAdBounds(
        bounds: Rect,
        windowBounds: Rect,
        screenWidth: Int,
        screenHeight: Int,
    ): Boolean {
        val refW = if (screenWidth > 0) screenWidth else windowBounds.width()
        val refH = if (screenHeight > 0) screenHeight else windowBounds.height()
        if (!GlobalAdSkipMatcher.isAreaWithinQuarter(bounds.width(), bounds.height(), refW, refH)) {
            return false
        }
        val clipRef = if (windowBounds.width() > 0 && windowBounds.height() > 0) {
            windowBounds
        } else {
            Rect(0, 0, refW, refH)
        }
        val inter = Rect()
        return inter.setIntersect(bounds, clipRef) && inter.width() > 0 && inter.height() > 0
    }

    private fun safeGestureBoundsForGlobal(
        bounds: Rect,
        windowBounds: Rect,
        screenWidth: Int,
        screenHeight: Int,
    ): Rect? {
        if (!passesGlobalAdBounds(bounds, windowBounds, screenWidth, screenHeight)) return null
        val refW = if (screenWidth > 0) screenWidth else windowBounds.width()
        val refH = if (screenHeight > 0) screenHeight else windowBounds.height()
        val clipRef = if (windowBounds.width() > 0 && windowBounds.height() > 0) {
            windowBounds
        } else {
            Rect(0, 0, refW, refH)
        }
        val safe = Rect()
        if (!safe.setIntersect(bounds, clipRef)) return null
        return if (safe.width() > 0 && safe.height() > 0) safe else null
    }

    private fun findGlobalSkipMatch(
        scan: WindowScan,
        expectedPackage: String,
        screenWidth: Int,
        screenHeight: Int,
    ): GlobalSkipMatch? {
        var best: GlobalSkipMatch? = null
        var bestArea = Long.MAX_VALUE
        for (index in scan.nodes.indices) {
            val n = scan.nodes[index]
            if (!n.visible || !n.enabled || n.editable || n.password) continue
            if (n.pkg != expectedPackage) continue
            if (!passesGlobalAdBounds(n.bounds, scan.windowBounds, screenWidth, screenHeight)) continue
            val matched = GlobalAdSkipMatcher.matchTextAndDesc(n.text, n.description) ?: continue
            var score = matched.score
            if (n.clickable) score += 3
            val area = n.bounds.width().toLong() * n.bounds.height().toLong()
            if (best == null || score > best.score || (score == best.score && area < bestArea)) {
                best = GlobalSkipMatch(
                    index = index,
                    rule = matched.rule,
                    score = score,
                    signature = skipSignature(n),
                    bounds = Rect(n.bounds),
                )
                bestArea = area
            }
        }
        return best
    }

    private fun findGlobalClickableTarget(
        scan: WindowScan,
        startIndex: Int,
        expectedPackage: String,
        screenWidth: Int,
        screenHeight: Int,
        maxHops: Int,
    ): Pair<Int, Int>? {
        var current = startIndex
        var hops = 0
        while (current in scan.nodes.indices && hops <= maxHops) {
            val n = scan.nodes[current]
            if (n.clickable && n.pkg == expectedPackage && n.visible && n.enabled &&
                !n.editable && !n.password &&
                passesGlobalAdBounds(n.bounds, scan.windowBounds, screenWidth, screenHeight)
            ) {
                return current to hops
            }
            current = n.parentIndex
            hops++
        }
        return null
    }

    private fun globalTargetKey(signature: String, bounds: Rect): String =
        "$signature@${bounds.centerX() / 64},${bounds.centerY() / 64}"

    private fun dispatchGlobalGestureFallback(
        pending: GlobalSkipPending,
        safeBounds: Rect,
        reason: String,
        targetKey: String,
    ) {
        pending.gestureAttempted = true
        if (gestureInFlightToken != 0L) {
            logAdSkip(
                "click pkg=${pending.packageName} method=GESTURE reason=$reason " +
                    "rule=${pending.rule} dispatched=false busy=true",
            )
            globalPendingSkip = null
            ensureGlobalPollScheduled(SystemClock.elapsedRealtime())
            return
        }
        val dispatched = dispatchGestureAt(safeBounds, pending.sessionId)
        val cx = safeBounds.centerX()
        val cy = safeBounds.centerY()
        logAdSkip(
            "click pkg=${pending.packageName} method=GESTURE reason=$reason " +
                "rule=${pending.rule} center=($cx,$cy) size=${safeBounds.width()}x${safeBounds.height()} " +
                "dispatched=$dispatched",
        )
        if (dispatched) {
            pending.gestureToken = gestureInFlightToken
        } else {
            globalFailedTargetKeys.add(targetKey)
            globalPendingSkip = null
            ensureGlobalPollScheduled(SystemClock.elapsedRealtime())
        }
    }

    private fun scheduleGlobalVerify(pending: GlobalSkipPending, delayMs: Long) {
        globalVerifyRunnable?.let(mainHandler::removeCallbacks)
        val runnable = Runnable {
            globalVerifyRunnable = null
            verifyGlobalPendingSkip(pending)
        }
        globalVerifyRunnable = runnable
        mainHandler.postDelayed(runnable, delayMs)
    }

    private fun verifyGlobalPendingSkip(pending: GlobalSkipPending) {
        if (!initialized || !globalWindowActive) return
        if (globalPendingSkip !== pending) return
        if (!prefs.isAdSkipEnabled()) {
            stopGlobalAdWindow("disabled")
            return
        }
        if (isDeviceLocked()) {
            stopGlobalAdWindow("locked")
            return
        }
        if (pending.sessionId != sessionId || currentForegroundPkg != pending.packageName) {
            stopGlobalAdWindow("pkg_switch")
            return
        }
        if (!isGlobalEligiblePackage(pending.packageName)) {
            stopGlobalAdWindow("ineligible")
            return
        }

        val now = SystemClock.elapsedRealtime()
        val root = safeRootNode()
        if (root == null) {
            if (pending.nullRootRetries < GLOBAL_VERIFY_MAX_NULL_RETRIES) {
                pending.nullRootRetries += 1
                scheduleGlobalVerify(pending, GLOBAL_VERIFY_NULL_ROOT_RETRY_MS)
                return
            }
            if (pending.actionClickAccepted || pending.gestureCompleted) {
                val method = if (pending.gestureCompleted) "GESTURE" else "ACTION_CLICK"
                confirmGlobalSkipSuccess(pending, method, now)
            } else {
                globalPendingSkip = null
                if (now >= globalWindowEndMs) {
                    logAdSkip("window_timeout pkg=${pending.packageName} elapsedMs=${now - globalWindowStartedAtMs}")
                    stopGlobalAdWindow("timeout")
                } else {
                    ensureGlobalPollScheduled(now)
                }
            }
            return
        }
        pending.nullRootRetries = 0

        var serviceScan: ServiceScan? = null
        var rootHandedOver = false
        var stillPresent: GlobalSkipMatch? = null
        var windowBoundsForFallback: Rect? = null
        var screenW = 0
        var screenH = 0
        var leftPackage = false
        var verifiedScanOk = false
        try {
            val rootPackage = root.packageName?.toString()
            if (rootPackage != null && rootPackage != pending.packageName) {
                leftPackage = true
                globalPendingSkip = null
                if (isRealAppPackage(rootPackage)) switchForeground(rootPackage, now)
                return
            }
            val scan = buildServiceScan(root, pending.packageName)
                ?: buildFallbackRootScan(root, pending.packageName)
                ?: return
            rootHandedOver = true
            serviceScan = scan
            val top = scan.topOperable ?: return
            windowBoundsForFallback = Rect(top.windowBounds)
            val dm = resources.displayMetrics
            screenW = dm.widthPixels
            screenH = dm.heightPixels
            stillPresent = findMatchingPendingSkipNode(top, pending, screenW, screenH)
            verifiedScanOk = true
        } catch (_: Exception) {
            return
        } finally {
            val s = serviceScan
            if (s != null) {
                s.release()
            } else if (!rootHandedOver) {
                recycleNodeSafe(root)
            }
            if (!verifiedScanOk && !leftPackage && globalPendingSkip === pending) {
                globalPendingSkip = null
            }
        }
        if (leftPackage) return

        if (stillPresent == null) {
            val method = if (pending.gestureCompleted) "GESTURE" else "ACTION_CLICK"
            confirmGlobalSkipSuccess(pending, method, now)
            return
        }

        if (!pending.gestureAttempted) {
            logAdSkip(
                "fallback_escalate pkg=${pending.packageName} from=ACTION_CLICK to=GESTURE " +
                    "reason=still_present_250ms",
            )
            val safeBounds = safeGestureBoundsForGlobal(
                stillPresent.bounds,
                windowBoundsForFallback,
                screenW,
                screenH,
            )
            val key = globalTargetKey(stillPresent.signature, stillPresent.bounds)
            if (safeBounds != null) {
                dispatchGlobalGestureFallback(pending, safeBounds, "action_click_stuck", key)
            } else {
                globalFailedTargetKeys.add(key)
                globalPendingSkip = null
                if (now >= globalWindowEndMs) {
                    logAdSkip("window_timeout pkg=${pending.packageName} elapsedMs=${now - globalWindowStartedAtMs}")
                    stopGlobalAdWindow("timeout")
                } else {
                    ensureGlobalPollScheduled(now)
                }
            }
        } else {
            val key = globalTargetKey(pending.signature, pending.bounds)
            globalFailedTargetKeys.add(key)
            logAdSkip(
                "skip_unconfirmed pkg=${pending.packageName} method=GESTURE " +
                    "elapsedMs=${now - globalWindowStartedAtMs}",
            )
            globalPendingSkip = null
            if (now >= globalWindowEndMs) {
                logAdSkip("window_timeout pkg=${pending.packageName} elapsedMs=${now - globalWindowStartedAtMs}")
                stopGlobalAdWindow("timeout")
            } else {
                ensureGlobalPollScheduled(now)
            }
        }
    }

    private fun findMatchingPendingSkipNode(
        scan: WindowScan,
        pending: GlobalSkipPending,
        screenWidth: Int,
        screenHeight: Int,
    ): GlobalSkipMatch? {
        val px = pending.bounds.centerX()
        val py = pending.bounds.centerY()
        for (index in scan.nodes.indices) {
            val n = scan.nodes[index]
            if (!n.visible || !n.enabled || n.editable || n.password) continue
            if (n.pkg != pending.packageName) continue
            if (!passesGlobalAdBounds(n.bounds, scan.windowBounds, screenWidth, screenHeight)) continue
            val matched = GlobalAdSkipMatcher.matchTextAndDesc(n.text, n.description) ?: continue
            val sig = skipSignature(n)
            val nearSamePos = kotlin.math.abs(n.bounds.centerX() - px) <= GLOBAL_POSITION_TOLERANCE_PX &&
                kotlin.math.abs(n.bounds.centerY() - py) <= GLOBAL_POSITION_TOLERANCE_PX
            if (nearSamePos && (sig == pending.signature || matched.rule == pending.rule)) {
                return GlobalSkipMatch(index, matched.rule, matched.score, sig, Rect(n.bounds))
            }
        }
        return null
    }

    private fun onGlobalAdGestureResult(token: Long, session: Long, completed: Boolean, now: Long) {
        val pending = globalPendingSkip ?: return
        if (pending.sessionId != session || pending.gestureToken != token) return
        pending.gestureToken = 0L
        pending.gestureCompleted = completed
        logAdSkip("gesture_result pkg=${pending.packageName} completed=$completed")
        if (completed) {
            scheduleGlobalVerify(pending, GLOBAL_GESTURE_VERIFY_DELAY_MS)
        } else {
            val key = globalTargetKey(pending.signature, pending.bounds)
            globalFailedTargetKeys.add(key)
            globalPendingSkip = null
            if (now >= globalWindowEndMs) {
                logAdSkip("window_timeout pkg=${pending.packageName} elapsedMs=${now - globalWindowStartedAtMs}")
                stopGlobalAdWindow("timeout")
            } else {
                ensureGlobalPollScheduled(now)
            }
        }
    }

    private fun confirmGlobalSkipSuccess(pending: GlobalSkipPending, method: String, now: Long) {
        if (pending.counted) return
        pending.counted = true
        val newCount = prefs.incrementSkipCount()
        globalSkipCooldownUntilMs[pending.packageName] = now + GLOBAL_SKIP_COOLDOWN_MS
        pruneGlobalCooldowns(now)
        val elapsed = (now - globalWindowStartedAtMs).coerceAtLeast(0L)
        logAdSkip(
            "skip_ok pkg=${pending.packageName} method=$method rule=${pending.rule} " +
                "count=$newCount elapsedMs=$elapsed",
        )
        stopGlobalAdWindow("skipped")
    }

    // ---- 节点、窗口与输入法 ----

    private fun buildServiceScan(root: AccessibilityNodeInfo, activePackage: String): ServiceScan? {
        val rawList: List<AccessibilityWindowInfo>? = try {
            windows
        } catch (_: Exception) {
            null
        }
        if (rawList.isNullOrEmpty()) {
            return null
        }
        val rootWindowId = try {
            root.windowId
        } catch (_: Exception) {
            for (w in rawList) recycleWindowSafe(w)
            return null
        }
        val geometry = ArrayList<WindowGeometry>()
        val rawById = LinkedHashMap<Int, AccessibilityWindowInfo>()
        for (w in rawList) {
            val id = try {
                w.id
            } catch (_: Exception) {
                -1
            }
            if (id < 0 || rawById.containsKey(id)) {
                recycleWindowSafe(w)
                continue
            }
            rawById[id] = w
            val rect = Rect()
            try {
                w.getBoundsInScreen(rect)
            } catch (_: Exception) {
                rect.setEmpty()
            }
            val visible = if (rect.isEmpty) {
                false
            } else {
                try {
                    val windowRoot: AccessibilityNodeInfo? = if (id == rootWindowId) root else w.root
                    if (windowRoot == null) {
                        false
                    } else {
                        try {
                            windowRoot.isVisibleToUser
                        } finally {
                            if (id != rootWindowId) recycleNodeSafe(windowRoot)
                        }
                    }
                } catch (_: Exception) {
                    false
                }
            }
            val type = try {
                w.type
            } catch (_: Exception) {
                AccessibilityWindowInfo.TYPE_APPLICATION
            }
            val layer = try {
                w.layer
            } catch (_: Exception) {
                0
            }
            val displayId = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                try {
                    w.displayId
                } catch (_: Exception) {
                    0
                }
            } else {
                0
            }
            geometry.add(WindowGeometry(id, layer, type, displayId, Rect(rect), visible))
        }
        val rootGeom = geometry.firstOrNull { it.id == rootWindowId }
        val scans = ArrayList<WindowScan>()
        var rootAttached = false
        var topOperable: WindowScan? = null
        var regularIme = false
        if (rootGeom == null) {
            for (w in rawById.values) recycleWindowSafe(w)
            return null
        }
        try {
            val geometryById = HashMap<Int, WindowGeometry>()
            for (g in geometry) geometryById[g.id] = g
            val ordered = rawById.values.sortedByDescending { w ->
                try {
                    w.layer
                } catch (_: Exception) {
                    0
                }
            }
            for (w in ordered) {
                val g = geometryById[w.id] ?: continue
                if (!g.visible || g.bounds.width() <= 0 || g.bounds.height() <= 0) continue
                if (g.type != AccessibilityWindowInfo.TYPE_APPLICATION) continue
                if (g.displayId != rootGeom.displayId) continue
                val isActiveRootWindow = g.id == rootWindowId
                val wroot: AccessibilityNodeInfo = if (isActiveRootWindow) {
                    root
                } else {
                    try {
                        w.root
                    } catch (_: Exception) {
                        null
                    } ?: continue
                }
                val pkg = try {
                    wroot.packageName?.toString().orEmpty()
                } catch (_: Exception) {
                    ""
                }
                if (pkg != activePackage) {
                    if (!isActiveRootWindow) recycleNodeSafe(wroot)
                    continue
                }
                val windowScan = scanWindow(wroot, g, geometry)
                scans.add(windowScan)
                if (isActiveRootWindow) rootAttached = true
            }

            // 顶层可操作窗口 = 同显示屏可见非系统栏/非无障碍浮层/非 IME 窗口中层级最高且唯一的那个。
            val visibleNonIme = geometry.filter {
                it.displayId == rootGeom.displayId && it.visible && !it.isInputMethod() &&
                    it.type != AccessibilityWindowInfo.TYPE_SYSTEM &&
                    it.type != AccessibilityWindowInfo.TYPE_ACCESSIBILITY_OVERLAY &&
                    it.bounds.width() > 0 && it.bounds.height() > 0
            }
            if (visibleNonIme.isNotEmpty()) {
                val maxLayer = visibleNonIme.maxOf { it.layer }
                val topCandidates = visibleNonIme.filter { it.layer == maxLayer }
                if (topCandidates.size == 1) {
                    val topId = topCandidates[0].id
                    topOperable = scans.firstOrNull { it.windowId == topId }
                }
            }

            val appVisibleBounds = topOperable?.windowBounds ?: rootGeom.bounds
            for (g in geometry) {
                if (!g.isInputMethod() || !g.visible || g.displayId != rootGeom.displayId) continue
                if (g.bounds.width() <= 0 || g.bounds.height() <= 0) continue
                val inter = Rect()
                if (!inter.setIntersect(g.bounds, appVisibleBounds)) continue
                if (inter.width() <= 0 || inter.height() <= 0) continue
                if (inter.height().toLong() * 10L > appVisibleBounds.height().toLong()) {
                    regularIme = true
                }
            }
            val result = ServiceScan(activePackage, scans, geometry, topOperable, regularIme)
            if (!rootAttached) recycleNodeSafe(root)
            return result
        } catch (e: Exception) {
            for (s in scans) s.release()
            if (!rootAttached) recycleNodeSafe(root)
            throw e
        } finally {
            for (w in rawById.values) recycleWindowSafe(w)
        }
    }

    private fun scanWindow(
        rootNode: AccessibilityNodeInfo,
        geometryInfo: WindowGeometry,
        allGeometry: List<WindowGeometry>,
    ): WindowScan {
        val nodes = ArrayList<UiNode>(64)
        collectNodes(rootNode, -1, 0, nodes)
        val counts = IntArray(nodes.size) { if (nodes[it].clickable) 1 else 0 }
        for (i in nodes.indices.reversed()) {
            val parent = nodes[i].parentIndex
            if (parent in nodes.indices) counts[parent] += counts[i]
        }
        return WindowScan(
            windowId = geometryInfo.id,
            layer = geometryInfo.layer,
            windowBounds = geometryInfo.bounds,
            displayId = geometryInfo.displayId,
            type = geometryInfo.type,
            nodes = nodes,
            clickableCounts = counts,
            allWindows = allGeometry,
        )
    }

    private fun collectNodes(
        node: AccessibilityNodeInfo,
        parentIndex: Int,
        depth: Int,
        out: ArrayList<UiNode>,
    ) {
        if (out.size >= MAX_SCAN_NODES) {
            if (parentIndex >= 0) recycleNodeSafe(node)
            return
        }
        val rect = Rect()
        try {
            node.getBoundsInScreen(rect)
        } catch (_: Exception) {
            rect.setEmpty()
        }
        val item = UiNode(
            node = node,
            parentIndex = parentIndex,
            depth = depth,
            text = try { node.text?.toString()?.trim().orEmpty() } catch (_: Exception) { "" },
            description = try { node.contentDescription?.toString()?.trim().orEmpty() } catch (_: Exception) { "" },
            viewId = try { node.viewIdResourceName.orEmpty() } catch (_: Exception) { "" },
            className = try { node.className?.toString().orEmpty() } catch (_: Exception) { "" },
            pkg = try { node.packageName?.toString().orEmpty() } catch (_: Exception) { "" },
            clickable = try { node.isClickable } catch (_: Exception) { false },
            enabled = try { node.isEnabled } catch (_: Exception) { false },
            visible = try { node.isVisibleToUser } catch (_: Exception) { false },
            editable = try { node.isEditable } catch (_: Exception) { false },
            password = try { node.isPassword } catch (_: Exception) { false },
            focused = try { node.isFocused } catch (_: Exception) { false },
            bounds = rect,
        )
        val currentIndex = out.size
        out.add(item)
        if (depth >= MAX_SCAN_DEPTH) return
        val childCount = try {
            node.childCount
        } catch (_: Exception) {
            0
        }
        val limit = minOf(childCount, MAX_CHILDREN_PER_NODE)
        for (i in 0 until limit) {
            if (out.size >= MAX_SCAN_NODES) break
            val child = try {
                node.getChild(i)
            } catch (_: Exception) {
                null
            } ?: continue
            collectNodes(child, currentIndex, depth + 1, out)
        }
    }

    // ---- 点击与手势 ----

    private fun tryNodeClick(node: AccessibilityNodeInfo): Boolean {
        return try {
            node.performAction(AccessibilityNodeInfo.ACTION_CLICK)
        } catch (_: Exception) {
            false
        }
    }

    private fun dispatchGestureAt(safeBounds: Rect, forSession: Long): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.N) return false
        if (!initialized) return false
        if (gestureInFlightToken != 0L) {
            val elapsed = SystemClock.elapsedRealtime() - gestureInFlightSinceMs
            if (gestureInFlightSinceMs > 0L && elapsed >= 5_000L) {
                clearGestureInFlight()
            } else {
                return false
            }
        }
        if (forSession != sessionId) return false
        if (safeBounds.width() <= 0 || safeBounds.height() <= 0) return false
        val path = Path()
        path.moveTo(safeBounds.exactCenterX(), safeBounds.exactCenterY())
        val gesture = GestureDescription.Builder()
            .addStroke(GestureDescription.StrokeDescription(path, 0L, TAP_DURATION_MS))
            .build()
        val token = ++gestureCounter
        val callback = object : AccessibilityService.GestureResultCallback() {
            override fun onCompleted(gestureDescription: GestureDescription) {
                onGestureResult(token, true)
            }

            override fun onCancelled(gestureDescription: GestureDescription) {
                onGestureResult(token, false)
            }
        }
        val dispatched = try {
            dispatchGesture(gesture, callback, null)
        } catch (_: Exception) {
            false
        }
        if (dispatched) {
            gestureInFlightToken = token
            gestureInFlightSession = forSession
            gestureInFlightSinceMs = SystemClock.elapsedRealtime()
        }
        return dispatched
    }

    private fun onGestureResult(token: Long, completed: Boolean) {
        if (token == 0L || token != gestureInFlightToken) return
        val now = SystemClock.elapsedRealtime()
        val session = gestureInFlightSession
        clearGestureInFlight()
        if (!initialized) return
        if (session != sessionId) return
        onGlobalAdGestureResult(token, session, completed, now)
    }

    private fun clearGestureInFlight() {
        gestureInFlightToken = 0L
        gestureInFlightSession = -1L
        gestureInFlightSinceMs = 0L
    }

    private fun invalidateGesture() {
        clearGestureInFlight()
    }

    // ---- 敏感页与输入状态保护 ----

    private fun isTutorialOrMediaPage(scan: WindowScan): Boolean {
        for (n in scan.nodes) {
            if (!n.visible) continue
            val textNorm = normalizeLabel(n.text).lowercase(Locale.ROOT)
            val descNorm = normalizeLabel(n.description).lowercase(Locale.ROOT)
            if (textNorm in TUTORIAL_TEXTS || descNorm in TUTORIAL_TEXTS) return true
            if (n.className == "android.widget.SeekBar" ||
                n.className.contains("MediaController") ||
                textNorm in MEDIA_TEXTS ||
                descNorm in MEDIA_TEXTS ||
                n.viewId.contains("media_session", ignoreCase = true) ||
                n.viewId.contains("mediacontroller", ignoreCase = true)
            ) {
                return true
            }
        }
        return false
    }

    private fun isInputActive(scan: WindowScan, regularImePresent: Boolean): Boolean {
        var hasEditableField = false
        for (n in scan.nodes) {
            if (!n.visible) continue
            val isEdit = n.editable || n.className.contains("EditText", ignoreCase = true)
            if (isEdit && n.focused) return true
            if (isEdit) hasEditableField = true
        }
        return regularImePresent && hasEditableField
    }

    private fun detectSensitivePage(scan: WindowScan): SensitiveKind? {
        var login = false
        var payment = false
        var authorization = false
        for (index in scan.nodes.indices) {
            val n = scan.nodes[index]
            if (!n.visible) continue
            val labels = listOf(n.text, n.description)
                .map(::normalizeLabel)
                .filter { it.isNotEmpty() }
                .distinct()
            for (label in labels) {
                if (isStrongPaymentLabel(label)) payment = true
                if (isPaymentConfirmLabel(label)) payment = true
                if (label in WEAK_PAYMENT_TITLES || label.contains("付款码")) payment = true
                if (isLoginSensitiveLabel(label)) login = true
                if (!authorization) {
                    val actionable = resolveClickableTargetIndex(scan, index, scan.pkg) != null
                    if (!actionable && isAuthorizationLabel(label)) authorization = true
                }
            }
            val isInput = n.password || n.editable || n.className.contains("EditText", ignoreCase = true)
            if (isInput && (n.password || isCredentialField(n))) {
                login = true
            }
        }
        return when {
            payment -> SensitiveKind.PAYMENT
            login -> SensitiveKind.LOGIN
            authorization -> SensitiveKind.AUTHORIZATION
            else -> null
        }
    }

    private fun isStrongPaymentLabel(label: String): Boolean {
        if (label in STRONG_PAYMENT_TEXTS) return true
        if (label.contains("支付密码") || label.contains("确认支付") || label.contains("立即支付")) return true
        if (label.contains("向商家付款") || label.contains("出示付款码")) return true
        if (label.contains("付款码加载失败") || label.contains("付款码已过期")) return true
        return false
    }

    private fun isPaymentConfirmLabel(label: String): Boolean {
        if (label in PAYMENT_CONFIRM_TEXTS) return true
        if (label.contains("确认") && (
                label.contains("充值") || label.contains("提现") || label.contains("支付") ||
                    label.contains("付款") || label.contains("扣款") || label.contains("转账")
                )
        ) {
            return true
        }
        if (label.contains("立即") && (
                label.contains("充值") || label.contains("提现") || label.contains("支付") ||
                    label.contains("付款") || label.contains("购买") || label.contains("转账") ||
                    label.contains("扣款")
                )
        ) {
            return true
        }
        return false
    }

    private fun isLoginSensitiveLabel(label: String): Boolean {
        if (label in LOGIN_EXACT_TEXTS) return true
        if (label in LOGIN_HINT_TEXTS) return true
        if (label.contains("密码")) return true
        if (label.contains("验证码")) return true
        if (label.contains("一键登录") || label.contains("免密登录") || label.contains("本机号码")) return true
        if (label.contains("登录表单") || label.contains("账号登录") || label.contains("登录确认")) return true
        if (label.contains("登录") && (label.contains("同意") || label.contains("协议") || label.contains("即表示"))) return true
        if (label.contains("请输入") && (
                label.contains("手机号") || label.contains("账号") || label.contains("身份证") ||
                    label.contains("卡号")
                )
        ) {
            return true
        }
        return false
    }

    private fun isCredentialField(n: UiNode): Boolean {
        val text = normalizeLabel(n.text) + "|" + normalizeLabel(n.description)
        if (isLoginSensitiveLabel(text)) return true
        val id = n.viewId.lowercase(Locale.ROOT)
        return id.contains("password") || id.contains("passwd") || id.contains("verifycode") ||
            id.contains("captcha") || id.contains("smscode") || id.contains("paypwd") ||
            id.contains("login_input") || id.contains("account_input")
    }

    private fun isAuthorizationLabel(label: String): Boolean {
        return AUTH_TEXTS.any { marker ->
            label == marker || (label.contains(marker) && label.length <= marker.length + 4)
        }
    }

    private fun skipSignature(node: UiNode): String {
        val resource = resourceNamePart(node.viewId)
        val maskedText = DIGIT_RUN_REGEX.replace(normalizeLabel(node.text).lowercase(Locale.ROOT), "#")
        val maskedDesc = DIGIT_RUN_REGEX.replace(normalizeLabel(node.description).lowercase(Locale.ROOT), "#")
        return "$resource|${node.className}|$maskedText|$maskedDesc"
    }

    private fun resolveClickableTargetIndex(
        scan: WindowScan,
        startIndex: Int,
        expectedPackage: String,
    ): Int? {
        val nodes = scan.nodes
        if (startIndex !in nodes.indices) return null
        val start = nodes[startIndex]
        if (!start.visible || start.editable || start.password) return null
        var index = startIndex
        var hops = 0
        while (index >= 0 && hops <= 4) {
            val n = nodes[index]
            if (n.clickable) {
                if (n.pkg != expectedPackage) return null
                if (!n.visible || !n.enabled || n.editable || n.password) return null
                if (!isBoundsInside(n.bounds, scan.windowBounds)) return null
                if (hops > 0 && !isSafeClickableParent(scan, index)) return null
                return index
            }
            if (hops == 4) break
            index = n.parentIndex
            hops++
        }
        return null
    }

    private fun isSafeClickableParent(scan: WindowScan, index: Int): Boolean {
        val n = scan.nodes[index]
        if (!isReasonableEntryBounds(n.bounds, scan.windowBounds)) return false
        val clickableDescendants = scan.clickableCounts.getOrNull(index)?.minus(1) ?: return false
        return clickableDescendants <= 0
    }

    private fun isReasonableEntryBounds(bounds: Rect, windowBounds: Rect): Boolean {
        if (bounds.width() <= 0 || bounds.height() <= 0) return false
        if (windowBounds.width() <= 0 || windowBounds.height() <= 0) return false
        val wArea = windowBounds.width().toLong() * windowBounds.height().toLong()
        val area = bounds.width().toLong() * bounds.height().toLong()
        if (wArea <= 0L || area <= 0L) return false
        if (area * 100L >= wArea * 40L) return false
        val nearlyFullWidth = bounds.width().toLong() * 100L >= windowBounds.width().toLong() * 85L
        val tallEnough = bounds.height().toLong() * 100L >= windowBounds.height().toLong() * 30L
        return !(nearlyFullWidth && tallEnough)
    }

    private fun isBoundsInside(bounds: Rect, windowBounds: Rect): Boolean {
        if (bounds.width() <= 0 || bounds.height() <= 0) return false
        if (windowBounds.width() <= 0 || windowBounds.height() <= 0) return false
        if (bounds.left < windowBounds.left || bounds.top < windowBounds.top) return false
        return windowBounds.left <= bounds.left &&
            windowBounds.top <= bounds.top &&
            windowBounds.right >= bounds.right &&
            windowBounds.bottom >= bounds.bottom
    }

    // ---- 系统包与工具 ----

    private fun isDeviceLocked(): Boolean {
        return try {
            val km = getSystemService(Context.KEYGUARD_SERVICE) as? KeyguardManager
            km?.isKeyguardLocked == true
        } catch (_: Exception) {
            false
        }
    }

    private fun isImePackage(packageName: String): Boolean {
        if (packageName.isBlank()) return false
        val lower = packageName.lowercase(Locale.ROOT)
        if (lower.contains("inputmethod") || lower.contains("keyboard")) return true
        val now = SystemClock.elapsedRealtime()
        if (now - imeCacheAtMs > 10_000L || imeCacheAtMs == 0L) {
            imeCacheAtMs = now
            imePackages = try {
                val imm = getSystemService(Context.INPUT_METHOD_SERVICE) as? InputMethodManager
                imm?.enabledInputMethodList?.mapNotNull { it.packageName }?.toSet() ?: emptySet()
            } catch (_: Exception) {
                emptySet()
            }
        }
        return imePackages.contains(packageName)
    }

    private fun isSensitiveSystemPackage(packageName: String): Boolean {
        if (packageName == "android") return true
        val lower = packageName.lowercase(Locale.ROOT)
        return lower.contains("permissioncontroller") ||
            lower.contains("packageinstaller") ||
            lower == "com.lbe.security.miui" ||
            lower.contains("securitypermission")
    }

    private fun isRealAppPackage(packageName: String): Boolean {
        if (packageName.isBlank()) return false
        if (packageName == "android") return false
        if (packageName == CampusAssistPrefs.SYSTEM_UI_PACKAGE) return false
        if (isImePackage(packageName)) return false
        if (isSensitiveSystemPackage(packageName)) return false
        return true
    }

    private fun readRootPackage(): String? {
        val root = safeRootNode() ?: return null
        return try {
            root.packageName?.toString()
        } catch (_: Exception) {
            null
        } finally {
            recycleNodeSafe(root)
        }
    }

    private fun safeRootNode(): AccessibilityNodeInfo? {
        return try {
            rootInActiveWindow
        } catch (_: Exception) {
            null
        }
    }

    private fun resourceNamePart(viewId: String): String {
        if (viewId.isEmpty()) return ""
        val lower = viewId.lowercase(Locale.ROOT)
        return lower.substringAfterLast('/')
    }
}

@Suppress("DEPRECATION")
private fun recycleNodeSafe(node: AccessibilityNodeInfo) {
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) return
    try {
        node.recycle()
    } catch (_: Exception) {
        // 节点已失效或已被回收，忽略。
    }
}

@Suppress("DEPRECATION")
private fun recycleWindowSafe(window: AccessibilityWindowInfo) {
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) return
    try {
        window.recycle()
    } catch (_: Exception) {
        // 窗口已失效或已被回收，忽略。
    }
}

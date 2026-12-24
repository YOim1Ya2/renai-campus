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
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityNodeInfo
import android.view.accessibility.AccessibilityWindowInfo
import android.view.inputmethod.InputMethodManager
import java.util.Locale

/**
 * 进程级任务状态。任务结果需要在无障碍服务断开后仍可按 taskId 查询，
 * 因此状态机不归属于某个服务实例；进程重启后自然丢失（查询返回 unknown_task）。
 */
internal object CampusAssistRuntime {
    val taskState: WaterCodeTaskState = WaterCodeTaskState { SystemClock.elapsedRealtime() }
}

/**
 * 真机核验闸门与已验证规则。
 *
 * 易校园导航/开屏点击、目标 WebView 手势和文本跳过位置规则已启用；小程序节点不再强依赖原生
 * isClickable 容器，取码页也不再等待成功标志集合。这里仍只保留脱敏的规则名，不记录页面文本或码值。
 */
internal object CampusAssistRuleSet {
    /** 真机确认三个页面的入口节点可由无障碍树取得后可点击。 */
    const val EASYCAMPUS_NAV_CLICKS_VERIFIED = true

    /** 真机确认易校园本次开屏广告的关闭控件与轨迹。 */
    const val EASYCAMPUS_SPLASH_CLICK_VERIFIED = true

    /** 真机确认目标 WebView 手势点击可用后，才允许优先/回退 dispatchGesture。 */
    const val TARGET_WEBVIEW_GESTURE_VERIFIED = true

    /**
     * 经真机确认的非敏感成功/已有码标志（例如某个控件文案、资源名或脱敏的 viewId）。
     * 比较时不区分 ASCII 大小写；不得写入码值本身。取码页已改为点击后立即收工，不再强依赖这些标志。
     */
    val ACQUIRED_SUCCESS_MARKERS: Set<String> = emptySet()
    val EXISTING_CODE_MARKERS: Set<String> = emptySet()

    /** 页面专有、经验证的取码页控件（可选）。 */
    val VERIFIED_CODE_PAGE_CONTROLS: Set<String> = emptySet()

    /** 成功/已有码标志都配置后才可额外确认页面状态；不再作为取码点击的硬性闸门。 */
    val AUTO_ACQUIRE_VERIFIED: Boolean
        get() = ACQUIRED_SUCCESS_MARKERS.isNotEmpty() && EXISTING_CODE_MARKERS.isNotEmpty()

    // ---- 全局开屏跳过（独立可选功能，未写入偏好时默认开启） ----

    /** 已验证的开屏跳过资源名（取 / 后的资源名部分，忽略大小写）。 */
    val VERIFIED_SKIP_RESOURCE_NAMES: Set<String> = setOf("tt_splash_skip", "ksad_splash_skip")

    /** 广告容器资源名，仅作为 detectAdEvidence 的辅助证据；不再阻止跳过控件点击。 */
    val VERIFIED_AD_CONTAINER_NAMES: Set<String> = emptySet()

    /** 文本“跳过”候选不再要求固定的右上角坐标，只保留小型控件尺寸/屏内/会话窗口等护栏。 */
    const val TEXT_SKIP_POSITION_VERIFIED: Boolean = true
}

private const val MAX_SCAN_NODES = 600
private const val MAX_SCAN_DEPTH = 40
private const val MAX_CHILDREN_PER_NODE = 200
private const val GLOBAL_SCAN_WINDOW_MS = 4500L
private const val TASK_RECHECK_MS = 500L
private const val GLOBAL_POLL_MS = 250L
private const val BYPASS_PENDING_TTL_MS = 18_000L
private const val RETRY_STABLE_PAGE_MS = 300L
private const val MISSING_TARGET_CONFIRM_MS = 2000L
private const val TAP_DURATION_MS = 50L

private enum class SensitiveKind { LOGIN, PAYMENT, AUTHORIZATION }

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
    val bounds: Rect,
)

private class WindowContext(
    val rootWindowId: Int,
    val rootBounds: Rect,
    val windows: List<AccessibilityWindowInfo>,
)

private class WindowScan(
    val context: WindowContext,
    val nodes: ArrayList<UiNode>,
    val clickableCounts: IntArray,
) {
    val windowBounds: Rect get() = context.rootBounds
    val pkg: String get() = nodes.firstOrNull()?.pkg.orEmpty()
    private var released = false

    fun release() {
        if (released) return
        released = true
        for (n in nodes) recycleNodeSafe(n.node)
        nodes.clear()
    }
}

private class PageScan(
    val sensitive: SensitiveKind?,
    val adEvidence: Boolean,
    val skipCandidateVisible: Boolean,
    val loading: Boolean,
    val hasContent: Boolean,
    val tutorial: Boolean,
    val media: Boolean,
    val homeSeen: Boolean,
    val waterSeen: Boolean,
    val codeSeen: Boolean,
    val codeTitleSeen: Boolean,
    val homeTargetIndex: Int?,
    val homeTargetCount: Int,
    val waterCodeTargetIndex: Int?,
    val waterTargetCount: Int,
    val acquireTargetIndex: Int?,
    val acquireTargetCount: Int,
    val existingCodeVisible: Boolean,
    val acquireSuccessVisible: Boolean,
)

private val LOGIN_EXACT_TEXTS = setOf(
    "登录", "立即登录", "登录/注册", "手机号登录", "验证码登录", "密码登录", "账号登录",
    "一键登录", "账号密码登录", "微信登录", "QQ登录",
)
private val LOGIN_HINT_TEXTS = listOf(
    "请输入手机号", "请输入账号", "请输入密码", "请输入验证码", "获取验证码", "忘记密码",
)
private val STRONG_PAYMENT_TEXTS = setOf(
    "确认支付", "立即支付", "请输入支付密码", "输入支付密码", "支付密码", "指纹支付", "面容支付",
    "刷脸支付", "收银台", "向商家付款", "出示付款码", "付款码加载失败", "支付中", "正在支付",
)
private val WEAK_PAYMENT_TITLES = setOf("付款码", "我的付款码", "收付款", "一码付", "付款二维码")
private val AUTH_TEXTS = setOf(
    "身份验证", "身份认证", "人脸识别", "人脸验证", "指纹验证", "面容验证", "手势验证", "安全验证",
    "请输入验证码", "输入验证码", "验证身份", "请验证身份", "授权登录", "授权确认", "授权申请",
    "第三方授权", "用户授权", "允许授权", "权限申请", "申请权限",
)
private val TUTORIAL_TEXTS = setOf(
    "新手指引", "新手引导", "操作引导", "使用教程", "跳过教程", "开始体验", "立即体验",
)
private val MEDIA_TEXTS = setOf("上一首", "下一首", "播放", "暂停", "继续播放")
private val LOADING_TEXTS = setOf(
    "加载中", "加载中...", "加载中…", "正在加载", "正在加载...", "正在加载…", "请稍候", "请稍后",
)
private val SKIP_EXACT_TEXTS = setOf("跳过", "跳过广告", "关闭广告")
private val SKIP_TEXT_REGEX = Regex("^(?:\\d{1,2}\\s*[sS秒]?\\s*)?跳过(?:\\s*\\d{1,2}\\s*[sS秒]?)?$")
private val COUNTDOWN_FRAGMENT_REGEX = Regex("(?<!\\d)\\d{1,2}\\s*(?:[sS]|秒)")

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

    private val state: WaterCodeTaskState get() = CampusAssistRuntime.taskState
    private val prefs: CampusAssistPrefs get() = CampusAssistPrefs.getInstance(applicationContext)
    private val mainHandler = Handler(Looper.getMainLooper())

    private var initialized = false
    private var lastHandledResultTaskId: String? = null

    // 前台会话（用于全局开屏跳过）。baseline 会话不扫描，只有观察到的真实前台切换才建立新会话。
    private var baselineEstablished = false
    private var currentForegroundPkg: String? = null
    private var foregroundChangedAtMs = 0L
    private var sessionId = 0L
    private var globalSuppressedSessionId = -1L
    private var globalSkipSubmitted = false
    private var globalSkipAwaitingNormal = false
    private var globalPendingAdPackage: String? = null
    private var globalPendingAdSession = 0L
    private var globalLastActionMs = -1L
    private var bypassPackage: String? = null
    private var bypassStartedAtMs = 0L
    private var bypassEnteredTarget = false

    private var imePackages: Set<String> = emptySet()
    private var imeCacheAtMs = 0L

    // 定时器、待处理手势与节点引用都不落盘，也不长期持有。
    private var timeoutRunnable: Runnable? = null
    private var evaluateRunnable: Runnable? = null
    private var evaluatePending = false
    private var globalExpiryRunnable: Runnable? = null
    private var gestureCounter = 0L
    private var pendingGestureToken = 0L
    private var gestureInFlight = false
    private var lastGestureDispatchAtMs = -1L

    private var stablePageKey: String? = null
    private var stablePageSinceMs = 0L
    private var missingTargetKey: String? = null
    private var missingTargetSinceMs = 0L

    // ---- 生命周期 ----

    override fun onServiceConnected() {
        super.onServiceConnected()
        initialized = true
        connectedInstance = this
        // 重连绝不恢复旧任务：若内存中还留有活动任务，立即以服务断开结束。
        val leftover = state.activeSnapshot()
        if (leftover != null) {
            val result = state.endByTaskId(
                leftover.taskId,
                WaterCodeTaskState.Status.SERVICE_DISCONNECTED,
                "service_connected_without_resume",
            )
            if (result != null) onTaskEnded(result)
        }
        clearTimeout()
        cancelScheduledEvaluate()
        cancelGlobalExpiry()
        invalidateGesture()
        resetPageTransient()
        resetGlobalSession()
        clearBypass()
        imePackages = emptySet()
        imeCacheAtMs = 0L
        lastHandledResultTaskId = null

        // 两项功能都未运行时不对窗口树做任何读取；仅当全局跳广告已开启时建立前台基线。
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
        globalSuppressedSessionId = -1L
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
        // 停止待执行操作；已提交给系统的手势无法撤回，旧回调因 token 失效被忽略。
        cancelScheduledEvaluate()
        invalidateGesture()
    }

    private fun handleServiceGoingAway() {
        initialized = false
        val active = state.activeSnapshot()
        if (active != null) {
            val result = state.endByTaskId(
                active.taskId,
                WaterCodeTaskState.Status.SERVICE_DISCONNECTED,
                "service_disconnected",
            )
            if (result != null) onTaskEnded(result)
        }
        clearTimeout()
        cancelScheduledEvaluate()
        cancelGlobalExpiry()
        invalidateGesture()
        resetGlobalSession()
        clearBypass()
        resetPageTransient()
        if (connectedInstance === this) connectedInstance = null
    }

    // ---- 事件与前台会话 ----

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        if (!initialized || event == null) return
        // 没有用水码任务且全局跳广告关闭：不读取根节点、不扫描、不调度任何复查。
        if (state.activeSnapshot() == null && !prefs.isAdSkipEnabled()) return
        val type = event.eventType
        if (type != AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED &&
            type != AccessibilityEvent.TYPE_WINDOW_CONTENT_CHANGED
        ) {
            return
        }
        val now = SystemClock.elapsedRealtime()
        if (isDeviceLocked()) {
            val active = state.activeSnapshot()
            if (active != null) finishTask(active.taskId, WaterCodeTaskState.Status.CANCELLED, "keyguard")
            clearGlobalPendingConfirmation()
            cancelGlobalExpiry()
            if (state.activeSnapshot() == null) invalidateGesture()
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
        // 事件与 500ms 复查合并为一次处理；不因内容刷新反复扩大冷却窗口。
        scheduleEvaluate(0L)
    }

    /**
     * 真实前台应用切换：生成新会话、重置该会话的全局跳过锁，并处理任务取消。
     * 输入法、系统浮层、权限弹窗不调用本方法，因此不会重置前台计时。
     */
    private fun switchForeground(packageName: String, now: Long) {
        if (!initialized) return
        if (!baselineEstablished) {
            baselineEstablished = true
            currentForegroundPkg = packageName
            foregroundChangedAtMs = 0L
            sessionId = 0L
            resetGlobalSession()
            cancelGlobalExpiry()
            handleBypassOnForeground(packageName, now)
            handleTaskOnForeground(packageName, now)
            scheduleEvaluate(0L)
            return
        }
        if (packageName == currentForegroundPkg) return

        invalidateGesture()
        currentForegroundPkg = packageName
        foregroundChangedAtMs = now
        sessionId += 1L
        val newSession = sessionId
        resetGlobalSession()
        cancelGlobalExpiry()
        scheduleGlobalExpiry(newSession)
        handleBypassOnForeground(packageName, now)
        handleTaskOnForeground(packageName, now)
        scheduleEvaluate(0L)
    }

    private fun handleBypassOnForeground(packageName: String, now: Long) {
        val bypass = bypassPackage ?: return
        if (!bypassEnteredTarget && now - bypassStartedAtMs > BYPASS_PENDING_TTL_MS) {
            clearBypass()
            return
        }
        if (bypassEnteredTarget) {
            if (packageName != bypass) clearBypass()
            return
        }
        if (packageName == bypass) {
            bypassEnteredTarget = true
        } else if (packageName != applicationContext.packageName) {
            // 标记只对下一次进入的目标应用有效；切往无关应用立即清除。
            clearBypass()
        }
    }

    private fun handleTaskOnForeground(packageName: String, now: Long) {
        val active = state.activeSnapshot() ?: return
        if (packageName == active.targetPackage) {
            state.markEnteredTarget(active.taskId)
            return
        }
        if (!active.enteredTargetApp) {
            // 刚从本应用拉起时，桌面/系统过渡窗口只是冷启动过程中的短暂现象，不能据此提前取消。
            if (!isPreTargetTransitionPackage(packageName)) {
                finishTask(active.taskId, WaterCodeTaskState.Status.CANCELLED, "left_before_target")
            }
            return
        }
        // 已进入易校园后，切到本应用、桌面或其他应用立即取消，不设宽限期。
        finishTask(active.taskId, WaterCodeTaskState.Status.CANCELLED, "left_target_app")
    }

    /** 尚未进入目标应用时允许出现的过渡包：本应用、默认桌面、系统界面、输入法等。 */
    private fun isPreTargetTransitionPackage(packageName: String): Boolean {
        if (packageName.isBlank()) return true
        if (packageName == applicationContext.packageName) return true
        if (packageName == "android") return true
        if (packageName == CampusAssistPrefs.SYSTEM_UI_PACKAGE) return true
        val lower = packageName.lowercase(Locale.ROOT)
        if (lower.startsWith("com.android.systemui.")) return true
        if (lower == "com.android.internal.app") return true
        if (isImePackage(packageName)) return true
        return prefs.isDefaultHomePackage(packageName)
    }

    private fun resetGlobalSession() {
        globalSkipSubmitted = false
        globalSkipAwaitingNormal = false
        globalPendingAdPackage = null
        globalPendingAdSession = 0L
        globalLastActionMs = -1L
    }

    private fun clearGlobalPendingConfirmation() {
        globalSkipAwaitingNormal = false
        globalPendingAdPackage = null
        globalPendingAdSession = 0L
    }

    private fun clearBypass() {
        bypassPackage = null
        bypassStartedAtMs = 0L
        bypassEnteredTarget = false
    }

    // ---- 桥接层调用的任务管理（主线程） ----

    /** 新的启动请求到达：旧任务、旧定时器、旧手势回调和旧结果资格全部撤销。 */
    fun invalidateForNewRequest() {
        clearTimeout()
        cancelScheduledEvaluate()
        invalidateGesture()
        clearBypass()
        state.reset()
        lastHandledResultTaskId = null
        resetPageTransient()
        clearGlobalPendingConfirmation()
    }

    /** 辅助模式：先挂起任务再拉起；总时限从此次 arm 起算。 */
    fun armTask(targetPackage: String, autoTapAcquire: Boolean): String {
        invalidateForNewRequest()
        val now = SystemClock.elapsedRealtime()
        if (!baselineEstablished) {
            baselineEstablished = true
            currentForegroundPkg = applicationContext.packageName
            foregroundChangedAtMs = 0L
            sessionId = 0L
        } else if (currentForegroundPkg != applicationContext.packageName) {
            switchForeground(applicationContext.packageName, now)
        }
        val task = state.arm(
            targetPackage = targetPackage,
            autoTapAcquire = autoTapAcquire,
            timeoutMs = WaterCodeTaskState.DEFAULT_TIMEOUT_MS,
        )
        lastHandledResultTaskId = null
        resetPageTransient()
        scheduleTimeout(task.taskId)
        return task.taskId
    }

    /** startActivity 已成功返回：确认启动已提交并启动复查。总时限仍在 arm 时计算。 */
    fun markLaunchSubmitted(taskId: String) {
        if (!initialized) return
        if (state.markLaunched(taskId)) scheduleEvaluate(0L)
    }

    /** 拉起失败：立即结束、清理定时器和挂起，不留下可查询的任务。 */
    fun abortLaunchFailure(taskId: String) {
        if (state.activeTaskId() == taskId) {
            clearTimeout()
            invalidateGesture()
            state.discard(taskId)
            lastHandledResultTaskId = null
            resetPageTransient()
        }
    }

    /** 直接打开：不创建任务；本次目标应用前台会话不进行全局扫描。 */
    fun beginDirectOpen(targetPackage: String) {
        invalidateForNewRequest()
        bypassPackage = targetPackage
        bypassStartedAtMs = SystemClock.elapsedRealtime()
        bypassEnteredTarget = false
    }

    fun clearBypassMarker() {
        clearBypass()
    }

    /** 仅成功取消相同 taskId 的活动任务时返回 true。 */
    fun cancelTask(taskId: String): Boolean {
        val active = state.activeSnapshot()
        if (active == null || active.taskId != taskId) {
            state.expireIfDue()?.let(::onTaskEnded)
            return false
        }
        val result = state.cancel(taskId, "user_cancelled")
        if (result != null) {
            onTaskEnded(result)
            return true
        }
        // 已过期：cancel 内部按 timeout 结束，取出结果做清理；本次不算成功取消。
        state.expireIfDue()?.let(::onTaskEnded)
            ?: state.latestResult()?.takeIf { it.taskId == taskId }?.let(::onTaskEnded)
        return false
    }

    fun onAdSkipDisabled() {
        clearGlobalPendingConfirmation()
        cancelGlobalExpiry()
        if (state.activeSnapshot() == null) {
            cancelScheduledEvaluate()
            invalidateGesture()
        }
    }

    fun onWhitelistChanged() {
        val pkg = currentForegroundPkg
        if (pkg != null && prefs.isWhitelisted(pkg)) {
            clearGlobalPendingConfirmation()
            if (state.activeSnapshot() == null) {
                cancelGlobalExpiry()
                cancelScheduledEvaluate()
                invalidateGesture()
            }
        } else if (initialized) {
            scheduleEvaluate(0L)
        }
    }

    // ---- 调度与超时 ----

    private val evaluateCallback = Runnable {
        evaluatePending = false
        evaluateRunnable = null
        if (initialized) runEvaluation()
    }

    private fun scheduleEvaluate(delayMs: Long) {
        if (!initialized) return
        if (evaluatePending) {
            if (delayMs > 0L) return
            mainHandler.removeCallbacks(evaluateCallback)
            evaluatePending = false
            evaluateRunnable = null
        }
        val delay = if (delayMs > 0L) delayMs else 0L
        evaluatePending = true
        evaluateRunnable = evaluateCallback
        mainHandler.postDelayed(evaluateCallback, delay)
    }

    private fun cancelScheduledEvaluate() {
        mainHandler.removeCallbacks(evaluateCallback)
        evaluatePending = false
        evaluateRunnable = null
    }

    private fun scheduleTimeout(taskId: String) {
        clearTimeout()
        val active = state.activeSnapshot() ?: return
        if (active.taskId != taskId) return
        val delay = (active.deadlineAtMs - SystemClock.elapsedRealtime()).coerceAtLeast(0L)
        val runnable = object : Runnable {
            override fun run() {
                timeoutRunnable = null
                if (!initialized) return
                if (state.activeTaskId() != taskId) {
                    // 查询/事件入口可能已按截止时间结束任务；这里补做一次清理（终态只处理一次）。
                    val latest = state.latestResult()
                    if (latest != null && latest.taskId == taskId) onTaskEnded(latest)
                    return
                }
                val result = state.expireIfDue()
                if (result != null) {
                    onTaskEnded(result)
                    scheduleEvaluate(0L)
                } else {
                    val still = state.activeSnapshot()
                    if (still != null && still.taskId == taskId) {
                        val remaining = still.deadlineAtMs - SystemClock.elapsedRealtime()
                        if (remaining > 0L) {
                            timeoutRunnable = this
                            mainHandler.postDelayed(this, remaining + 1L)
                        }
                    }
                }
            }
        }
        timeoutRunnable = runnable
        mainHandler.postDelayed(runnable, delay)
    }

    private fun clearTimeout() {
        timeoutRunnable?.let(mainHandler::removeCallbacks)
        timeoutRunnable = null
    }

    private fun scheduleGlobalExpiry(forSession: Long) {
        cancelGlobalExpiry()
        val runnable = Runnable {
            globalExpiryRunnable = null
            if (!initialized || sessionId != forSession) return@Runnable
            // 4.5 秒后不得再扫描或追记未确认结果；本会话的提交锁保留到真实应用切换。
            clearGlobalPendingConfirmation()
        }
        globalExpiryRunnable = runnable
        mainHandler.postDelayed(runnable, GLOBAL_SCAN_WINDOW_MS)
    }

    private fun cancelGlobalExpiry() {
        globalExpiryRunnable?.let(mainHandler::removeCallbacks)
        globalExpiryRunnable = null
    }

    private fun runEvaluation() {
        if (!initialized) return
        val now = SystemClock.elapsedRealtime()
        val expired = state.expireIfDue()
        if (expired != null) onTaskEnded(expired)
        if (state.activeSnapshot() != null) {
            evaluateTask()
            if (state.activeSnapshot() != null) {
                scheduleEvaluate(TASK_RECHECK_MS)
                return
            }
        }
        evaluateGlobal(now)
        if (globalPollingNeeded()) scheduleEvaluate(GLOBAL_POLL_MS)
    }

    private fun onTaskEnded(result: WaterCodeTaskState.TaskResult) {
        if (lastHandledResultTaskId == result.taskId) return
        lastHandledResultTaskId = result.taskId
        clearTimeout()
        cancelScheduledEvaluate()
        invalidateGesture()
        resetPageTransient()
        // 任务结束后的当前前台会话（包括因切走而取消时新切入的应用）不启动全局扫描。
        globalSuppressedSessionId = sessionId
        clearGlobalPendingConfirmation()
    }

    private fun finishTask(
        taskId: String,
        status: WaterCodeTaskState.Status,
        reason: String,
    ) {
        val result = state.endByTaskId(taskId, status, reason)
        if (result != null) onTaskEnded(result)
    }

    private fun finishTaskSuccess(taskId: String, outcome: WaterCodeTaskState.Outcome) {
        val result = state.completeSuccess(taskId, outcome)
        if (result != null) onTaskEnded(result)
    }

    private fun afterStateMutation(taskId: String) {
        if (state.activeTaskId() == taskId) return
        val result = state.latestResult() ?: return
        if (result.taskId == taskId) onTaskEnded(result)
    }

    // ---- 用水码专项流程 ----

    private fun evaluateTask() {
        val initial = state.activeSnapshot() ?: return
        val nowAtStart = SystemClock.elapsedRealtime()
        if (nowAtStart >= initial.deadlineAtMs) {
            state.expireIfDue()?.let(::onTaskEnded)
            return
        }
        if (isDeviceLocked()) {
            finishTask(initial.taskId, WaterCodeTaskState.Status.CANCELLED, "keyguard")
            return
        }
        val root = safeRootNode() ?: return
        var scan: WindowScan? = null
        try {
            val rootPackage = root.packageName?.toString() ?: return
            if (isSensitiveSystemPackage(rootPackage)) {
                finishTask(initial.taskId, WaterCodeTaskState.Status.MANUAL_REQUIRED, "system_sensitive_page")
                return
            }
            if (!isRealAppPackage(rootPackage)) return // 输入法、系统浮层：遮挡期间不动作

            val now = SystemClock.elapsedRealtime()
            if (rootPackage != currentForegroundPkg) switchForeground(rootPackage, now)
            var task = state.activeSnapshot() ?: return
            if (task.taskId != initial.taskId) return

            if (currentForegroundPkg != task.targetPackage) {
                // 仍在发起应用等待进入目标，或切换已在 switchForeground 中取消任务。
                return
            }
            if (!task.enteredTargetApp) {
                state.markEnteredTarget(task.taskId)
                task = state.activeSnapshot() ?: return
            }
            if (rootPackage != task.targetPackage) return
            if (!task.enteredTargetApp) return

            val windowContext = inspectWindows(root) ?: return
            val windowScan = buildScan(root, windowContext)
            scan = windowScan
            val page = analyzePage(windowScan)
            val adDetected = page.adEvidence || page.skipCandidateVisible
            val scanTime = SystemClock.elapsedRealtime()
            task = state.activeSnapshot() ?: return

            // 先前提交过广告关闭，且同包页面已不再出现广告/跳过控件：确认完成并计数一次。
            if (task.pendingAction == WaterCodeTaskState.Action.CLOSE_AD &&
                !adDetected && page.hasContent
            ) {
                val counted = state.completePending(task.taskId, WaterCodeTaskState.Action.CLOSE_AD)
                if (!counted) {
                    state.expireIfDue()?.let(::onTaskEnded)
                    return
                }
                // 只有本次任务有效、动作仍在待验证且页面已确认正常时才计数一次。
                prefs.incrementSkipCount()
                task = state.activeSnapshot() ?: return
            }

            if (page.sensitive != null) {
                val status = if (page.sensitive == SensitiveKind.LOGIN) {
                    WaterCodeTaskState.Status.LOGIN_REQUIRED
                } else {
                    WaterCodeTaskState.Status.MANUAL_REQUIRED
                }
                finishTask(task.taskId, status, "sensitive_page")
                return
            }
            if (page.loading && !adDetected) {
                clearStablePage()
                resetMissingTarget()
                return
            }
            if (page.tutorial || page.media) {
                clearStablePage()
                resetMissingTarget()
                return
            }

            val featureCount = listOf(page.homeSeen, page.waterSeen, page.codeSeen).count { it }
            if (featureCount > 1 || (featureCount > 0 && adDetected)) {
                // 多个互相冲突的页面特征：等待页面稳定，不点击。
                clearStablePage()
                resetMissingTarget()
                return
            }
            val pageKey = when {
                adDetected -> "AD"
                page.codeSeen -> "CODE"
                page.waterSeen -> "WATER"
                page.homeSeen -> "HOME"
                else -> null
            }
            if (pageKey == null) {
                // 页面可能仍在渲染：等待下一次事件/复查，不再因成功标志为空提前交还手动。
                clearStablePage()
                resetMissingTarget()
                return
            }
            updateStablePage(pageKey, windowScan.context.rootWindowId, scanTime)

            when (pageKey) {
                "AD" -> handleTaskAd(task, windowScan)
                "CODE" -> handleCodePage(task, windowScan, page, scanTime)
                "WATER" -> handleWaterControl(task, windowScan, page, scanTime)
                "HOME" -> handleHome(task, windowScan, page, scanTime)
            }
        } catch (_: Exception) {
            // 失效节点、窗口切换或权限变化：停止本轮；等待下一次事件/复查重新确认页面。
        } finally {
            if (scan != null) {
                scan.release()
            } else {
                recycleNodeSafe(root)
            }
        }
    }

    private fun handleTaskAd(task: WaterCodeTaskState.TaskSnapshot, scan: WindowScan) {
        if (task.pendingAction != null) return
        if (prefs.isWhitelisted(task.targetPackage)) return // 白名单内等待用户手动关闭
        if (!CampusAssistRuleSet.EASYCAMPUS_SPLASH_CLICK_VERIFIED) return
        val now = SystemClock.elapsedRealtime()
        if (now > task.armedAtMs + WaterCodeTaskState.AD_SKIP_WINDOW_MS) return
        val target = findSkipTarget(scan, task.targetPackage) ?: return
        submitTaskAction(
            task = task,
            action = WaterCodeTaskState.Action.CLOSE_AD,
            target = target,
            scan = scan,
            preferGesture = false,
            allowGestureFallback = true,
        )
    }

    private fun handleHome(
        task: WaterCodeTaskState.TaskSnapshot,
        scan: WindowScan,
        page: PageScan,
        now: Long,
    ) {
        if (task.step.ordinal >= WaterCodeTaskState.Step.WATER_CONTROL.ordinal) return
        if (!CampusAssistRuleSet.EASYCAMPUS_NAV_CLICKS_VERIFIED) return
        val action = WaterCodeTaskState.Action.OPEN_WATER_CONTROL
        var current = task
        val targetIndex = page.homeTargetIndex
        if (current.pendingAction != null) {
            if (current.pendingAction != action) return
            if (targetIndex == null) return
            if (!retryReady(current, action, now)) return
            if (!state.releasePendingAfterUnchanged(current.taskId, action)) return
            afterStateMutation(current.taskId)
            current = state.activeSnapshot() ?: return
        }
        val usableTargetIndex = page.homeTargetIndex
        if (usableTargetIndex == null) {
            if ((current.attempts[action] ?: 0) == 0 &&
                noteMissingTarget(current.taskId, action, now)
            ) {
                finishTask(current.taskId, WaterCodeTaskState.Status.TARGET_NOT_FOUND, "home_entry_missing")
            }
            return
        }
        resetMissingTarget()
        if ((current.attempts[action] ?: 0) >= 2) return
        val target = scan.nodes.getOrNull(usableTargetIndex) ?: return
        val inWebView = isInsideWebView(scan, usableTargetIndex)
        val prefer = CampusAssistRuleSet.TARGET_WEBVIEW_GESTURE_VERIFIED && inWebView
        submitTaskAction(
            task = current,
            action = action,
            target = target,
            scan = scan,
            preferGesture = prefer,
            allowGestureFallback = prefer,
        )
    }

    private fun handleWaterControl(
        task: WaterCodeTaskState.TaskSnapshot,
        scan: WindowScan,
        page: PageScan,
        now: Long,
    ) {
        var current = task
        if (current.pendingAction == WaterCodeTaskState.Action.OPEN_WATER_CONTROL) {
            state.completePending(current.taskId, WaterCodeTaskState.Action.OPEN_WATER_CONTROL)
            current = state.activeSnapshot() ?: return
        }
        if (current.pendingAction == WaterCodeTaskState.Action.CLOSE_AD) {
            state.completePending(current.taskId, WaterCodeTaskState.Action.CLOSE_AD)
            current = state.activeSnapshot() ?: return
        }
        if (current.step.ordinal < WaterCodeTaskState.Step.WATER_CONTROL.ordinal) {
            if (state.confirmStep(current.taskId, WaterCodeTaskState.Step.WATER_CONTROL)) {
                afterStateMutation(current.taskId)
                current = state.activeSnapshot() ?: return
            }
        }
        if (current.step != WaterCodeTaskState.Step.WATER_CONTROL) return
        if (!CampusAssistRuleSet.EASYCAMPUS_NAV_CLICKS_VERIFIED) return

        val action = WaterCodeTaskState.Action.ENTER_WATER_CODE
        if (current.pendingAction != null) {
            if (current.pendingAction != action) return
            val pendingTarget = page.waterCodeTargetIndex ?: return
            if (pendingTarget < 0) return
            if (!retryReady(current, action, now)) return
            if (!state.releasePendingAfterUnchanged(current.taskId, action)) return
            afterStateMutation(current.taskId)
            current = state.activeSnapshot() ?: return
        }
        val targetIndex = page.waterCodeTargetIndex
        if (targetIndex == null) {
            if ((current.attempts[action] ?: 0) == 0 &&
                noteMissingTarget(current.taskId, action, now)
            ) {
                finishTask(current.taskId, WaterCodeTaskState.Status.TARGET_NOT_FOUND, "water_code_entry_missing")
            }
            return
        }
        resetMissingTarget()
        if ((current.attempts[action] ?: 0) >= 2) return
        val target = scan.nodes.getOrNull(targetIndex) ?: return
        // 小程序/WebView 的文字节点不一定暴露原生可点击容器：直接手势点击文字中心。
        val prefer = CampusAssistRuleSet.TARGET_WEBVIEW_GESTURE_VERIFIED
        submitTaskAction(
            task = current,
            action = action,
            target = target,
            scan = scan,
            preferGesture = prefer,
            allowGestureFallback = true,
        )
    }

    private fun handleCodePage(
        task: WaterCodeTaskState.TaskSnapshot,
        scan: WindowScan,
        page: PageScan,
        now: Long,
    ) {
        var current = task
        for (pending in listOf(
            WaterCodeTaskState.Action.OPEN_WATER_CONTROL,
            WaterCodeTaskState.Action.ENTER_WATER_CODE,
            WaterCodeTaskState.Action.CLOSE_AD,
        )) {
            if (current.pendingAction == pending) {
                state.completePending(current.taskId, pending)
                current = state.activeSnapshot() ?: return
            }
        }
        if (current.step.ordinal < WaterCodeTaskState.Step.CODE_PAGE.ordinal) {
            if (state.confirmStep(current.taskId, WaterCodeTaskState.Step.CODE_PAGE)) {
                afterStateMutation(current.taskId)
                current = state.activeSnapshot() ?: return
            }
        }
        if (current.step != WaterCodeTaskState.Step.CODE_PAGE) return
        resetMissingTarget()

        // 默认只到达页面即结束，由用户自行取码。
        if (!current.autoTapAcquire) {
            finishTaskSuccess(current.taskId, WaterCodeTaskState.Outcome.PAGE_REACHED)
            return
        }

        if (current.acquireSubmitted || current.pendingAction == WaterCodeTaskState.Action.ACQUIRE_CODE) {
            if (page.acquireSuccessVisible) {
                finishTaskSuccess(current.taskId, WaterCodeTaskState.Outcome.ACQUIRED)
            }
            // 已提交但结果不明：继续观察；超时/取消/断开会由状态机优先返回 acquire_unconfirmed。
            return
        }

        if (page.existingCodeVisible) {
            finishTaskSuccess(current.taskId, WaterCodeTaskState.Outcome.ALREADY_AVAILABLE)
            return
        }

        // 已确认处于“预约码/我的用水码”页：找到“点击获取”文字节点即可点击，不再等待成功标志集合。
        val targetIndex = page.acquireTargetIndex
        if (targetIndex == null) {
            if (noteMissingTarget(current.taskId, WaterCodeTaskState.Action.ACQUIRE_CODE, now)) {
                finishTask(current.taskId, WaterCodeTaskState.Status.TARGET_NOT_FOUND, "acquire_button_missing")
            }
            return
        }
        val target = scan.nodes.getOrNull(targetIndex) ?: return
        // 优先 dispatchGesture 点击文字节点屏幕中心，不可用时由 performNodeClick 回退 ACTION_CLICK。
        val submitted = submitTaskAction(
            task = current,
            action = WaterCodeTaskState.Action.ACQUIRE_CODE,
            target = target,
            scan = scan,
            preferGesture = CampusAssistRuleSet.TARGET_WEBVIEW_GESTURE_VERIFIED,
            allowGestureFallback = true,
        )
        if (submitted && state.activeTaskId() == current.taskId) {
            // 点击已成功提交给系统：立刻标记取码完成并结束本次任务。
            finishTaskSuccess(current.taskId, WaterCodeTaskState.Outcome.ACQUIRED)
        }
    }

    private fun retryReady(
        task: WaterCodeTaskState.TaskSnapshot,
        action: WaterCodeTaskState.Action,
        now: Long,
    ): Boolean {
        if (task.pendingAction != action) return false
        if (gestureInFlight) return false
        if ((task.attempts[action] ?: 0) >= 2) return false
        if (stablePageKey == null) return false
        return now >= stablePageSinceMs + RETRY_STABLE_PAGE_MS
    }

    private fun submitTaskAction(
        task: WaterCodeTaskState.TaskSnapshot,
        action: WaterCodeTaskState.Action,
        target: UiNode,
        scan: WindowScan,
        preferGesture: Boolean,
        allowGestureFallback: Boolean,
    ): Boolean {
        if (state.activeTaskId() != task.taskId) return false
        if (target.pkg != task.targetPackage) return false
        if (!target.visible || !target.enabled || target.editable || target.password) return false
        if (!isBoundsInside(target.bounds, scan.windowBounds)) return false
        if (isCenterOccluded(target.bounds, scan.context)) return false

        val recorded = state.recordSubmission(task.taskId, action)
        if (recorded != WaterCodeTaskState.Submission.SUBMITTED) {
            if (recorded == WaterCodeTaskState.Submission.EXPIRED) {
                state.expireIfDue()?.let(::onTaskEnded)
            }
            return false
        }
        val submitted = performNodeClick(target.node, preferGesture, allowGestureFallback)
        if (!submitted) {
            state.rollbackSubmission(task.taskId, action)
            return false
        }
        return true
    }

    private fun updateStablePage(key: String, windowId: Int, now: Long) {
        val combined = "$key:$windowId"
        if (stablePageKey != combined) {
            stablePageKey = combined
            stablePageSinceMs = now
        }
    }

    private fun clearStablePage() {
        stablePageKey = null
        stablePageSinceMs = 0L
    }

    private fun resetMissingTarget() {
        missingTargetKey = null
        missingTargetSinceMs = 0L
    }

    private fun noteMissingTarget(
        taskId: String,
        action: WaterCodeTaskState.Action,
        now: Long,
    ): Boolean {
        val key = "$taskId:${action.name}"
        if (missingTargetKey != key) {
            missingTargetKey = key
            missingTargetSinceMs = now
            return false
        }
        return now >= missingTargetSinceMs + MISSING_TARGET_CONFIRM_MS
    }

    private fun resetPageTransient() {
        clearStablePage()
        resetMissingTarget()
    }

    // ---- 全局开屏跳过 ----

    private fun globalPollingNeeded(): Boolean {
        if (!initialized || state.activeSnapshot() != null) return false
        if (!prefs.isAdSkipEnabled()) return false
        if (!baselineEstablished || sessionId <= 0L) return false
        if (sessionId == globalSuppressedSessionId) return false
        val now = SystemClock.elapsedRealtime()
        if (foregroundChangedAtMs <= 0L || now < foregroundChangedAtMs) return false
        if (now - foregroundChangedAtMs >= GLOBAL_SCAN_WINDOW_MS) return false
        val pkg = currentForegroundPkg ?: return false
        if (!isRealAppPackage(pkg)) return false
        if (prefs.isWhitelisted(pkg)) return false
        if (isBypassActive(pkg, now)) return false
        return true
    }

    private fun isBypassActive(packageName: String, now: Long): Boolean {
        val bypass = bypassPackage ?: return false
        if (bypass != packageName) return false
        if (!bypassEnteredTarget && now - bypassStartedAtMs > BYPASS_PENDING_TTL_MS) {
            clearBypass()
            return false
        }
        return true
    }

    private fun evaluateGlobal(now: Long) {
        if (!prefs.isAdSkipEnabled()) return
        if (state.activeSnapshot() != null) return
        if (!baselineEstablished || sessionId <= 0L) return
        if (sessionId == globalSuppressedSessionId) return
        if (isDeviceLocked()) {
            clearGlobalPendingConfirmation()
            return
        }
        if (foregroundChangedAtMs <= 0L || now < foregroundChangedAtMs ||
            now - foregroundChangedAtMs > GLOBAL_SCAN_WINDOW_MS
        ) {
            clearGlobalPendingConfirmation()
            return
        }
        val packageName = currentForegroundPkg ?: return
        if (!isRealAppPackage(packageName)) return
        if (prefs.isWhitelisted(packageName)) {
            clearGlobalPendingConfirmation()
            return
        }
        if (isBypassActive(packageName, now)) return

        val root = safeRootNode() ?: return
        var scan: WindowScan? = null
        try {
            val rootPackage = root.packageName?.toString() ?: return
            if (rootPackage != packageName) {
                if (isRealAppPackage(rootPackage)) switchForeground(rootPackage, now)
                return
            }
            val windowContext = inspectWindows(root) ?: return
            val windowScan = buildScan(root, windowContext)
            scan = windowScan
            val page = analyzePage(windowScan)
            val confirmedAt = SystemClock.elapsedRealtime()

            // 已提交的广告关闭：同包广告/跳过控件消失后只清理待确认标记；计数在点击提交成功时完成。
            if (globalSkipAwaitingNormal &&
                globalPendingAdSession == sessionId &&
                globalPendingAdPackage == packageName &&
                !page.adEvidence && !page.skipCandidateVisible && page.hasContent
            ) {
                globalSkipAwaitingNormal = false
                globalPendingAdPackage = null
                globalPendingAdSession = 0L
            }
            if (globalSkipSubmitted) return // 本会话已锁定，不因刷新再次提交
            if (page.sensitive != null || page.tutorial || page.media) return
            if (confirmedAt > foregroundChangedAtMs + GLOBAL_SCAN_WINDOW_MS) return
            val target = findSkipTarget(windowScan, packageName) ?: return
            if (globalLastActionMs >= 0L &&
                confirmedAt < globalLastActionMs + WaterCodeTaskState.MIN_ACTION_INTERVAL_MS
            ) {
                return
            }

            val submitted = performNodeClick(target.node, preferGesture = false, allowGestureFallback = true)
            if (submitted) {
                globalLastActionMs = SystemClock.elapsedRealtime()
                globalSkipSubmitted = true
                prefs.incrementSkipCount()
                globalSkipAwaitingNormal = true
                globalPendingAdPackage = packageName
                globalPendingAdSession = sessionId
                scheduleEvaluate(TASK_RECHECK_MS)
            }
        } catch (_: Exception) {
            // 失效节点/窗口切换：本轮不动作；不追记未确认结果。
        } finally {
            if (scan != null) {
                scan.release()
            } else {
                recycleNodeSafe(root)
            }
        }
    }

    /**
     * 在窗口已核验的扫描结果中找出开屏跳过控件。
     * 文本（跳过/带倒计时跳过）或 skip 相关 viewId 均可命中，不要求独立广告证据或固定角落坐标；
     * 多个候选时优先屏幕上半区、其次面积最小；优先返回可点击父节点，否则返回文字节点走手势兜底。
     */
    private fun findSkipTarget(scan: WindowScan, expectedPackage: String): UiNode? {
        val windowBounds = scan.windowBounds
        val candidates = ArrayList<Int>()
        for (index in scan.nodes.indices) {
            val n = scan.nodes[index]
            if (!n.visible || !n.enabled || n.editable || n.password) continue
            if (n.pkg != expectedPackage) continue
            if (!isBoundsInside(n.bounds, windowBounds)) continue

            val resourceName = resourceNamePart(n.viewId)
            val resourceMatch = isSkipResourceName(resourceName)
            val textMatch = matchesSkipText(n)
            if (!resourceMatch && !textMatch) continue
            if (!passesAdControlSize(n.bounds, windowBounds)) continue
            if (isCenterOccluded(n.bounds, scan.context)) continue
            candidates.add(index)
        }
        if (candidates.isEmpty()) return null
        val bestIndex = candidates.sortedWith(
            compareByDescending<Int> { scan.nodes[it].bounds.top < windowBounds.height() / 2 }
                .thenBy { scan.nodes[it].bounds.width().toLong() * scan.nodes[it].bounds.height().toLong() }
                .thenBy { it },
        ).first()
        val best = scan.nodes[bestIndex]
        val resolvedIndex = resolveClickableTargetIndex(scan, bestIndex, expectedPackage)
        if (resolvedIndex != null) {
            val resolved = scan.nodes[resolvedIndex]
            if (passesAdControlSize(resolved.bounds, windowBounds) &&
                isBoundsInside(resolved.bounds, windowBounds) &&
                !isCenterOccluded(resolved.bounds, scan.context)
            ) {
                return resolved
            }
        }
        return best
    }

    private fun isSkipResourceName(resourceName: String): Boolean {
        if (resourceName.isEmpty()) return false
        if (resourceName in CampusAssistRuleSet.VERIFIED_SKIP_RESOURCE_NAMES) return true
        if (resourceName == "ad_skip") return true
        return resourceName.contains("skip")
    }

    // ---- 节点扫描、页面识别与验证 ----

    private fun analyzePage(scan: WindowScan): PageScan {
        val visibleNodes = scan.nodes.filter { it.visible }
        val effectivePkg = scan.pkg

        val hasContent = visibleNodes.any {
            it.text.isNotEmpty() || it.description.isNotEmpty() || it.clickable
        }
        val loading = visibleNodes.any { n ->
            n.className.contains("ProgressBar") ||
                n.text in LOADING_TEXTS || n.description in LOADING_TEXTS
        }
        val tutorial = visibleNodes.any { n ->
            n.text in TUTORIAL_TEXTS || n.description in TUTORIAL_TEXTS
        }
        val media = visibleNodes.any { n ->
            n.className == "android.widget.SeekBar" ||
                n.className.contains("MediaController") ||
                n.text in MEDIA_TEXTS || n.description in MEDIA_TEXTS ||
                n.viewId.contains("media_session", ignoreCase = true) ||
                n.viewId.contains("mediacontroller", ignoreCase = true)
        }
        val sensitive = detectSensitivePage(scan)

        val homeLabels = ArrayList<Int>()
        val waterCodeLabels = ArrayList<Int>()
        val acquireLabels = ArrayList<Int>()
        var waterTitleSeen = false
        var codeTitleSeen = false
        var verifiedCodeControlSeen = false

        for (index in scan.nodes.indices) {
            val n = scan.nodes[index]
            if (!n.visible || !n.enabled || n.editable || n.password) continue
            val labels = buildList {
                if (n.text.isNotEmpty()) add(n.text)
                if (n.description.isNotEmpty() && n.description != n.text) add(n.description)
            }
            var isHomeLabel = false
            for (label in labels) {
                val compact = label.filterNot { it.isWhitespace() }
                if (compact.contains("统一水控") && compact.length <= 8) isHomeLabel = true
                if (label == "生活用水") waterTitleSeen = true
                if (label == "用水码") {
                    if (waterCodeLabels.lastOrNull() != index) waterCodeLabels.add(index)
                }
                if (label == "预约码" || label == "我的用水码") codeTitleSeen = true
                if (label == "点击获取") {
                    if (acquireLabels.lastOrNull() != index) acquireLabels.add(index)
                }
                if (matchesAnyMarker(label, CampusAssistRuleSet.VERIFIED_CODE_PAGE_CONTROLS)) {
                    verifiedCodeControlSeen = true
                }
            }
            if (n.viewId.isNotEmpty() &&
                matchesAnyMarker(n.viewId, CampusAssistRuleSet.VERIFIED_CODE_PAGE_CONTROLS)
            ) {
                verifiedCodeControlSeen = true
            }
            if (isHomeLabel && homeLabels.lastOrNull() != index) homeLabels.add(index)
        }

        val homeTargets = homeLabels
            .mapNotNull { resolveClickableTargetIndex(scan, it, effectivePkg) }
            .distinct()
        // 小程序/WebView 的文字节点可能没有原生 isClickable 容器：直接以文字节点本身作为手势落点。
        val waterTargets = waterCodeLabels
            .filter { isDirectTapCandidate(scan, it, effectivePkg) }
            .distinct()
        val acquireTargets = acquireLabels
            .filter { isDirectTapCandidate(scan, it, effectivePkg) }
            .distinct()

        val existingCodeVisible = markersVisible(scan, CampusAssistRuleSet.EXISTING_CODE_MARKERS)
        val acquireSuccessVisible = markersVisible(scan, CampusAssistRuleSet.ACQUIRED_SUCCESS_MARKERS)

        val homeSeen = homeTargets.size == 1 || (homeTargets.isEmpty() && homeLabels.isNotEmpty())
        val waterSeen = waterTitleSeen && waterCodeLabels.isNotEmpty()
        val codeSeen = codeTitleSeen && (
            acquireLabels.isNotEmpty() || existingCodeVisible || verifiedCodeControlSeen
            )

        return PageScan(
            sensitive = sensitive,
            adEvidence = detectAdEvidence(scan),
            skipCandidateVisible = findSkipTarget(scan, effectivePkg) != null,
            loading = loading,
            hasContent = hasContent,
            tutorial = tutorial,
            media = media,
            homeSeen = homeSeen,
            waterSeen = waterSeen,
            codeSeen = codeSeen,
            codeTitleSeen = codeTitleSeen,
            homeTargetIndex = homeTargets.singleOrNull(),
            homeTargetCount = homeTargets.size,
            waterCodeTargetIndex = waterTargets.singleOrNull(),
            waterTargetCount = waterTargets.size,
            acquireTargetIndex = acquireTargets.singleOrNull(),
            acquireTargetCount = acquireTargets.size,
            existingCodeVisible = existingCodeVisible,
            acquireSuccessVisible = acquireSuccessVisible,
        )
    }

    /** 文字节点本身可见、归属目标包且屏幕坐标有效即可作为手势落点，不要求存在原生可点击容器。 */
    private fun isDirectTapCandidate(scan: WindowScan, index: Int, expectedPackage: String): Boolean {
        val n = scan.nodes.getOrNull(index) ?: return false
        if (!n.visible || !n.enabled || n.editable || n.password) return false
        if (n.pkg != expectedPackage) return false
        if (!isBoundsInside(n.bounds, scan.windowBounds)) return false
        if (isCenterOccluded(n.bounds, scan.context)) return false
        return true
    }

    private fun detectSensitivePage(scan: WindowScan): SensitiveKind? {
        val visible = scan.nodes.withIndex().filter { it.value.visible }
        val strings = ArrayList<String>()
        for ((_, n) in visible) {
            if (n.text.isNotEmpty()) strings.add(n.text)
            if (n.description.isNotEmpty() && n.description != n.text) strings.add(n.description)
        }
        // 支付/收银台强信号。
        if (strings.any { text ->
                text in STRONG_PAYMENT_TEXTS ||
                    text.contains("支付密码") ||
                    text.contains("确认支付") ||
                    text.contains("立即支付") ||
                    text.contains("向商家付款")
            }
        ) {
            return SensitiveKind.PAYMENT
        }
        // 登录页。
        if (strings.any { text ->
                text in LOGIN_EXACT_TEXTS || LOGIN_HINT_TEXTS.any { hint -> text.contains(hint) }
            }
        ) {
            return SensitiveKind.LOGIN
        }
        // 授权、身份验证等需要人工确认的页面：只认非可点击的标题/说明，避免把首页服务入口误判为页面。
        for ((index, n) in visible) {
            val isActionable = resolveClickableTargetIndex(scan, index, scan.pkg) != null
            if (isActionable) continue
            for (label in listOf(n.text, n.description)) {
                if (label.isNotEmpty() && AUTH_TEXTS.any { marker ->
                        label == marker || (label.contains(marker) && label.length <= marker.length + 4)
                    }
                ) {
                    return SensitiveKind.AUTHORIZATION
                }
            }
        }
        // 付款码/收付款页面标题（首页上的同名快捷入口可点击，不算页面标题）。
        for ((index, n) in visible) {
            val labelList = listOf(n.text, n.description)
            val weakTitle = labelList.any { it in WEAK_PAYMENT_TITLES }
            if (!weakTitle) continue
            val actionable = resolveClickableTargetIndex(scan, index, scan.pkg) != null
            if (!actionable) return SensitiveKind.PAYMENT
        }
        if (visible.any { it.value.password }) return SensitiveKind.PAYMENT
        return null
    }

    private fun markersVisible(scan: WindowScan, markers: Set<String>): Boolean {
        if (markers.isEmpty()) return false
        for (n in scan.nodes) {
            if (!n.visible) continue
            if (matchesAnyMarker(n.text, markers) || matchesAnyMarker(n.description, markers) ||
                matchesAnyMarker(n.viewId, markers)
            ) {
                return true
            }
        }
        return false
    }

    private fun matchesAnyMarker(value: String, markers: Set<String>): Boolean {
        if (value.isEmpty() || markers.isEmpty()) return false
        val lower = value.lowercase(Locale.ROOT)
        if (markers.contains(lower)) return true
        val resource = resourceNamePart(lower)
        return markers.contains(resource)
    }

    private fun detectAdEvidence(scan: WindowScan): Boolean {
        var hasVerifiedContainer = false
        var hasAdLabel = false
        var hasCountdown = false
        for (n in scan.nodes) {
            if (!n.visible) continue
            val resource = resourceNamePart(n.viewId)
            if (resource.isNotEmpty() &&
                (resource in CampusAssistRuleSet.VERIFIED_AD_CONTAINER_NAMES ||
                    n.viewId.lowercase(Locale.ROOT) in CampusAssistRuleSet.VERIFIED_AD_CONTAINER_NAMES)
            ) {
                hasVerifiedContainer = true
            }
            for (label in listOf(n.text, n.description)) {
                if (label.isEmpty()) continue
                if (looksLikeAdLabel(label)) hasAdLabel = true
                if (COUNTDOWN_FRAGMENT_REGEX.containsMatchIn(label) && label.length <= 12) {
                    hasCountdown = true
                }
            }
        }
        // 独立广告证据：已核验广告容器，或广告标识与倒计时组合。单独的跳过文字/资源名不算证据。
        return hasVerifiedContainer || (hasAdLabel && hasCountdown)
    }

    private fun looksLikeAdLabel(label: String): Boolean {
        if (label.contains("跳过") || label.contains("关闭")) return false
        if (label == "广告") return true
        return label.contains("广告") && label.length <= 8
    }

    private fun matchesSkipText(node: UiNode): Boolean {
        for (label in listOf(node.text, node.description)) {
            if (label.isEmpty()) continue
            if (label in SKIP_EXACT_TEXTS) return true
            if (SKIP_TEXT_REGEX.matches(label)) return true
        }
        return false
    }

    private fun passesAdControlSize(bounds: Rect, windowBounds: Rect): Boolean {
        if (bounds.width() <= 0 || bounds.height() <= 0) return false
        if (windowBounds.width() <= 0 || windowBounds.height() <= 0) return false
        val narrow = bounds.width().toLong() * 2L < windowBounds.width().toLong()
        val short = bounds.height().toLong() * 100L < windowBounds.height().toLong() * 15L
        return narrow && short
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

    /**
     * 父节点必须是同一语义控件：排除整页容器、大卡片和含其他可点击操作的区域。
     * 只有起始节点自身不可点击时才向上查找（最多 4 层）。
     */
    private fun isSafeClickableParent(scan: WindowScan, index: Int): Boolean {
        val n = scan.nodes[index]
        val window = scan.windowBounds
        val wArea = window.width().toLong() * window.height().toLong()
        val area = n.bounds.width().toLong() * n.bounds.height().toLong()
        if (wArea <= 0L || area <= 0L) return false
        if (area * 100L >= wArea * 40L) return false
        val nearlyFullWidth = n.bounds.width().toLong() * 100L >= window.width().toLong() * 85L
        val tallEnough = n.bounds.height().toLong() * 100L >= window.height().toLong() * 30L
        if (nearlyFullWidth && tallEnough) return false
        // 起始节点本身不可点击；到达的父节点若子树里还有其他可点击节点，则属于含多个操作的区域。
        val clickableDescendants = scan.clickableCounts.getOrNull(index)?.minus(1) ?: return false
        return clickableDescendants <= 0
    }

    private fun isInsideWebView(scan: WindowScan, startIndex: Int): Boolean {
        var index = startIndex
        var hops = 0
        while (index >= 0 && hops <= 8) {
            val n = scan.nodes[index]
            if (n.className.contains("WebView", ignoreCase = true)) return true
            index = n.parentIndex
            hops++
        }
        return false
    }

    private fun isBoundsInside(bounds: Rect, windowBounds: Rect): Boolean {
        if (bounds.width() <= 0 || bounds.height() <= 0) return false
        if (windowBounds.width() <= 0 || windowBounds.height() <= 0) return false
        if (bounds.left < 0 || bounds.top < 0) return false
        return windowBounds.left <= bounds.left &&
            windowBounds.top <= bounds.top &&
            windowBounds.right >= bounds.right &&
            windowBounds.bottom >= bounds.bottom
    }

    private fun isCenterOccluded(targetBounds: Rect, context: WindowContext): Boolean {
        if (targetBounds.width() <= 0 || targetBounds.height() <= 0) return true
        val rootWindow = context.windows.firstOrNull { it.id == context.rootWindowId } ?: return true
        val centerX = targetBounds.centerX()
        val centerY = targetBounds.centerY()
        for (w in context.windows) {
            if (w.id == context.rootWindowId) continue
            if (w.layer > rootWindow.layer) {
                val bounds = Rect()
                w.getBoundsInScreen(bounds)
                if (bounds.contains(centerX, centerY)) return true
            }
        }
        return false
    }

    /**
     * 读取窗口集合并验证：
     * - 活动根窗口存在、有有效区域且处于 active；
     * - 无输入法窗口（输入法遮挡时不动作）。
     * 系统侧边栏、悬浮球、普通无障碍叠层或其他非主窗口不再导致整页扫描直接放弃；
     * 具体点击点是否被更高层窗口覆盖仍由 isCenterOccluded 单独判断。
     */
    private fun inspectWindows(root: AccessibilityNodeInfo): WindowContext? {
        val list: List<AccessibilityWindowInfo>? = try {
            windows
        } catch (_: Exception) {
            null
        }
        if (list.isNullOrEmpty()) return null
        val rootWindow = list.firstOrNull { it.id == root.windowId } ?: return null
        val bounds = Rect()
        try {
            rootWindow.getBoundsInScreen(bounds)
        } catch (_: Exception) {
            return null
        }
        if (bounds.width() <= 0 || bounds.height() <= 0) return null
        if (!rootWindow.isActive) return null
        if (list.any { it.type == AccessibilityWindowInfo.TYPE_INPUT_METHOD }) return null
        return WindowContext(rootWindow.id, bounds, list)
    }

    private fun buildScan(root: AccessibilityNodeInfo, context: WindowContext): WindowScan {
        val nodes = ArrayList<UiNode>(64)
        collectNodes(root, -1, 0, nodes)
        val clickableCounts = IntArray(nodes.size) { if (nodes[it].clickable) 1 else 0 }
        for (i in nodes.indices.reversed()) {
            val parent = nodes[i].parentIndex
            if (parent in nodes.indices) clickableCounts[parent] += clickableCounts[i]
        }
        return WindowScan(context, nodes, clickableCounts)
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
            bounds = rect,
        )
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
            collectNodes(child, out.lastIndex, depth + 1, out)
        }
    }

    // ---- 点击与手势 ----

    /**
     * 返回 true 只表示动作已提交给系统，不代表业务成功。
     * 普通节点优先 ACTION_CLICK；只有返回 false（明确未提交）才按允许条件回退手势。
     * 小程序/WebView 节点优先手势、失败回退 ACTION_CLICK；广告跳过控件 ACTION_CLICK 失败回退手势。
     */
    private fun performNodeClick(
        node: AccessibilityNodeInfo,
        preferGesture: Boolean,
        allowGestureFallback: Boolean = false,
    ): Boolean {
        if (!revalidateClickTarget(node)) return false
        if (preferGesture) {
            if (dispatchTap(node)) return true
            if (!revalidateClickTarget(node)) return false
            return tryNodeClick(node)
        }
        if (tryNodeClick(node)) return true
        if (!allowGestureFallback) return false
        if (!revalidateClickTarget(node)) return false
        return dispatchTap(node)
    }

    private fun tryNodeClick(node: AccessibilityNodeInfo): Boolean {
        return try {
            node.performAction(AccessibilityNodeInfo.ACTION_CLICK)
        } catch (_: Exception) {
            false
        }
    }

    private fun dispatchTap(node: AccessibilityNodeInfo): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.N) return false
        val now = SystemClock.elapsedRealtime()
        if (lastGestureDispatchAtMs >= 0L &&
            now < lastGestureDispatchAtMs + WaterCodeTaskState.MIN_ACTION_INTERVAL_MS
        ) {
            return false
        }
        val bounds = Rect()
        try {
            node.getBoundsInScreen(bounds)
        } catch (_: Exception) {
            return false
        }
        if (bounds.width() <= 0 || bounds.height() <= 0) return false
        val path = Path()
        path.moveTo(bounds.exactCenterX(), bounds.exactCenterY())
        val gesture = GestureDescription.Builder()
            .addStroke(GestureDescription.StrokeDescription(path, 0L, TAP_DURATION_MS))
            .build()
        val token = ++gestureCounter
        val callback = object : AccessibilityService.GestureResultCallback() {
            override fun onCompleted(gestureDescription: GestureDescription) {
                onGestureFinished(token)
            }

            override fun onCancelled(gestureDescription: GestureDescription) {
                onGestureFinished(token)
            }
        }
        val dispatched = try {
            dispatchGesture(gesture, callback, null)
        } catch (_: Exception) {
            false
        }
        if (dispatched) {
            lastGestureDispatchAtMs = now
            pendingGestureToken = token
            gestureInFlight = true
        }
        return dispatched
    }

    private fun onGestureFinished(token: Long) {
        if (token == 0L || token != pendingGestureToken) return
        pendingGestureToken = 0L
        gestureInFlight = false
        // 手势完成或取消都只复查页面，不据此宣告业务成功。
        if (initialized) scheduleEvaluate(0L)
    }

    private fun invalidateGesture() {
        pendingGestureToken = 0L
        gestureInFlight = false
    }

    /**
     * 提交前重新核对：任务/会话仍有效、节点仍可见可用、活动根节点、窗口 ID、归属包、
     * 屏幕矩形、窗口活动状态、遮挡与节流窗口。任何一项失败都不发送手势或控件点击。
     */
    private fun revalidateClickTarget(node: AccessibilityNodeInfo): Boolean {
        val now = SystemClock.elapsedRealtime()
        val active = state.activeSnapshot()
        val expectedPackage: String
        if (active != null) {
            if (now >= active.deadlineAtMs) return false
            expectedPackage = active.targetPackage
            if (currentForegroundPkg != expectedPackage) return false
        } else {
            if (!initialized || !prefs.isAdSkipEnabled()) return false
            if (!baselineEstablished || sessionId <= 0L) return false
            if (sessionId == globalSuppressedSessionId) return false
            if (foregroundChangedAtMs <= 0L || now < foregroundChangedAtMs) return false
            if (now - foregroundChangedAtMs > GLOBAL_SCAN_WINDOW_MS) return false
            expectedPackage = currentForegroundPkg ?: return false
            if (prefs.isWhitelisted(expectedPackage)) return false
            if (isBypassActive(expectedPackage, now)) return false
        }
        val visible = try { node.isVisibleToUser } catch (_: Exception) { false }
        val enabled = try { node.isEnabled } catch (_: Exception) { false }
        val editable = try { node.isEditable } catch (_: Exception) { true }
        val password = try { node.isPassword } catch (_: Exception) { true }
        if (!visible || !enabled || editable || password) return false
        val nodePackage = try { node.packageName?.toString() } catch (_: Exception) { null }
        if (nodePackage != expectedPackage) return false
        val bounds = Rect()
        try {
            node.getBoundsInScreen(bounds)
        } catch (_: Exception) {
            return false
        }
        if (bounds.width() <= 0 || bounds.height() <= 0) return false

        val root = safeRootNode() ?: return false
        try {
            val rootPackage = try { root.packageName?.toString() } catch (_: Exception) { null }
            if (rootPackage != expectedPackage) return false
            val nodeWindow = try { node.windowId } catch (_: Exception) { -1 }
            if (nodeWindow != root.windowId) return false
            val windowContext = inspectWindows(root) ?: return false
            if (!isBoundsInside(bounds, windowContext.rootBounds)) return false
            if (isCenterOccluded(bounds, windowContext)) return false
            return true
        } finally {
            recycleNodeSafe(root)
        }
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

    /**
     * 真实应用包（用于前台会话）。输入法、系统界面、系统权限弹窗等不算真实应用切换；
     * 系统设置属于真实应用（用户切到设置会取消任务），但仍受保护名单约束不跳广告。
     */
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

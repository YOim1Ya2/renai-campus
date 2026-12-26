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

/**
 * 进程级任务状态。任务结果需要在无障碍服务断开后仍可按 taskId 查询，
 * 因此状态机不归属于某个服务实例；进程重启后自然丢失（查询返回 null 或 unknown_task）。
 */
internal object CampusAssistRuntime {
    val taskState: WaterCodeTaskState = WaterCodeTaskState { SystemClock.elapsedRealtime() }
}

/**
 * 真机核验闸门与已验证规则。
 *
 * 这里只保留脱敏的规则名与资源名，不记录页面文本、节点坐标或码值。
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

    /** 已核验的跳过资源名（取 / 后的资源名部分）。 */
    val VERIFIED_SKIP_RESOURCE_NAMES: Set<String> = setOf("tt_splash_skip", "ksad_splash_skip")

    /** 广告容器资源名，仅作为上下文证据；不再阻止跳过控件点击。 */
    val VERIFIED_AD_CONTAINER_NAMES: Set<String> = emptySet()

    /** 文本跳过候选不再要求固定右上角坐标，只保留小型控件尺寸/屏内/会话窗口等护栏。 */
    const val TEXT_SKIP_POSITION_VERIFIED: Boolean = true
}

private const val MAX_SCAN_NODES = 600
private const val MAX_SCAN_DEPTH = 40
private const val MAX_CHILDREN_PER_NODE = 200
/** 全局前台会话的广告处理窗口：从确认新应用进入前台起算（4.5s 短窗口）。 */
private const val GLOBAL_SCAN_WINDOW_MS = 4_500L
private const val TASK_RECHECK_MS = 500L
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
private const val AD_REVIEW_DELAY_MS = 500L
private const val AD_NORMAL_CONFIRM_GAP_MS = 200L
private const val AD_REVIEW_GRACE_MS = 1_500L
private const val MAX_AD_CLICKS_PER_SESSION = 2
private const val BYPASS_PENDING_TTL_MS = 18_000L
private const val RETRY_STABLE_PAGE_MS = 300L
private const val MISSING_TARGET_CONFIRM_MS = 2_000L
private const val TAP_DURATION_MS = 50L
private const val HOME_STEP_TITLE = "统一水控"

private enum class SensitiveKind { LOGIN, PAYMENT, AUTHORIZATION }

private enum class GesturePurpose { AD, HOME, WATER }

private enum class SkipResourceKind { STRONG, WEAK, NONE }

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
private val LOADING_TEXTS = setOf(
    "加载中", "加载中...", "加载中…", "正在加载", "正在加载...", "正在加载…", "请稍候", "请稍后",
).map(::normalizeLabel).toSet()

/** 仅易校园首页快捷卡片/服务宫格内的文字可命中；全局敏感词表不删除任何一项。 */
private val HOME_SHORTCUT_IGNORABLE_TEXTS = setOf(
    "忘记密码", "修改密码",
    "付款码", "卡充值", "余额查询", "一卡通提现", "自动充值", "明细查询", "缴费大厅",
    "微信领卡", "支付宝领卡",
).map(::normalizeLabel).toSet()

/** 仅作为首页服务入口结构证据的四个文案。 */
private val HOME_SERVICE_ENTRY_TEXTS = setOf("课程表", "学校介绍", "智能填表", "日程提醒")
    .map(::normalizeLabel).toSet()
private val HOME_NAV_TEXTS = setOf("首页", "校园卡", "消息", "我的").map(::normalizeLabel).toSet()

/**
 * 完整短文案跳过规则：点击跳过 / 关闭广告 / 3s 跳过广告 / 跳过 3s / 跳过 | 3 / 3·跳过 / 跳过（3s）。
 * 输入已做 NFKC 并去除全部空白；正则整体匹配，排除“跳过本步骤”“如何关闭广告”等句子。
 */
private val SKIP_TEXT_REGEX = Regex(
    "^(?:(?:点击)?跳过(?:广告)?|关闭广告|\\d{1,2}(?:s|秒)?后?·?跳过(?:广告)?|" +
        "跳过(?:广告)?(?:\\|?\\d{1,2}(?:s|秒)?|\\(\\d{1,2}(?:s|秒)?\\)))$",
)
private val COUNTDOWN_ONLY_REGEX = Regex("^\\d{1,2}(?:s|秒)?$")
private val DIGIT_RUN_REGEX = Regex("\\d+")

private val WEAK_SKIP_RESOURCE_NAMES = setOf("skip_btn", "skip_view", "skip_text", "iv_skip", "tv_skip")
private val AD_CONTAINER_TOKENS = setOf(
    "container", "layout", "view", "root", "dialog", "banner", "card", "frame", "group", "panel", "float",
)
private val AD_DEDICATED_TOKENS = setOf(
    "ad", "ads", "advert", "advertise", "advertising", "gdt", "ksad", "pangle", "baiduad", "mred",
    "sigmob", "mintegral",
)
private val RESOURCE_SPLIT_REGEX = Regex("[^a-z0-9]+")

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
    val selected: Boolean,
    val checked: Boolean,
    val checkable: Boolean,
    val stateDescription: String,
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

private class PageScan(
    val sensitive: SensitiveKind?,
    val loading: Boolean,
    val hasContent: Boolean,
    val hasBusinessContent: Boolean,
    val tutorial: Boolean,
    val media: Boolean,
    val inputActive: Boolean,
    val homeSeen: Boolean,
    val homeStructureRecognized: Boolean,
    val waterSeen: Boolean,
    val codeSeen: Boolean,
    val codeTitleSeen: Boolean,
    val homeTargetIndex: Int?,
    val homeTargetNative: Boolean,
    val homeTargetCount: Int,
    val waterCodeTargetIndex: Int?,
    val waterTargetCount: Int,
    val acquireTargetIndex: Int?,
    val acquireTargetCount: Int,
    val existingCodeVisible: Boolean,
    val acquireSuccessVisible: Boolean,
)

private class HomeCandidate(val index: Int, val native: Boolean)

private class HomeInfo(
    val entries: List<Int>,
    val candidates: List<HomeCandidate>,
    val structureRecognized: Boolean,
)

private class SkipTarget(
    val index: Int,
    val native: Boolean,
    val signature: String,
)

private class AdAnalysis(
    val strong: Boolean,
    val target: SkipTarget?,
    val signature: String,
)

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

/** 当前提交给系统的广告动作上下文。taskId 为 null 表示全局路径。 */
private class AdContext(
    val taskId: String?,
    val packageName: String,
    val taskDeadlineMs: Long,
)

/** 同一前台会话共享的广告点击待复查状态。 */
private class AdPending(
    val sessionId: Long,
    val packageName: String,
    val taskId: String?,
    val windowId: Int,
    val targetSignature: String,
    val adSignature: String,
) {
    var submitCount: Int = 1
    var accepted: Boolean = false
    var firstSubmitAtMs: Long = 0L
    var lastSubmitAtMs: Long = 0L
    var firstWasNative: Boolean = false
    var nativeReturnedTrue: Boolean = false
    var lastSubmitWasGesture: Boolean = false
    var gestureFinishedAtMs: Long? = null
    var awaitingGestureToken: Long = 0L
    var gestureCompleted: Boolean = false
    var normalStreak: Int = 0
    var lastNormalAtMs: Long = 0L
}

/** 首页“统一水控”步骤的原生点击/手势回退记录；同一任务最多各一次。 */
private class HomePending(
    val taskId: String,
    val sessionId: Long,
    val windowId: Int,
    val targetSignature: String,
    val nativeCandidate: Boolean,
    val nativeSubmittedAtMs: Long,
) {
    var nativeReturnedTrue: Boolean = false
    var gestureSubmitted: Boolean = false
    var gestureSubmittedAtMs: Long = 0L
    var gestureFinishedAtMs: Long? = null
    var gestureCompleted: Boolean = false
    var awaitingGestureToken: Long = 0L
    var gestureDispatchFailed: Boolean = false
    var lastActionAtMs: Long = 0L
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

    private val state: WaterCodeTaskState get() = CampusAssistRuntime.taskState
    private val prefs: CampusAssistPrefs get() = CampusAssistPrefs.getInstance(applicationContext)
    private val mainHandler = Handler(Looper.getMainLooper())

    private var initialized = false
    private var lastHandledResultTaskId: String? = null

    // ---- 前台会话：从确认真实应用进入前台开始，到确认切离/锁屏/服务断开结束 ----
    private var baselineEstablished = false
    private var currentForegroundPkg: String? = null
    private var foregroundChangedAtMs = 0L
    private var sessionId = 0L
    private var globalSuppressedSessionId = -1L
    private var bypassPackage: String? = null
    private var bypassStartedAtMs = 0L
    private var bypassEnteredTarget = false

    // ---- 同一前台会话共享的广告状态（全局与任务路径共享，任务接管/结束均不重置） ----
    private var adClicksSubmitted = 0
    private var adCounted = false
    private var adLocked = false
    private var adPending: AdPending? = null

    // ---- 全局开屏跳过短窗口状态（与任务路径隔离，主动让行） ----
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

    // ---- 首页“统一水控”步骤：每任务一次原生点击、一次手势 ----
    private var homeAttemptsTaskId: String? = null
    private var homeNativeUsed = false
    private var homeGestureUsed = false
    private var homeRetryBlockedTaskId: String? = null
    private var homePending: HomePending? = null

    private var imePackages: Set<String> = emptySet()
    private var imeCacheAtMs = 0L

    // 定时器、待处理手势与节点引用都不落盘，也不长期持有。
    private var timeoutRunnable: Runnable? = null
    private var evaluateRunnable: Runnable? = null
    private var evaluatePending = false
    private var gestureCounter = 0L
    private var gestureInFlightToken = 0L
    private var gestureInFlightSession = -1L
    private var gestureInFlightTaskId: String? = null
    private var gestureInFlightPurpose: GesturePurpose? = null
    private var gestureInFlightSinceMs = 0L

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
        stopGlobalAdWindow("service_connected")
        invalidateGesture()
        resetPageTransient()
        clearBypass()
        clearHomeState()
        resetAdSessionState()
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
        stopGlobalAdWindow("interrupted")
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
        stopGlobalAdWindow("service_destroyed")
        invalidateGesture()
        endForegroundSessionInternal()
        clearBypass()
        resetPageTransient()
        clearHomeState()
        baselineEstablished = false
        currentForegroundPkg = null
        foregroundChangedAtMs = 0L
        sessionId = 0L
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
            // 锁屏结束当前前台会话（包含待复查广告与计数状态）；解锁后必须重新确认进入前台。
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
        // 事件与 500ms 复查合并为一次处理；同包 Activity/弹窗/输入法变化不重置会话时间与计数。
        scheduleEvaluate(0L)
    }

    /**
     * 真实前台应用切换：生成新会话、重置该会话的广告状态，并处理任务取消。
     * 输入法、系统浮层、权限弹窗不会调用本方法，因此不会重置前台计时。
     */
    private fun switchForeground(packageName: String, now: Long) {
        if (!initialized) return
        if (!baselineEstablished) {
            baselineEstablished = true
            currentForegroundPkg = packageName
            foregroundChangedAtMs = 0L
            sessionId = 0L
            resetAdSessionState()
            handleBypassOnForeground(packageName, now)
            handleTaskOnForeground(packageName, now)
            scheduleEvaluate(0L)
            return
        }
        if (packageName == currentForegroundPkg) return

        invalidateGesture()
        stopGlobalAdWindow("pkg_switch")
        currentForegroundPkg = packageName
        foregroundChangedAtMs = now
        sessionId += 1L
        resetAdSessionState()
        handleBypassOnForeground(packageName, now)
        handleTaskOnForeground(packageName, now)
        maybeStartGlobalAdWindow(packageName, now)
        scheduleEvaluate(0L)
    }

    /** 清空当前会话的广告状态；只允许在进入全新前台会话或服务重置时调用。 */
    private fun resetAdSessionState() {
        adClicksSubmitted = 0
        adCounted = false
        adLocked = false
        adPending = null
    }

    /** 锁屏/断开时结束前台会话；不重置任务状态机（任务另行结束）与用户偏好。 */
    private fun endForegroundSessionInternal() {
        stopGlobalAdWindow("session_end")
        invalidateGesture()
        currentForegroundPkg = null
        foregroundChangedAtMs = 0L
        sessionId += 1L
        resetAdSessionState()
        homePending = null
        cancelScheduledEvaluate()
    }

    private fun endForegroundSessionOnLock() {
        if (currentForegroundPkg == null) return
        // 锁屏后解锁时即使回到同一包名，也必须重新从“进入前台”开始计新会话。
        baselineEstablished = true
        endForegroundSessionInternal()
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

    private fun clearBypass() {
        bypassPackage = null
        bypassStartedAtMs = 0L
        bypassEnteredTarget = false
    }

    private fun clearHomeState() {
        homeAttemptsTaskId = null
        homeNativeUsed = false
        homeGestureUsed = false
        homeRetryBlockedTaskId = null
        homePending = null
    }

    private fun ensureHomeAttemptState(taskId: String) {
        if (homeAttemptsTaskId != taskId) {
            homeAttemptsTaskId = taskId
            homeNativeUsed = false
            homeGestureUsed = false
            homeRetryBlockedTaskId = null
            homePending = null
        }
    }

    // ---- 桥接层调用的任务管理（主线程） ----

    /** 新的启动请求到达：旧任务、旧定时器、旧手势回调和旧结果资格全部撤销。 */
    fun invalidateForNewRequest() {
        clearTimeout()
        cancelScheduledEvaluate()
        stopGlobalAdWindow("yield_to_request")
        invalidateGesture()
        clearBypass()
        state.reset()
        lastHandledResultTaskId = null
        resetPageTransient()
        // 旧任务拥有的广告待复查状态失效；会话级已消耗次数与计数不回退。
        if (adPending != null) adPending = null
        clearHomeState()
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
        ensureHomeAttemptState(task.taskId)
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
            homePending = null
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
        stopGlobalAdWindow("disabled")
        if (adPending?.taskId == null) adPending = null
        if (state.activeSnapshot() == null) {
            cancelScheduledEvaluate()
            invalidateGesture()
        }
    }

    fun onWhitelistChanged() {
        val pkg = currentForegroundPkg
        if (pkg != null && prefs.isWhitelisted(pkg)) {
            stopGlobalAdWindow("whitelisted")
            if (adPending?.packageName == pkg) adPending = null
            if (state.activeSnapshot() == null) {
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

    private fun runEvaluation() {
        if (!initialized) return
        val now = SystemClock.elapsedRealtime()
        val expired = state.expireIfDue()
        if (expired != null) onTaskEnded(expired)
        if (state.activeSnapshot() != null) {
            stopGlobalAdWindow("yield_to_water_task")
            evaluateTask()
            if (state.activeSnapshot() != null) {
                scheduleEvaluate(TASK_RECHECK_MS)
                return
            }
        }
        evaluateGlobal(now)
    }

    private fun onTaskEnded(result: WaterCodeTaskState.TaskResult) {
        if (lastHandledResultTaskId == result.taskId) return
        lastHandledResultTaskId = result.taskId
        clearTimeout()
        cancelScheduledEvaluate()
        invalidateGesture()
        resetPageTransient()
        homePending = null
        // 旧任务拥有或遗留的任务期广告复查立即失效；会话级已消耗次数与计数不回退。
        if (adPending?.taskId != null) adPending = null
        // 任务结束后的当前前台会话（包括因切走而取消时新切入的应用）不启动全局扫描。
        globalSuppressedSessionId = sessionId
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
            endForegroundSessionOnLock()
            return
        }
        val root = safeRootNode()
        if (root == null) {
            interruptAdObservation()
            return
        }
        var serviceScan: ServiceScan? = null
        var rootHandedOver = false
        try {
            val rootPackage = root.packageName?.toString() ?: return
            if (isSensitiveSystemPackage(rootPackage)) {
                finishTask(initial.taskId, WaterCodeTaskState.Status.MANUAL_REQUIRED, "system_sensitive_page")
                return
            }
            if (!isRealAppPackage(rootPackage)) return // 输入法、系统浮层：遮挡期间不动作，计时继续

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

            rootHandedOver = true
            val scan = buildServiceScan(root, rootPackage)
            if (scan == null) {
                interruptAdObservation()
                return
            }
            serviceScan = scan
            val top = scan.topOperable
            if (top == null) {
                // 顶层被系统/其他包/空根/同层未知窗口占据：暂停所有动作，计时继续。
                interruptAdObservation()
                return
            }
            val page = analyzePage(top, task, scan.regularImePresent)
            val ad = analyzeAd(top, task.targetPackage)
            var nowAction = SystemClock.elapsedRealtime()
            task = state.activeSnapshot() ?: return
            if (nowAction >= task.deadlineAtMs) {
                // 任务总超时优先于广告窗口与复查。
                state.expireIfDue()?.let(::onTaskEnded)
                return
            }

            // 广告待复查/任务期广告动作统一处理；与全局路径共享会话配额。
            processAdObservation(
                ctx = AdContext(task.taskId, task.targetPackage, task.deadlineAtMs),
                top = top,
                page = page,
                ad = ad,
                now = nowAction,
            )
            task = state.activeSnapshot() ?: return
            if (task.taskId != initial.taskId) return

            if (page.sensitive != null) {
                val status = if (page.sensitive == SensitiveKind.LOGIN) {
                    WaterCodeTaskState.Status.LOGIN_REQUIRED
                } else {
                    WaterCodeTaskState.Status.MANUAL_REQUIRED
                }
                finishTask(task.taskId, status, "sensitive_page")
                return
            }
            if (adPending?.let { it.sessionId == sessionId && it.taskId == task.taskId } == true) {
                // 广告动作仍在待复查/确认：只读观察，不并行推进水码业务动作，等待确认或复查到期。
                blockHomeRetryIfPending(task.taskId)
                clearStablePage()
                resetMissingTarget()
                return
            }
            if (ad.strong) {
                // 顶层已确认广告弹窗：只允许广告控制器处理跳过控件，等待期间不点击底层首页。
                blockHomeRetryIfPending(task.taskId)
                clearStablePage()
                resetMissingTarget()
                return
            }
            if (page.inputActive) {
                // 实际输入状态：暂停自动动作，保留计时。
                blockHomeRetryIfPending(task.taskId)
                clearStablePage()
                resetMissingTarget()
                return
            }
            if (page.loading) {
                blockHomeRetryIfPending(task.taskId)
                clearStablePage()
                resetMissingTarget()
                return
            }
            if (page.tutorial || page.media) {
                blockHomeRetryIfPending(task.taskId)
                clearStablePage()
                resetMissingTarget()
                return
            }

            val featureCount = listOf(page.homeSeen, page.waterSeen, page.codeSeen).count { it }
            if (featureCount > 1) {
                // 多个互相冲突的页面特征：等待页面稳定，不点击。
                blockHomeRetryIfPending(task.taskId)
                clearStablePage()
                resetMissingTarget()
                return
            }
            val pageKey = when {
                page.codeSeen -> "CODE"
                page.waterSeen -> "WATER"
                page.homeSeen -> "HOME"
                else -> null
            }
            if (pageKey == null) {
                // 页面可能仍在渲染，或仅有弱广告线索但无首页结构：等待下一次事件/复查，不盲点。
                blockHomeRetryIfPending(task.taskId)
                clearStablePage()
                resetMissingTarget()
                return
            }
            nowAction = SystemClock.elapsedRealtime()
            updateStablePage(pageKey, top.windowId, nowAction)

            when (pageKey) {
                "CODE" -> {
                    if (homePending != null) homePending = null
                    handleCodePage(task, top, page, nowAction)
                }
                "WATER" -> {
                    if (homePending != null) homePending = null
                    handleWaterControl(task, top, page, nowAction)
                }
                "HOME" -> handleHome(task, top, page, nowAction)
            }
        } catch (_: Exception) {
            // 失效节点、窗口切换或权限变化：停止本轮；等待下一次事件/复查重新确认页面。
        } finally {
            val s = serviceScan
            if (s != null) {
                s.release()
            } else if (!rootHandedOver) {
                recycleNodeSafe(root)
            }
        }
    }

    /** 首页步骤已有待复查动作时，出现加载、弹窗、敏感页或未知页面后不再补点。 */
    private fun blockHomeRetryIfPending(taskId: String) {
        val pending = homePending ?: return
        if (pending.taskId != taskId) return
        homeRetryBlockedTaskId = taskId
        homePending = null
    }

    private fun interruptAdObservation() {
        val pending = adPending ?: return
        pending.normalStreak = 0
        pending.lastNormalAtMs = 0L
    }

    private fun handleHome(
        task: WaterCodeTaskState.TaskSnapshot,
        scan: WindowScan,
        page: PageScan,
        now: Long,
    ) {
        if (task.step.ordinal >= WaterCodeTaskState.Step.WATER_CONTROL.ordinal) return
        if (!CampusAssistRuleSet.EASYCAMPUS_NAV_CLICKS_VERIFIED) return
        ensureHomeAttemptState(task.taskId)
        if (homeRetryBlockedTaskId == task.taskId) return
        val action = WaterCodeTaskState.Action.OPEN_WATER_CONTROL
        val index = page.homeTargetIndex
        val native = page.homeTargetNative
        val currentSignature = if (index != null) homeTargetSignature(scan, index, native) else null

        val pending = homePending
        if (pending != null && (pending.taskId != task.taskId || pending.sessionId != sessionId)) {
            homePending = null
        }
        val activePending = homePending
        if (activePending != null) {
            // 窗口或目标变化：不补点。
            if (activePending.windowId != scan.windowId ||
                index == null || currentSignature == null ||
                currentSignature != activePending.targetSignature
            ) {
                homeRetryBlockedTaskId = task.taskId
                homePending = null
                return
            }
            if (activePending.gestureSubmitted) {
                // 原生＋手势或直接手势已用完：只等待页面推进/超时，不再追加手势。
                return
            }
            if (activePending.awaitingGestureToken != 0L) return
            if (!activePending.nativeReturnedTrue) {
                // 原生明确返回失败：重新获取校验后立即回退一次手势，额度至此用完。
                if (homeGestureUsed) {
                    homeRetryBlockedTaskId = task.taskId
                    homePending = null
                    return
                }
                submitTaskAction(
                    task = task,
                    action = action,
                    targetIndex = index,
                    scan = scan,
                    preferGesture = true,
                    allowGestureFallback = true,
                )
                return
            }
            // 原生返回成功只表示已提交：约 500ms 后复查，仍为同一稳定首页才最多补一次手势。
            if (now < activePending.nativeSubmittedAtMs + AD_REVIEW_DELAY_MS) return
            val stableKey = "HOME:${scan.windowId}"
            if (stablePageKey != stableKey) return
            if (stablePageSinceMs > activePending.nativeSubmittedAtMs) {
                // 页面曾经离开/重绘后再回到首页：不是原稳定页面，不补点。
                homeRetryBlockedTaskId = task.taskId
                homePending = null
                return
            }
            if (homeGestureUsed) return
            submitTaskAction(
                task = task,
                action = action,
                targetIndex = index,
                scan = scan,
                preferGesture = true,
                allowGestureFallback = true,
            )
            return
        }

        // 没有待复查动作：本步骤尚未使用任何动作时才允许首次提交。
        if (index == null || currentSignature == null) {
            if (!homeNativeUsed && !homeGestureUsed &&
                noteMissingTarget(task.taskId, action, now)
            ) {
                finishTask(task.taskId, WaterCodeTaskState.Status.TARGET_NOT_FOUND, "home_entry_missing")
            }
            return
        }
        resetMissingTarget()
        if (homeNativeUsed || homeGestureUsed) return
        // 原生目标优先；只有安全文字落点时为 preferGesture=true，直接派发手势。
        submitTaskAction(
            task = task,
            action = action,
            targetIndex = index,
            scan = scan,
            preferGesture = !native,
            allowGestureFallback = true,
        )
    }

    private fun homeTargetSignature(scan: WindowScan, index: Int, native: Boolean): String? {
        val n = scan.nodes.getOrNull(index) ?: return null
        val b = n.bounds
        return "$native|${n.viewId}|${n.className}|${b.left},${b.top},${b.right},${b.bottom}|${normalizeLabel(n.text)}|${normalizeLabel(n.description)}"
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
        // 小程序/WebView 的文字节点不一定暴露原生可点击容器：直接手势点击文字中心。
        val prefer = CampusAssistRuleSet.TARGET_WEBVIEW_GESTURE_VERIFIED
        submitTaskAction(
            task = current,
            action = action,
            targetIndex = targetIndex,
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
        // 优先 dispatchGesture 点击文字节点安全可见中心，派发失败时由 submitTaskAction 在同一次校验内回退 ACTION_CLICK。
        val submitted = submitTaskAction(
            task = current,
            action = WaterCodeTaskState.Action.ACQUIRE_CODE,
            targetIndex = targetIndex,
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
        if (gestureInFlightToken != 0L) return false
        if ((task.attempts[action] ?: 0) >= 2) return false
        if (stablePageKey == null) return false
        return now >= stablePageSinceMs + RETRY_STABLE_PAGE_MS
    }

    /**
     * 提交一次水码流程业务动作（用水码/点击获取）。
     * 调用前本次评估已重新读取窗口与节点；native 之外的动作都在当前安全可见区域中心派发手势。
     * 返回 true 仅表示动作已提交给系统，不代表业务成功。
     */
    private fun submitTaskAction(
        task: WaterCodeTaskState.TaskSnapshot,
        action: WaterCodeTaskState.Action,
        targetIndex: Int,
        scan: WindowScan,
        preferGesture: Boolean,
        allowGestureFallback: Boolean,
    ): Boolean {
        if (action == WaterCodeTaskState.Action.OPEN_WATER_CONTROL) {
            return submitHomeAction(task, targetIndex, scan, preferGesture, allowGestureFallback)
        }
        if (state.activeTaskId() != task.taskId) return false
        if (gestureInFlightToken != 0L) return false
        val target = scan.nodes.getOrNull(targetIndex) ?: return false
        if (target.pkg != task.targetPackage) return false
        if (!target.visible || !target.enabled || target.editable || target.password) return false
        val safe = safeTargetBounds(scan, targetIndex) ?: return false

        val recorded = state.recordSubmission(task.taskId, action)
        if (recorded != WaterCodeTaskState.Submission.SUBMITTED) {
            if (recorded == WaterCodeTaskState.Submission.EXPIRED) {
                state.expireIfDue()?.let(::onTaskEnded)
            }
            return false
        }
        val submitted = if (preferGesture) {
            val dispatched = dispatchGestureAt(safe, GesturePurpose.WATER, task.taskId, sessionId)
            if (dispatched) {
                true
            } else if (allowGestureFallback) {
                tryNodeClick(target.node)
            } else {
                false
            }
        } else {
            if (tryNodeClick(target.node)) {
                true
            } else if (allowGestureFallback) {
                dispatchGestureAt(safe, GesturePurpose.WATER, task.taskId, sessionId)
            } else {
                false
            }
        }
        if (!submitted) {
            state.rollbackSubmission(task.taskId, action)
            return false
        }
        return true
    }

    /**
     * 首页“统一水控”动作提交（由 submitTaskAction 分派）。allowGestureFallback 始终为 true；
     * 原生明确失败后的回退在下一轮重新扫描/校验后执行；原生成功后的补点仅在约 500ms 复查仍为原稳定首页时执行。
     */
    private fun submitHomeAction(
        task: WaterCodeTaskState.TaskSnapshot,
        targetIndex: Int,
        scan: WindowScan,
        preferGesture: Boolean,
        allowGestureFallback: Boolean,
    ): Boolean {
        if (state.activeTaskId() != task.taskId) return false
        val activeNow = state.activeSnapshot() ?: return false
        if (activeNow.taskId != task.taskId || SystemClock.elapsedRealtime() >= activeNow.deadlineAtMs) return false
        if (task.step.ordinal >= WaterCodeTaskState.Step.WATER_CONTROL.ordinal) return false
        if (gestureInFlightToken != 0L) return false
        if (targetIndex !in scan.nodes.indices) return false
        val target = scan.nodes[targetIndex]
        if (target.pkg != task.targetPackage) return false
        if (!target.visible || !target.enabled || target.editable || target.password) return false
        val pending = homePending?.takeIf {
            it.taskId == task.taskId && it.sessionId == sessionId
        }
        val safe = safeTargetBounds(scan, targetIndex) ?: return false
        val nativeFlag = pending?.nativeCandidate ?: !preferGesture
        val signature = homeTargetSignature(scan, targetIndex, nativeFlag) ?: return false
        if (pending == null) {
            // 首次提交：本步骤尚未使用任何动作。
            if (homeNativeUsed || homeGestureUsed) return false
            if (preferGesture) {
                // 仅有安全文字落点：直接手势，之后不再追加手势。
                if (!allowGestureFallback && !CampusAssistRuleSet.TARGET_WEBVIEW_GESTURE_VERIFIED) return false
                val dispatched = dispatchGestureAt(safe, GesturePurpose.HOME, task.taskId, sessionId)
                val recorded = HomePending(
                    taskId = task.taskId,
                    sessionId = sessionId,
                    windowId = scan.windowId,
                    targetSignature = signature,
                    nativeCandidate = nativeFlag,
                    nativeSubmittedAtMs = SystemClock.elapsedRealtime(),
                )
                recorded.gestureSubmitted = true
                recorded.gestureSubmittedAtMs = SystemClock.elapsedRealtime()
                recorded.lastActionAtMs = recorded.gestureSubmittedAtMs
                recorded.awaitingGestureToken = if (dispatched) gestureInFlightToken else 0L
                recorded.gestureFinishedAtMs = if (dispatched) null else recorded.gestureSubmittedAtMs
                recorded.gestureDispatchFailed = !dispatched
                homeGestureUsed = true
                homePending = recorded
                return dispatched
            }
            // 原生点击前已重新扫描窗口与节点；safe 校验可见区域、窗口遮挡与同窗覆盖。
            val returned = tryNodeClick(target.node)
            val recorded = HomePending(
                taskId = task.taskId,
                sessionId = sessionId,
                windowId = scan.windowId,
                targetSignature = signature,
                nativeCandidate = nativeFlag,
                nativeSubmittedAtMs = SystemClock.elapsedRealtime(),
            )
            recorded.nativeReturnedTrue = returned
            recorded.lastActionAtMs = recorded.nativeSubmittedAtMs
            homeNativeUsed = true
            homePending = recorded
            // 返回 false 时下一次评估重新取窗口/节点，再决定是否立即回退手势。
            if (!returned) scheduleEvaluate(0L)
            return returned
        }
        // 已有待复查动作：只允许一次手势（原生失败立即回退，或原生成功后复查仍为原稳定首页的补点）。
        if (preferGesture != true || pending.gestureSubmitted) return false
        if (pending.windowId != scan.windowId || signature != pending.targetSignature) return false
        if (!pending.nativeReturnedTrue) {
            // 原生明确失败：立即回退一次手势。
        } else {
            // 原生返回成功：必须约 500ms 后复查且仍为同一稳定首页，才可补点。
            val now = SystemClock.elapsedRealtime()
            if (now < pending.nativeSubmittedAtMs + AD_REVIEW_DELAY_MS) return false
            if (stablePageKey != "HOME:${scan.windowId}") return false
            if (stablePageSinceMs > pending.nativeSubmittedAtMs) {
                homeRetryBlockedTaskId = task.taskId
                homePending = null
                return false
            }
        }
        if (homeGestureUsed) return false
        val dispatched = dispatchGestureAt(safe, GesturePurpose.HOME, task.taskId, sessionId)
        val actionAt = SystemClock.elapsedRealtime()
        homeGestureUsed = true
        pending.gestureSubmitted = true
        pending.gestureSubmittedAtMs = actionAt
        pending.lastActionAtMs = actionAt
        pending.awaitingGestureToken = if (dispatched) gestureInFlightToken else 0L
        pending.gestureFinishedAtMs = if (dispatched) null else actionAt
        pending.gestureDispatchFailed = !dispatched
        return dispatched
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

    // ---- 广告跳过：全局与任务共享会话级状态、待复查与计数 ----

    /**
     * 当前可用的广告点击窗口终点（只读判断）。任务目标包用首次确认前台+15s 与任务总截止的较小值；
     * 其他真实应用的前台会话用进入前台+10s。返回 null 表示该包/路径当前不允许自动跳过广告。
     */
    private fun adWindowEndMs(packageName: String, now: Long): Long? {
        if (packageName != currentForegroundPkg) return null
        if (packageName.isBlank()) return null
        if (prefs.isWhitelisted(packageName)) return null
        val task = state.activeSnapshot()
        if (task != null && task.targetPackage == packageName && task.enteredTargetApp) {
            val firstForeground = task.firstForegroundAtMs ?: return null
            return firstForeground + WaterCodeTaskState.AD_SKIP_WINDOW_MS
        }
        if (!prefs.isAdSkipEnabled()) return null
        if (!baselineEstablished || sessionId <= 0L) return null
        if (sessionId == globalSuppressedSessionId) return null
        if (foregroundChangedAtMs <= 0L) return null
        if (isBypassActive(packageName, now)) return null
        return foregroundChangedAtMs + GLOBAL_SCAN_WINDOW_MS
    }

    private fun logAdSkip(message: String) {
        Log.i(TAG_AD_SKIP, message)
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
        // 自动用水码任务运行期间，全局开屏跳过主动让行。
        if (state.activeSnapshot() != null) return
        if (!baselineEstablished || sessionId <= 0L) return
        if (sessionId == globalSuppressedSessionId) return
        if (isDeviceLocked()) return
        if (isBypassActive(packageName, now)) return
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
        if (gestureInFlightPurpose == GesturePurpose.AD && gestureInFlightTaskId == null) {
            clearGestureInFlight()
        }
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
                if (state.activeSnapshot() != null) {
                    stopGlobalAdWindow("yield_to_task")
                    return
                }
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
        if (!initialized || !prefs.isAdSkipEnabled()) return
        // 自动用水码任务运行态：主动让行，不抢事件、不干扰状态机。
        if (state.activeSnapshot() != null) {
            stopGlobalAdWindow("yield_to_task")
            return
        }
        if (!globalWindowActive) return
        if (!baselineEstablished || sessionId <= 0L || sessionId == globalSuppressedSessionId) {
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
        if (isBypassActive(packageName, now)) {
            stopGlobalAdWindow("bypass")
            return
        }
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
            rootHandedOver = true
            val scan = buildServiceScan(root, packageName)
                ?: buildFallbackRootScan(root, packageName)
                ?: return
            serviceScan = scan
            val top = scan.topOperable ?: scan.windows.firstOrNull() ?: return
            val page = analyzePage(top, null, scan.regularImePresent)
            if (page.sensitive != null || page.inputActive) return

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
        val dispatched = dispatchGestureAt(safeBounds, GesturePurpose.AD, null, pending.sessionId)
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
        if (state.activeSnapshot() != null) {
            stopGlobalAdWindow("yield_to_task")
            return
        }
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
        try {
            val rootPackage = root.packageName?.toString()
            if (rootPackage != null && rootPackage != pending.packageName) {
                leftPackage = true
                if (isRealAppPackage(rootPackage)) switchForeground(rootPackage, now)
                return
            }
            rootHandedOver = true
            val scan = buildServiceScan(root, pending.packageName)
                ?: buildFallbackRootScan(root, pending.packageName)
                ?: return
            serviceScan = scan
            val top = scan.topOperable ?: scan.windows.firstOrNull() ?: return
            windowBoundsForFallback = Rect(top.windowBounds)
            val dm = resources.displayMetrics
            screenW = dm.widthPixels
            screenH = dm.heightPixels
            stillPresent = findMatchingPendingSkipNode(top, pending, screenW, screenH)
        } catch (_: Exception) {
            return
        } finally {
            val s = serviceScan
            if (s != null) {
                s.release()
            } else if (!rootHandedOver) {
                recycleNodeSafe(root)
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

    /** 广告观察统一入口：既处理首次提交，也处理复查、第二次提交、确认与计数。 */
    private fun processAdObservation(
        ctx: AdContext,
        top: WindowScan,
        page: PageScan,
        ad: AdAnalysis,
        now: Long,
    ) {
        if (!initialized) return
        if (ctx.packageName != currentForegroundPkg || ctx.packageName != top.pkg) return
        if (ctx.taskId != null) {
            if (state.activeTaskId() != ctx.taskId) return
        } else if (state.activeSnapshot() != null) {
            return
        }
        val existing = adPending
        val pending = if (existing != null &&
            existing.sessionId == sessionId &&
            existing.taskId == ctx.taskId &&
            existing.packageName == ctx.packageName
        ) {
            existing
        } else {
            null
        }
        if (existing != null && pending == null) {
            // 其他上下文/旧会话的待复查状态不在此触碰；有新动作时不允许并行。
            return
        }
        if (pending != null) {
            reviewPendingAd(pending, ctx, top, page, ad, now)
            return
        }
        if (adLocked || adCounted) return
        if (adClicksSubmitted >= MAX_AD_CLICKS_PER_SESSION) return
        if (!ad.strong) return
        // 强广告优先级高于首页/加载状态：只保留敏感页与实际输入拦截。
        if (page.sensitive != null || page.inputActive) return
        if (ctx.taskId == null && isDeviceLocked()) return
        val target = ad.target ?: return // 无合格控件或目标歧义：等待，不点击底层首页
        val windowEnd = adWindowEndMs(ctx.packageName, now) ?: return
        if (now >= windowEnd) return
        if (now >= ctx.taskDeadlineMs) return
        val gestureOnly = !target.native
        submitAdAction(
            ctx = ctx,
            scan = top,
            target = target,
            adSignature = ad.signature,
            gestureOnly = gestureOnly,
            now = now,
        )
    }

    /**
     * 复查一个已提交的广告动作。
     * 首次原生失败可立即补一次手势；首次成功或手势完成后约 500ms 才允许第二次手势；
     * 第二次之后只读复查；至少一次被接受且连续两次有效观察为正常业务内容才计数一次。
     */
    private fun reviewPendingAd(
        pending: AdPending,
        ctx: AdContext,
        top: WindowScan,
        page: PageScan,
        ad: AdAnalysis,
        now: Long,
    ) {
        val hardDeadline = minOf(pending.lastSubmitAtMs + AD_REVIEW_GRACE_MS, ctx.taskDeadlineMs)
        if (now >= hardDeadline) {
            adPending = null
            adLocked = true
            return
        }
        // 待复查手势仍在途：只等待回调/下一次评估。
        if (pending.awaitingGestureToken != 0L) {
            if (gestureInFlightToken == pending.awaitingGestureToken &&
                gestureInFlightPurpose == GesturePurpose.AD
            ) {
                return
            }
            pending.awaitingGestureToken = 0L
            if (pending.gestureFinishedAtMs == null) pending.gestureFinishedAtMs = now
        }
        val sameAdLayer = ad.strong && ad.signature == pending.adSignature && top.windowId == pending.windowId
        val sameTarget = sameAdLayer && ad.target != null && ad.target.signature == pending.targetSignature
        if (sameAdLayer && sameTarget) {
            pending.normalStreak = 0
            pending.lastNormalAtMs = 0L
            if (pending.submitCount != 1) return // 已提交两次：只读复查，不再点击
            val nativeFailed = pending.firstWasNative && !pending.nativeReturnedTrue
            val ready: Boolean = if (nativeFailed) {
                true // 原生明确失败后重新校验并立即回退手势
            } else if (pending.firstWasNative) {
                now >= pending.firstSubmitAtMs + AD_REVIEW_DELAY_MS
            } else {
                val finishedAt = pending.gestureFinishedAtMs ?: return
                now >= finishedAt + AD_REVIEW_DELAY_MS
            }
            if (!ready) return
            if (adClicksSubmitted >= MAX_AD_CLICKS_PER_SESSION) return
            val windowEnd = adWindowEndMs(ctx.packageName, now) ?: return
            if (now >= windowEnd) return // 广告点击窗口到期后禁止新点击
            if (now >= ctx.taskDeadlineMs) return
            if (page.sensitive != null || page.inputActive) return
            val target = ad.target ?: return
            // 目标仍为同一广告/同一跳过目标且无动作在途：以 preferGesture=true 补点。
            submitAdAction(
                ctx = ctx,
                scan = top,
                target = target,
                adSignature = ad.signature,
                gestureOnly = true,
                now = now,
            )
            return
        }
        if (sameAdLayer && !sameTarget) {
            // 同一广告层仍在但目标变化/不唯一：不得补点，继续在有效期限内只读观察。
            pending.normalStreak = 0
            pending.lastNormalAtMs = 0L
            return
        }
        if (ad.strong) {
            // 换成了另一广告/另一窗口：不追加点击，也不作为正常内容计数。
            pending.normalStreak = 0
            pending.lastNormalAtMs = 0L
            return
        }
        if (!isNormalBusinessContent(page, ad)) {
            pending.normalStreak = 0
            pending.lastNormalAtMs = 0L
            return
        }
        // 广告层与跳过控件消失，且出现可识别正常业务内容：需连续两次有效观察（至少间隔 200ms）。
        if (pending.normalStreak == 0) {
            pending.normalStreak = 1
            pending.lastNormalAtMs = now
            return
        }
        if (now - pending.lastNormalAtMs < AD_NORMAL_CONFIRM_GAP_MS) return
        val shouldCount = pending.accepted && !adCounted
        adPending = null
        adLocked = true
        if (shouldCount) {
            adCounted = true
            prefs.incrementSkipCount()
        }
    }

    /** 在每次实际调用 ACTION_CLICK/dispatchTap 前先占用一次会话额度；失败也消耗额度。 */
    private fun submitAdAction(
        ctx: AdContext,
        scan: WindowScan,
        target: SkipTarget,
        adSignature: String,
        gestureOnly: Boolean,
        now: Long,
    ) {
        if (now >= ctx.taskDeadlineMs) return
        if (ctx.taskId != null) {
            if (state.activeTaskId() != ctx.taskId) return
        } else if (state.activeSnapshot() != null) {
            return
        }
        if (ctx.packageName != currentForegroundPkg || ctx.packageName != scan.pkg) return
        if (sessionId <= 0L) return
        if (gestureInFlightToken != 0L) return
        if (adClicksSubmitted >= MAX_AD_CLICKS_PER_SESSION) return
        val windowEnd = adWindowEndMs(ctx.packageName, now) ?: return
        if (now >= windowEnd) return
        if (gestureOnly && target.native) {
            // 第二次提交要求 preferGesture；原生目标也以手势落点补点。
        } else if (!gestureOnly && !target.native) {
            return
        }
        val node = scan.nodes.getOrNull(target.index) ?: return
        if (node.pkg != ctx.packageName) return
        if (!node.visible || !node.enabled || node.editable || node.password) return
        val safe = safeTargetBounds(scan, target.index) ?: return
        if (!passesAdControlSize(node.bounds, scan.windowBounds)) return

        // 先占用额度并只更新必要状态；随后才真正派发动作。
        val isFirst = adPending == null
        adClicksSubmitted += 1
        var gestureDispatched = false
        var gestureToken = 0L
        val acceptedNow: Boolean
        if (gestureOnly) {
            gestureDispatched = dispatchGestureAt(safe, GesturePurpose.AD, ctx.taskId, sessionId)
            gestureToken = if (gestureDispatched) gestureInFlightToken else 0L
            acceptedNow = false // 手势仅在 onCompleted 回调后才视为被接受
        } else {
            acceptedNow = tryNodeClick(node.node)
        }
        if (isFirst) {
            val p = AdPending(
                sessionId = sessionId,
                packageName = ctx.packageName,
                taskId = ctx.taskId,
                windowId = scan.windowId,
                targetSignature = target.signature,
                adSignature = adSignature,
            )
            p.accepted = acceptedNow
            p.firstSubmitAtMs = now
            p.lastSubmitAtMs = now
            p.firstWasNative = !gestureOnly
            p.nativeReturnedTrue = !gestureOnly && acceptedNow
            p.lastSubmitWasGesture = gestureOnly
            p.awaitingGestureToken = gestureToken
            p.gestureFinishedAtMs = if (gestureOnly && !gestureDispatched) now else null
            adPending = p
        } else {
            val p = adPending ?: return
            p.submitCount += 1
            p.lastSubmitAtMs = now
            p.lastSubmitWasGesture = gestureOnly
            p.accepted = p.accepted || acceptedNow
            p.awaitingGestureToken = gestureToken
            p.gestureFinishedAtMs = if (gestureOnly && !gestureDispatched) now else null
            p.gestureCompleted = false
            p.normalStreak = 0
            p.lastNormalAtMs = 0L
        }
        if (!gestureOnly && !acceptedNow) scheduleEvaluate(0L)
    }

    // ---- 节点、窗口、遮挡与输入法 ----

    /**
     * 读取 rootInActiveWindow 与 windowContext.windows，按窗口层级从高到低、按窗口 ID 去重。
     * 只有当前前台应用同包、同显示屏、可见、TYPE_APPLICATION 且 root 非空的窗口才收集节点；
     * 其余窗口只保留几何参与遮挡判断（不读取其他包/系统窗口内容）。
     * 调用方交出 root 所有权：成功返回时 root 被并入某个 WindowScan 并随其释放；失败时由调用方释放。
     */
    private fun buildServiceScan(root: AccessibilityNodeInfo, activePackage: String): ServiceScan? {
        val rawList: List<AccessibilityWindowInfo>? = try {
            windows
        } catch (_: Exception) {
            null
        }
        if (rawList.isNullOrEmpty()) {
            recycleNodeSafe(root)
            return null
        }
        val rootWindowId = try {
            root.windowId
        } catch (_: Exception) {
            for (w in rawList) recycleWindowSafe(w)
            recycleNodeSafe(root)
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
            // AccessibilityWindowInfo 没有可见性属性：先排除无效边界，再用根节点判断可见性。
            // 临时获取的其他窗口 root 立即释放；调用方传入的活动窗口 root 仍由其管理。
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
            recycleNodeSafe(root)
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

            // 顶层可操作窗口 = 同显示屏可见非 IME 窗口中层级最高且唯一的那个；必须属于前台同包可扫描窗口。
            val visibleNonIme = geometry.filter {
                it.displayId == rootGeom.displayId && it.visible && !it.isInputMethod() &&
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

            // 输入法不再一票否决：先忽略空边界/离屏/与应用可见区域无交集的残留窗口，
            // 再按实际交集高度判断是否为常规键盘（> 应用可见高度的 1/10）。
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
            selected = try { node.isSelected } catch (_: Exception) { false },
            checked = try { node.isChecked } catch (_: Exception) { false },
            checkable = try { node.isCheckable } catch (_: Exception) { false },
            stateDescription = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                try { node.stateDescription?.toString().orEmpty() } catch (_: Exception) { "" }
            } else {
                ""
            },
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

    /** 目标节点当前安全可见区域：目标∩窗口边界，且不被更高层窗口/输入法/同窗后绘节点遮挡。 */
    private fun safeTargetBounds(scan: WindowScan, index: Int): Rect? {
        val node = scan.nodes.getOrNull(index) ?: return null
        if (!node.visible || !node.enabled || node.editable || node.password) return null
        if (node.pkg.isEmpty() || node.pkg != scan.pkg) return null
        val safe = Rect()
        if (!safe.setIntersect(node.bounds, scan.windowBounds)) return null
        if (safe.width() <= 0 || safe.height() <= 0) return null
        for (g in scan.allWindows) {
            if (g.id == scan.windowId) continue
            if (!g.visible || g.displayId != scan.displayId) continue
            if (g.bounds.width() <= 0 || g.bounds.height() <= 0) continue
            if (g.layer < scan.layer) continue
            if (g.layer == scan.layer) {
                // 同层其他可见窗口：前后关系不明，暂停点击。
                return null
            }
            if (g.isInputMethod()) {
                // 浮动键盘/分屏键盘：只要遮挡目标或其安全区域就禁止点击，不论高度。
                val inter = Rect()
                if (inter.setIntersect(g.bounds, safe) && inter.width() > 0 && inter.height() > 0) return null
            } else {
                // 更高层存在非输入法窗口（模态/系统/其他包）：不得穿透。
                return null
            }
        }
        // 同一窗口内的弹层：按树的后序绘制近似，任一后绘可见节点覆盖目标安全区域即视为遮挡。
        for (j in index + 1 until scan.nodes.size) {
            val later = scan.nodes[j]
            if (!later.visible || later.bounds.width() <= 0 || later.bounds.height() <= 0) continue
            if (later.pkg != node.pkg) continue
            if (isDescendantOf(scan, j, index)) continue
            val inter = Rect()
            if (inter.setIntersect(later.bounds, safe) && inter.width() > 0 && inter.height() > 0) return null
        }
        return safe
    }

    private fun isDescendantOf(scan: WindowScan, childIndex: Int, ancestorIndex: Int): Boolean {
        var current = scan.nodes.getOrNull(childIndex)?.parentIndex ?: return false
        var guard = 0
        while (current >= 0 && guard < 64) {
            if (current == ancestorIndex) return true
            current = scan.nodes.getOrNull(current)?.parentIndex ?: return false
            guard++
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

    /** 业务入口/快捷卡片的合理范围：排除整页容器与含大量区域的大卡片。 */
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

    // ---- 点击与手势 ----

    private fun tryNodeClick(node: AccessibilityNodeInfo): Boolean {
        return try {
            node.performAction(AccessibilityNodeInfo.ACTION_CLICK)
        } catch (_: Exception) {
            false
        }
    }

    /**
     * 在当前安全可见区域中心派发手势。返回 true 仅表示系统已接受派发；
     * 完成/取消由带 token 的回调异步回报，过期 token 一律忽略。
     */
    private fun dispatchGestureAt(
        safeBounds: Rect,
        purpose: GesturePurpose,
        taskId: String?,
        forSession: Long,
    ): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.N) return false
        if (!initialized || gestureInFlightToken != 0L) return false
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
            gestureInFlightTaskId = taskId
            gestureInFlightPurpose = purpose
            gestureInFlightSinceMs = SystemClock.elapsedRealtime()
        }
        return dispatched
    }

    private fun onGestureResult(token: Long, completed: Boolean) {
        if (token == 0L || token != gestureInFlightToken) return
        val now = SystemClock.elapsedRealtime()
        val purpose = gestureInFlightPurpose
        val session = gestureInFlightSession
        val taskId = gestureInFlightTaskId
        clearGestureInFlight()
        if (!initialized) return
        // 会话/任务已变化：旧回调不得触发新点击、计数或覆盖新任务结果。
        if (session != sessionId) return
        if (taskId != null && state.activeTaskId() != taskId) return
        when (purpose) {
            GesturePurpose.AD -> {
                if (taskId == null) {
                    onGlobalAdGestureResult(token, session, completed, now)
                } else {
                    val p = adPending
                    if (p != null && p.sessionId == session && p.taskId == taskId &&
                        p.awaitingGestureToken == token && p.lastSubmitWasGesture
                    ) {
                        p.awaitingGestureToken = 0L
                        p.gestureFinishedAtMs = now
                        p.gestureCompleted = completed
                        if (completed) p.accepted = true
                    }
                    scheduleEvaluate(0L)
                }
            }
            GesturePurpose.HOME -> {
                val p = homePending
                if (p != null && p.sessionId == session && p.taskId == taskId &&
                    p.awaitingGestureToken == token
                ) {
                    p.awaitingGestureToken = 0L
                    p.gestureFinishedAtMs = now
                    p.gestureCompleted = completed
                }
                scheduleEvaluate(0L)
            }
            GesturePurpose.WATER -> scheduleEvaluate(0L)
            null -> {}
        }
    }

    private fun clearGestureInFlight() {
        gestureInFlightToken = 0L
        gestureInFlightSession = -1L
        gestureInFlightTaskId = null
        gestureInFlightPurpose = null
        gestureInFlightSinceMs = 0L
    }

    private fun invalidateGesture() {
        clearGestureInFlight()
    }

    // ---- 页面识别 ----

    private fun analyzePage(
        scan: WindowScan,
        task: WaterCodeTaskState.TaskSnapshot?,
        regularImePresent: Boolean,
    ): PageScan {
        val visibleNodes = scan.nodes.filter { it.visible }
        val effectivePkg = scan.pkg

        val hasContent = visibleNodes.any {
            it.text.isNotEmpty() || it.description.isNotEmpty() || it.clickable
        }
        var hasBusinessContent = false
        var inputActive = false
        var hasEditableField = false
        for (n in visibleNodes) {
            if ((n.editable || n.className.contains("EditText", ignoreCase = true)) && n.focused) {
                inputActive = true
            }
            if (n.editable || n.className.contains("EditText", ignoreCase = true)) hasEditableField = true
            if (n.enabled) {
                for (raw in listOf(n.text, n.description)) {
                    if (raw.isEmpty()) continue
                    val label = normalizeLabel(raw).lowercase(Locale.ROOT)
                    if (label.isEmpty()) continue
                    if (label in LOADING_TEXTS || label in TUTORIAL_TEXTS || label in MEDIA_TEXTS) continue
                    if (SKIP_TEXT_REGEX.matches(label) || COUNTDOWN_ONLY_REGEX.matches(label)) continue
                    if (looksLikeAdLabel(label)) continue
                    hasBusinessContent = true
                }
            }
        }
        // 常规键盘（交集高度 > 应用可见高度 1/10）与真实输入控件同时存在：视为实际输入状态并暂停动作。
        if (regularImePresent && hasEditableField) inputActive = true
        val loading = visibleNodes.any { n ->
            n.className.contains("ProgressBar") ||
                normalizeLabel(n.text).lowercase(Locale.ROOT) in LOADING_TEXTS ||
                normalizeLabel(n.description).lowercase(Locale.ROOT) in LOADING_TEXTS
        }
        val tutorial = visibleNodes.any { n ->
            normalizeLabel(n.text).lowercase(Locale.ROOT) in TUTORIAL_TEXTS ||
                normalizeLabel(n.description).lowercase(Locale.ROOT) in TUTORIAL_TEXTS
        }
        val media = visibleNodes.any { n ->
            n.className == "android.widget.SeekBar" ||
                n.className.contains("MediaController") ||
                normalizeLabel(n.text).lowercase(Locale.ROOT) in MEDIA_TEXTS ||
                normalizeLabel(n.description).lowercase(Locale.ROOT) in MEDIA_TEXTS ||
                n.viewId.contains("media_session", ignoreCase = true) ||
                n.viewId.contains("mediacontroller", ignoreCase = true)
        }

        // 先独立收集首页结构证据，再计算最终敏感状态，避免“先通过敏感检查才能识别首页”的循环依赖。
        val homeInfo = analyzeHomeStructure(scan)
        val whitelistActive = task != null &&
            task.enteredTargetApp &&
            task.step.ordinal < WaterCodeTaskState.Step.WATER_CONTROL.ordinal &&
            task.targetPackage == CampusAssistPrefs.TARGET_PACKAGE &&
            task.targetPackage == effectivePkg &&
            homeInfo.structureRecognized
        val sensitive = detectSensitivePage(scan, whitelistActive)

        val waterCodeLabels = ArrayList<Int>()
        val acquireLabels = ArrayList<Int>()
        var waterTitleSeen = false
        var codeTitleSeen = false
        var verifiedCodeControlSeen = false

        for (index in scan.nodes.indices) {
            val n = scan.nodes[index]
            if (!n.visible || !n.enabled || n.editable || n.password) continue
            val labels = listOf(n.text, n.description)
                .map(::normalizeLabel)
                .filter { it.isNotEmpty() }
                .distinct()
            for (label in labels) {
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
        }

        // 小程序/WebView 的文字节点可能没有原生 isClickable 容器：直接以文字节点本身作为手势落点。
        val waterTargets = waterCodeLabels
            .filter { isDirectTapCandidate(scan, it, effectivePkg) }
            .distinct()
        val acquireTargets = acquireLabels
            .filter { isDirectTapCandidate(scan, it, effectivePkg) }
            .distinct()

        val existingCodeVisible = markersVisible(scan, CampusAssistRuleSet.EXISTING_CODE_MARKERS)
        val acquireSuccessVisible = markersVisible(scan, CampusAssistRuleSet.ACQUIRED_SUCCESS_MARKERS)

        val waterSeen = waterTitleSeen && waterCodeLabels.isNotEmpty()
        val codeSeen = codeTitleSeen && (
            acquireLabels.isNotEmpty() || existingCodeVisible || verifiedCodeControlSeen
            )

        val candidate = homeInfo.candidates.singleOrNull()
        return PageScan(
            sensitive = sensitive,
            loading = loading,
            hasContent = hasContent,
            hasBusinessContent = hasBusinessContent,
            tutorial = tutorial,
            media = media,
            inputActive = inputActive,
            homeSeen = homeInfo.structureRecognized,
            homeStructureRecognized = homeInfo.structureRecognized,
            waterSeen = waterSeen,
            codeSeen = codeSeen,
            codeTitleSeen = codeTitleSeen,
            homeTargetIndex = candidate?.index,
            homeTargetNative = candidate?.native ?: false,
            homeTargetCount = homeInfo.candidates.size,
            waterCodeTargetIndex = waterTargets.singleOrNull(),
            waterTargetCount = waterTargets.size,
            acquireTargetIndex = acquireTargets.singleOrNull(),
            acquireTargetCount = acquireTargets.size,
            existingCodeVisible = existingCodeVisible,
            acquireSuccessVisible = acquireSuccessVisible,
        )
    }

    private fun analyzeHomeStructure(scan: WindowScan): HomeInfo {
        val entries = ArrayList<Int>()
        val serviceLabels = HashSet<String>()
        val navLabels = HashSet<String>()
        var navHomeSelectedInBottom = false
        for (index in scan.nodes.indices) {
            val n = scan.nodes[index]
            if (!n.visible || !n.enabled || n.editable || n.password) continue
            val labels = listOf(n.text, n.description)
                .map(::normalizeLabel)
                .filter { it.isNotEmpty() }
                .distinct()
            for (label in labels) {
                if (label == HOME_STEP_TITLE) {
                    if (entries.lastOrNull() != index) entries.add(index)
                }
                if (label in HOME_SERVICE_ENTRY_TEXTS) serviceLabels.add(label)
                if (label in HOME_NAV_TEXTS && isInBottomNavigation(scan, index)) {
                    navLabels.add(label)
                    if (label == "首页" && isNodeSelected(scan, index)) navHomeSelectedInBottom = true
                }
            }
        }
        val otherNavCount = navLabels.count { it == "校园卡" || it == "消息" || it == "我的" }
        val groupA = navHomeSelectedInBottom && serviceLabels.isNotEmpty()
        val groupB = navLabels.contains("首页") && otherNavCount >= 2 && serviceLabels.size >= 2
        val recognized = entries.isNotEmpty() && (groupA || groupB)
        val candidates = entries.mapNotNull { homeCandidateFor(scan, it) }.distinctBy { it.index }
        return HomeInfo(entries, candidates, recognized)
    }

    private fun homeCandidateFor(scan: WindowScan, index: Int): HomeCandidate? {
        val start = scan.nodes.getOrNull(index) ?: return null
        val pkg = scan.pkg
        if (start.pkg != pkg || !start.visible || !start.enabled || start.editable || start.password) return null
        val nativeIndex = resolveClickableTargetIndex(scan, index, pkg)
        if (nativeIndex != null) {
            val resolved = scan.nodes.getOrNull(nativeIndex) ?: return null
            if (resolved.pkg == pkg && resolved.visible && resolved.enabled &&
                !resolved.editable && !resolved.password &&
                isReasonableEntryBounds(resolved.bounds, scan.windowBounds) &&
                safeTargetBounds(scan, nativeIndex) != null
            ) {
                return HomeCandidate(nativeIndex, true)
            }
        }
        if (isReasonableEntryBounds(start.bounds, scan.windowBounds) &&
            isDirectTapCandidate(scan, index, pkg)
        ) {
            return HomeCandidate(index, false)
        }
        return null
    }

    private fun isInBottomNavigation(scan: WindowScan, index: Int): Boolean {
        val n = scan.nodes.getOrNull(index) ?: return false
        val w = scan.windowBounds
        if (w.height() <= 0) return false
        val relativeY = n.bounds.centerY() - w.top
        return relativeY * 100L >= w.height().toLong() * 72L
    }

    private fun isNodeSelected(scan: WindowScan, index: Int): Boolean {
        var current = index
        var hops = 0
        while (current in scan.nodes.indices && hops <= 3) {
            val n = scan.nodes[current]
            val state = normalizeLabel(n.stateDescription).lowercase(Locale.ROOT)
            if (n.selected || n.checked || (n.checkable && n.checked) ||
                state.contains("选中") || state.contains("selected") || state.contains("checked")
            ) {
                return true
            }
            current = n.parentIndex
            hops++
        }
        return false
    }

    /** 文字节点本身可见、归属目标包且当前安全区域中心可点击即可作为手势落点。 */
    private fun isDirectTapCandidate(scan: WindowScan, index: Int, expectedPackage: String): Boolean {
        val n = scan.nodes.getOrNull(index) ?: return false
        if (n.pkg != expectedPackage) return false
        return safeTargetBounds(scan, index) != null
    }

    // ---- 敏感页检测与易校园首页白名单 ----

    private fun detectSensitivePage(scan: WindowScan, whitelistActive: Boolean): SensitiveKind? {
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
                val ignorableShortcut = whitelistActive &&
                    isHomeShortcutIgnorableLabel(label) &&
                    isQualifiedHomeShortcut(scan, index)
                // 支付/收银台强信号：任何情况下都不属于可忽略的首页快捷入口。
                if (isStrongPaymentLabel(label)) payment = true
                // 充值/提现/支付确认等实际操作。
                if (!ignorableShortcut && isPaymentConfirmLabel(label)) payment = true
                // 付款码等页面标题/展示提示：只有确认首页内符合条件且完全等于“付款码”的快捷标签可豁免。
                if (label in WEAK_PAYMENT_TITLES || label.contains("付款码")) {
                    val ignorableWeak = ignorableShortcut && label == "付款码"
                    if (!ignorableWeak) payment = true
                }
                // 登录/密码/验证码/免密登录等。
                if (!ignorableShortcut && isLoginSensitiveLabel(label)) login = true
                // 授权/身份验证：沿用“仅非可点击标题/说明”规则，避免把首页服务入口误判为页面。
                if (!ignorableShortcut && !authorization) {
                    val actionable = resolveClickableTargetIndex(scan, index, scan.pkg) != null
                    if (!actionable && isAuthorizationLabel(label)) authorization = true
                }
            }
            // 真实输入框绝不豁免：密码框或带凭证语义的输入控件直接按敏感页拦截。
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

    private fun isHomeShortcutIgnorableLabel(label: String): Boolean {
        return label in HOME_SHORTCUT_IGNORABLE_TEXTS || label in LOGIN_EXACT_TEXTS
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

    /**
     * 仅对已确认首页中的快捷卡片/服务宫格入口返回 true：
     * 自身可点击，或存在小面积可点击祖先，或小容器内存在可点击的同级图标（图标与文字分离）。
     * 任何模态对话框/弹层容器内的文字都不视为首页快捷入口。
     */
    private fun isQualifiedHomeShortcut(scan: WindowScan, index: Int): Boolean {
        val n = scan.nodes.getOrNull(index) ?: return false
        if (!n.visible || n.editable || n.password) return false
        if (n.bounds.width() <= 0 || n.bounds.height() <= 0) return false
        if (isInsideModalContainer(scan, index)) return false
        val window = scan.windowBounds
        if (n.clickable && isReasonableEntryBounds(n.bounds, window)) return true
        var current = n.parentIndex
        var hops = 0
        while (current in scan.nodes.indices && hops <= 3) {
            val parent = scan.nodes[current]
            if (parent.visible && parent.enabled && parent.clickable &&
                isReasonableEntryBounds(parent.bounds, window)
            ) {
                return true
            }
            if (hops <= 1 && parent.visible && isSmallShortcutCardBounds(parent.bounds, window)) {
                val clickableInSubtree = scan.clickableCounts.getOrNull(current) ?: 0
                // 小卡片内只有一个/两个点击控件（如可点击图标＋不可点击文字）时仍属于快捷入口。
                if (clickableInSubtree in 1..2) return true
            }
            current = parent.parentIndex
            hops++
        }
        return false
    }

    /** 图标与文字分离时的宫格小卡片边界：排除标题栏、整行和大弹层容器。 */
    private fun isSmallShortcutCardBounds(bounds: Rect, windowBounds: Rect): Boolean {
        if (!isReasonableEntryBounds(bounds, windowBounds)) return false
        val wArea = windowBounds.width().toLong() * windowBounds.height().toLong()
        val area = bounds.width().toLong() * bounds.height().toLong()
        if (wArea <= 0L) return false
        if (area * 100L >= wArea * 20L) return false
        if (bounds.height().toLong() * 100L >= windowBounds.height().toLong() * 20L) return false
        if (bounds.width().toLong() * 100L >= windowBounds.width().toLong() * 70L) return false
        return true
    }

    private fun isInsideModalContainer(scan: WindowScan, index: Int): Boolean {
        var current = index
        var hops = 0
        while (current in scan.nodes.indices && hops <= 6) {
            val n = scan.nodes[current]
            val id = n.viewId.lowercase(Locale.ROOT)
            val cls = n.className.lowercase(Locale.ROOT)
            if (cls.contains("dialog") || cls.contains("popup") || cls.contains("dropdown") ||
                cls.contains("modal")
            ) {
                return true
            }
            if (id.contains("dialog") || id.contains("popup") || id.contains("modal") ||
                id.contains("overlay") || id.contains("alert") || id.contains("sheet")
            ) {
                return true
            }
            current = n.parentIndex
            hops++
        }
        return false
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

    // ---- 广告证据与跳过控件 ----

    private fun resourceTokens(resource: String): List<String> =
        resource.lowercase(Locale.ROOT).split(RESOURCE_SPLIT_REGEX).filter { it.isNotEmpty() }

    /**
     * 资源名按边界/明确组合匹配：splash 与 skip 同时出现、ad/skip 相邻等为强跳过资源；
     * skip_btn 等通用控件名仅为弱线索；其余仅包含 skip 的名称不再放行。
     */
    private fun classifySkipResource(resource: String): SkipResourceKind {
        if (resource.isEmpty()) return SkipResourceKind.NONE
        val lower = resource.lowercase(Locale.ROOT)
        if (lower in WEAK_SKIP_RESOURCE_NAMES) return SkipResourceKind.WEAK
        if (lower in CampusAssistRuleSet.VERIFIED_SKIP_RESOURCE_NAMES) return SkipResourceKind.STRONG
        val tokens = resourceTokens(lower)
        val hasSplash = tokens.contains("splash")
        val hasSkip = tokens.contains("skip")
        if (hasSplash && hasSkip) return SkipResourceKind.STRONG
        for (i in 0 until tokens.size - 1) {
            val a = tokens[i]
            val b = tokens[i + 1]
            if ((a == "ad" || a == "ads") && b == "skip") return SkipResourceKind.STRONG
            if (a == "skip" && (b == "ad" || b == "ads")) return SkipResourceKind.STRONG
        }
        return SkipResourceKind.NONE
    }

    /** 广告上下文容器名：含 splash，或 ad 与容器词组合；跳过控件资源名不算容器。 */
    private fun isAdContainerName(resource: String): Boolean {
        if (resource.isEmpty()) return false
        if (classifySkipResource(resource) != SkipResourceKind.NONE) return false
        val lower = resource.lowercase(Locale.ROOT)
        val tokens = resourceTokens(lower)
        if (tokens.contains("splash")) return true
        val hasAdToken = tokens.any { it == "ad" || it == "ads" || it == "advert" || it == "advertise" }
        val hasContainerToken = tokens.any { it in AD_CONTAINER_TOKENS }
        return hasAdToken && hasContainerToken
    }

    private fun isAdDedicatedResourceName(resource: String): Boolean {
        if (resource.isEmpty()) return false
        if (classifySkipResource(resource) == SkipResourceKind.STRONG) return true
        if (isAdContainerName(resource)) return true
        val lower = resource.lowercase(Locale.ROOT)
        if (lower.startsWith("advert_") || lower.startsWith("ads_") || lower.startsWith("ad_")) return true
        return resourceTokens(lower).any { it in AD_DEDICATED_TOKENS }
    }

    private fun looksLikeAdLabel(label: String): Boolean {
        if (label.isEmpty()) return false
        if (label.contains("跳过") || label.contains("关闭")) return false
        if (label == "广告" || label == "广告位" || label == "广告中") return true
        return label.contains("广告") && label.length <= 8
    }

    private fun isCountdownSkipLabel(label: String): Boolean =
        SKIP_TEXT_REGEX.matches(label) && label.any { it.isDigit() }

    private fun passesLimitAdResourceContext(lowerLabel: String): Boolean = lowerLabel.length <= 16

    private fun matchesSkipText(node: UiNode): Boolean {
        for (raw in listOf(node.text, node.description)) {
            if (raw.isEmpty()) continue
            val label = normalizeLabel(raw).lowercase(Locale.ROOT)
            if (!passesLimitAdResourceContext(label)) continue
            if (SKIP_TEXT_REGEX.matches(label)) return true
        }
        return false
    }

    private fun isVisibleAdControlNode(node: UiNode, expectedPackage: String): Boolean {
        if (!node.visible || !node.enabled || node.editable || node.password) return false
        if (node.pkg != expectedPackage) return false
        if (node.bounds.width() <= 0 || node.bounds.height() <= 0) return false
        return true
    }

    /**
     * 强广告证据：需同时具备至少两类相互印证的信号——
     * A 覆盖主要内容的 splash/广告容器；B 广告标识或广告专用资源名；C 合格尺寸的倒计时跳过控件。
     * 普通 skip_btn/skip_view 等弱线索不计入信号；单个容器 ID 或背景首页都不足以确认广告。
     */
    private fun analyzeAd(scan: WindowScan, expectedPackage: String): AdAnalysis {
        var coveringContainer = false
        var adMark = false
        var countdownSkip = false
        val signatureParts = ArrayList<String>()
        val window = scan.windowBounds
        for (index in scan.nodes.indices) {
            val n = scan.nodes[index]
            if (!isVisibleAdControlNode(n, expectedPackage)) continue
            val resource = resourceNamePart(n.viewId)
            val containerName = isAdContainerName(resource)
            val visibleIntersection = Rect()
            val hasIntersection = visibleIntersection.setIntersect(n.bounds, window)
            val coversWidth = visibleIntersection.width().toLong() * 100L >= window.width().toLong() * 50L
            val coversHeight = visibleIntersection.height().toLong() * 100L >= window.height().toLong() * 50L
            val isCoveringAdContainer = containerName && hasIntersection && coversWidth && coversHeight
            if (isCoveringAdContainer) {
                coveringContainer = true
                if (resource.isNotEmpty()) signatureParts.add("container:$resource")
            } else if (isAdDedicatedResourceName(resource)) {
                adMark = true
                if (resource.isNotEmpty()) signatureParts.add("res:$resource")
            }
            for (raw in listOf(n.text, n.description)) {
                if (raw.isEmpty()) continue
                val label = normalizeLabel(raw).lowercase(Locale.ROOT)
                if (label.isEmpty()) continue
                if (looksLikeAdLabel(label) || label.contains("关闭广告") || label.contains("跳过广告")) {
                    adMark = true
                    signatureParts.add("label:" + DIGIT_RUN_REGEX.replace(label, "#"))
                }
                if (isCountdownSkipLabel(label) &&
                    isAdControlCandidate(scan, index, expectedPackage)
                ) {
                    countdownSkip = true
                    signatureParts.add("countdown:" + DIGIT_RUN_REGEX.replace(label, "#"))
                }
            }
        }
        val signals = (if (coveringContainer) 1 else 0) + (if (adMark) 1 else 0) + (if (countdownSkip) 1 else 0)
        val strong = signals >= 2
        if (!strong) return AdAnalysis(false, null, "")
        val signature = signatureParts.distinct().sorted().joinToString("|")
        val target = qualifySkipTarget(scan, expectedPackage)
        return AdAnalysis(true, target, signature)
    }

    /** 合格的跳过控件节点：可见启用、非输入、窗口内、符合尺寸限制、当前安全可见（无遮挡）。 */
    private fun isAdControlCandidate(scan: WindowScan, index: Int, expectedPackage: String): Boolean {
        val n = scan.nodes.getOrNull(index) ?: return false
        if (!isVisibleAdControlNode(n, expectedPackage)) return false
        if (!isBoundsInside(n.bounds, scan.windowBounds)) return false
        if (!passesAdControlSize(n.bounds, scan.windowBounds)) return false
        return safeTargetBounds(scan, index) != null
    }

    /**
     * 在强广告证据成立后选出唯一合格跳过控件。
     * 优先原生可点击祖先（其自身也须通过尺寸/安全/用途检查）；没有时才允许文字节点本身作为手势落点。
     * 多个无法合并为同一目标的可操作节点视为歧义，返回 null，不点击。
     */
    private fun qualifySkipTarget(scan: WindowScan, expectedPackage: String): SkipTarget? {
        val candidates = LinkedHashMap<Int, SkipTarget>()
        for (index in scan.nodes.indices) {
            val n = scan.nodes[index]
            if (!isVisibleAdControlNode(n, expectedPackage)) continue
            if (!isBoundsInside(n.bounds, scan.windowBounds)) continue
            val resource = resourceNamePart(n.viewId)
            val resKind = classifySkipResource(resource)
            val textMatch = matchesSkipText(n)
            if (resKind == SkipResourceKind.NONE && !textMatch) continue
            if (!passesAdControlSize(n.bounds, scan.windowBounds)) continue
            if (safeTargetBounds(scan, index) == null) continue

            val nativeIndex = resolveClickableTargetIndex(scan, index, expectedPackage)
            var chosen: SkipTarget? = null
            if (nativeIndex != null) {
                val resolved = scan.nodes.getOrNull(nativeIndex)
                if (resolved != null && isVisibleAdControlNode(resolved, expectedPackage) &&
                    safeTargetBounds(scan, nativeIndex) != null &&
                    isBoundsInside(resolved.bounds, scan.windowBounds) &&
                    passesAdControlSize(resolved.bounds, scan.windowBounds)
                ) {
                    chosen = SkipTarget(nativeIndex, true, skipSignature(resolved))
                }
            }
            if (chosen == null && isDirectTapCandidate(scan, index, expectedPackage)) {
                chosen = SkipTarget(index, false, skipSignature(n))
            }
            if (chosen != null) candidates[chosen.index] = chosen
        }
        if (candidates.size != 1) return null
        return candidates.values.first()
    }

    private fun skipSignature(node: UiNode): String {
        val resource = resourceNamePart(node.viewId)
        val maskedText = DIGIT_RUN_REGEX.replace(normalizeLabel(node.text).lowercase(Locale.ROOT), "#")
        val maskedDesc = DIGIT_RUN_REGEX.replace(normalizeLabel(node.description).lowercase(Locale.ROOT), "#")
        return "$resource|${node.className}|$maskedText|$maskedDesc"
    }

    private fun isNormalBusinessContent(page: PageScan, ad: AdAnalysis): Boolean {
        if (ad.strong) return false
        if (page.sensitive != null || page.loading || page.tutorial || page.media || page.inputActive) return false
        if (!page.hasContent || !page.hasBusinessContent) return false
        return true
    }

    // ---- 可点击目标与几何工具 ----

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
        if (!isReasonableEntryBounds(n.bounds, scan.windowBounds)) return false
        // 起始节点本身不可点击；到达的父节点若子树里还有其他可点击节点，则属于含多个操作的区域。
        val clickableDescendants = scan.clickableCounts.getOrNull(index)?.minus(1) ?: return false
        return clickableDescendants <= 0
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

@Suppress("DEPRECATION")
private fun recycleWindowSafe(window: AccessibilityWindowInfo) {
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) return
    try {
        window.recycle()
    } catch (_: Exception) {
        // 窗口已失效或已被回收，忽略。
    }
}

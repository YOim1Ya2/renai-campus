package io.github.yoim1ya2.renaicampus.assist

import java.util.EnumMap
import java.util.UUID

/**
 * 用水码单次任务的纯状态机。
 *
 * 这里不持有 Android 的 View、节点或定时器：时间统一由 [clock] 提供（运行时传入
 * SystemClock.elapsedRealtime），定时器由无障碍服务负责。所有状态转换必须由主线程串行调用；
 * 每个带 taskId 的方法都会核对任务身份，过期任务的回调无法推进、取消或计数新任务。
 */
class WaterCodeTaskState(private val clock: () -> Long) {

    companion object {
        const val DEFAULT_TIMEOUT_MS = 28_000L
        const val MIN_ACTION_INTERVAL_MS = 650L
        const val RETRY_WAIT_MS = 2_000L
        const val AD_SKIP_WINDOW_MS = 15_000L

        /** 允许通过状态通道返回的固定原因码；其余动态文本一律映射为 UNKNOWN。 */
        private val ALLOWED_REASONS: Set<String> = setOf(
            "timeout",
            "cancelled",
            "user_cancelled",
            "service_disconnected",
            "service_connected_without_resume",
            "keyguard",
            "left_before_target",
            "left_target_app",
            "system_sensitive_page",
            "sensitive_page",
            "home_entry_missing",
            "water_code_entry_missing",
            "acquire_button_missing",
            "acquire_unconfirmed",
            "page_reached",
            "acquired",
            "already_available",
        )

        fun sanitizeReason(reason: String): String =
            if (reason in ALLOWED_REASONS) reason else "UNKNOWN"
    }

    enum class Step(val apiName: String) {
        NONE("NONE"),
        LAUNCHED("LAUNCHED"),
        WATER_CONTROL("WATER_CONTROL"),
        CODE_PAGE("CODE_PAGE"),
        ACQUIRED("ACQUIRED"),
    }

    enum class Action {
        /** 易校园本次任务专用的开屏广告关闭。 */
        CLOSE_AD,
        /** 从首页点击“统一水控”。 */
        OPEN_WATER_CONTROL,
        /** 从生活用水页点击“用水码”。 */
        ENTER_WATER_CODE,
        /** 在取码页点击“点击获取”。 */
        ACQUIRE_CODE,
    }

    enum class Status(val apiName: String) {
        RUNNING("running"),
        SUCCESS("success"),
        CANCELLED("cancelled"),
        TIMEOUT("timeout"),
        SERVICE_DISCONNECTED("service_disconnected"),
        LOGIN_REQUIRED("login_required"),
        MANUAL_REQUIRED("manual_required"),
        TARGET_NOT_FOUND("target_not_found"),
        ACQUIRE_UNCONFIRMED("acquire_unconfirmed"),
    }

    enum class Outcome(val apiName: String) {
        PAGE_REACHED("page_reached"),
        ACQUIRED("acquired"),
        ALREADY_AVAILABLE("already_available"),
    }

    enum class Submission {
        SUBMITTED,
        STALE,
        EXPIRED,
        BUSY,
        THROTTLED,
        LIMIT_REACHED,
        NOT_ALLOWED,
    }

    /** 只读快照；其中的 attempts 是副本，外部修改不会影响状态机。 */
    data class TaskSnapshot(
        val taskId: String,
        val targetPackage: String,
        val armedAtMs: Long,
        val deadlineAtMs: Long,
        val enteredTargetApp: Boolean,
        /** 任务开始后首次确认目标应用位于前台的时间；用于 15 秒广告窗口起算。 */
        val firstForegroundAtMs: Long?,
        val autoTapAcquire: Boolean,
        val step: Step,
        val pendingAction: Action?,
        val pendingSinceMs: Long?,
        val lastActionMs: Long?,
        val attempts: Map<Action, Int>,
        val acquireSubmitted: Boolean,
    )

    /** 最近一次任务的脱敏结果；toMap 只返回固定枚举原因码。 */
    data class TaskResult(
        val taskId: String,
        val status: Status,
        val step: Step,
        val outcome: Outcome?,
        val reason: String,
    ) {
        fun toMap(): Map<String, Any> {
            val map = linkedMapOf<String, Any>(
                "taskId" to taskId,
                "status" to status.apiName,
                "step" to step.apiName,
                "reason" to sanitizeReason(reason),
            )
            if (status == Status.SUCCESS && outcome != null) {
                map["outcome"] = outcome.apiName
            }
            return map
        }
    }

    private class ActiveTask(
        val taskId: String,
        val targetPackage: String,
        val armedAtMs: Long,
        val deadlineAtMs: Long,
        val autoTapAcquire: Boolean,
    ) {
        var enteredTargetApp: Boolean = false
        var firstForegroundAtMs: Long? = null
        var step: Step = Step.NONE
        var pendingAction: Action? = null
        var pendingSinceMs: Long? = null
        var previousActionMs: Long? = null
        var lastActionMs: Long? = null
        var acquireSubmitted: Boolean = false
        val attempts = EnumMap<Action, Int>(Action::class.java)

        fun snapshot(): TaskSnapshot = TaskSnapshot(
            taskId = taskId,
            targetPackage = targetPackage,
            armedAtMs = armedAtMs,
            deadlineAtMs = deadlineAtMs,
            enteredTargetApp = enteredTargetApp,
            firstForegroundAtMs = firstForegroundAtMs,
            autoTapAcquire = autoTapAcquire,
            step = step,
            pendingAction = pendingAction,
            pendingSinceMs = pendingSinceMs,
            lastActionMs = lastActionMs,
            attempts = attempts.toMap(),
            acquireSubmitted = acquireSubmitted,
        )
    }

    private var activeTask: ActiveTask? = null
    private var lastResult: TaskResult? = null

    /**
     * 开始新任务。旧任务及其结果立即失效（旧 taskId 之后只能查到 unknown_task）；
     * 总时限从此刻起算，重试不会延长。
     */
    fun arm(
        targetPackage: String,
        autoTapAcquire: Boolean,
        timeoutMs: Long = DEFAULT_TIMEOUT_MS,
        taskId: String = UUID.randomUUID().toString(),
    ): TaskSnapshot {
        val startedAt = clock()
        val deadline = startedAt + if (timeoutMs > 0L) timeoutMs else DEFAULT_TIMEOUT_MS
        val task = ActiveTask(
            taskId = taskId,
            targetPackage = targetPackage,
            armedAtMs = startedAt,
            deadlineAtMs = deadline,
            autoTapAcquire = autoTapAcquire,
        )
        activeTask = task
        lastResult = null
        return task.snapshot()
    }

    fun isActive(): Boolean = activeTask != null

    fun activeTaskId(): String? = activeTask?.taskId

    fun activeSnapshot(): TaskSnapshot? = activeTask?.snapshot()

    fun latestResult(): TaskResult? = lastResult

    /** 取消当前活动任务并记录原因；仅当确实是该 taskId 的未过期活动任务时返回结果。 */
    fun disarm(reason: String = "cancelled"): TaskResult? {
        expireIfDue()?.let { return it }
        val task = activeTask ?: return null
        return finalize(task, Status.CANCELLED, reason)
    }

    /** 清除任务与最近结果；用于新的启动请求（不论新请求最终是否成功）。 */
    fun reset() {
        activeTask = null
        lastResult = null
    }

    /** 撤销某次尚未提交的动作；不保留旧结果之外的信息。 */
    fun discard(taskId: String) {
        if (activeTask?.taskId == taskId) activeTask = null
        if (lastResult?.taskId == taskId) lastResult = null
    }

    /** 启动调用已提交给系统。 */
    fun markLaunched(taskId: String): Boolean {
        val task = matchingActive(taskId) ?: return false
        if (isPastDeadline(task)) return false
        if (task.step != Step.NONE) return false
        task.step = Step.LAUNCHED
        return true
    }

    /** 已经观察到目标应用位于真实前台。 */
    fun markEnteredTarget(taskId: String): Boolean {
        val task = matchingActive(taskId) ?: return false
        if (isPastDeadline(task)) return false
        if (!task.enteredTargetApp) {
            task.enteredTargetApp = true
            task.firstForegroundAtMs = clock()
            if (task.step == Step.NONE) task.step = Step.LAUNCHED
        }
        return true
    }

    /**
     * 记录一个已经观察确认的页面进度。只允许向前：可以跳过被热启动略过的前置页面，
     * 忽略重复确认或回退；ACQUIRED 只能由 [completeSuccess] 确认。
     */
    fun confirmStep(taskId: String, step: Step): Boolean {
        val task = matchingActive(taskId) ?: return false
        if (isPastDeadline(task)) return false
        if (step != Step.WATER_CONTROL && step != Step.CODE_PAGE) return false
        if (!task.enteredTargetApp) return false
        if (step.ordinal <= task.step.ordinal) return false
        task.step = step
        return true
    }

    /** 核对一次将要提交的点击。成功返回 SUBMITTED 后才允许调用 performNodeClick。 */
    fun recordSubmission(taskId: String, action: Action): Submission {
        val task = matchingActive(taskId) ?: return Submission.STALE
        val now = clock()
        if (isPastDeadline(task, now)) return Submission.EXPIRED
        if (task.pendingAction != null) return Submission.BUSY
        val previous = task.lastActionMs
        if (previous != null && now < previous + MIN_ACTION_INTERVAL_MS) return Submission.THROTTLED
        val attempts = task.attempts[action] ?: 0
        val maxAttempts = when (action) {
            // 广告点击的会话级配额由服务层统一控制；这里保留状态机内的兼容上限。
            Action.CLOSE_AD -> 2
            Action.ACQUIRE_CODE -> 1
            Action.OPEN_WATER_CONTROL, Action.ENTER_WATER_CODE -> 2
        }
        if (attempts >= maxAttempts) return Submission.LIMIT_REACHED
        val allowed = when (action) {
            Action.CLOSE_AD -> {
                val firstForeground = task.firstForegroundAtMs
                task.enteredTargetApp &&
                    firstForeground != null &&
                    task.step.ordinal < Step.WATER_CONTROL.ordinal &&
                    now < firstForeground + AD_SKIP_WINDOW_MS
            }
            Action.OPEN_WATER_CONTROL ->
                task.enteredTargetApp && task.step == Step.LAUNCHED
            Action.ENTER_WATER_CODE ->
                task.enteredTargetApp && task.step == Step.WATER_CONTROL
            Action.ACQUIRE_CODE ->
                task.enteredTargetApp &&
                    task.autoTapAcquire &&
                    task.step == Step.CODE_PAGE &&
                    !task.acquireSubmitted
        }
        if (!allowed) return Submission.NOT_ALLOWED

        task.attempts[action] = attempts + 1
        task.previousActionMs = previous
        task.lastActionMs = now
        task.pendingAction = action
        task.pendingSinceMs = now
        if (action == Action.ACQUIRE_CODE) task.acquireSubmitted = true
        return Submission.SUBMITTED
    }

    /**
     * 动作实际上没有被系统接受（performNodeClick 返回 false）时回滚占位，
     * 不把未提交的尝试计入次数或锁定页面。
     */
    fun rollbackSubmission(taskId: String, action: Action): Boolean {
        val task = matchingActive(taskId) ?: return false
        if (task.pendingAction != action) return false
        if (task.pendingSinceMs != task.lastActionMs) return false
        task.pendingAction = null
        task.pendingSinceMs = null
        task.lastActionMs = task.previousActionMs
        task.previousActionMs = null
        val attempts = task.attempts[action] ?: 0
        if (attempts > 0) {
            if (attempts == 1) task.attempts.remove(action) else task.attempts[action] = attempts - 1
        }
        if (action == Action.ACQUIRE_CODE) task.acquireSubmitted = false
        return true
    }

    /** 已从后续页面或正常页面确认前一个动作完成，清除待验证动作。 */
    fun completePending(taskId: String, action: Action): Boolean {
        val task = matchingActive(taskId) ?: return false
        if (isPastDeadline(task)) return false
        if (task.pendingAction != action) return false
        task.pendingAction = null
        task.pendingSinceMs = null
        task.previousActionMs = null
        return true
    }

    /**
     * 第 2、3 步的重试闸门：只有提交后至少 2 秒、没有待完成手势、原页面稳定且入口仍可用，
     * 服务才调用本方法释放占位，再发起第二次提交。广告与取码不允许释放后重试。
     */
    fun releasePendingAfterUnchanged(taskId: String, action: Action): Boolean {
        if (action != Action.OPEN_WATER_CONTROL && action != Action.ENTER_WATER_CODE) return false
        val task = matchingActive(taskId) ?: return false
        val now = clock()
        if (isPastDeadline(task, now)) return false
        if (task.pendingAction != action) return false
        val since = task.pendingSinceMs ?: return false
        if (now < since + RETRY_WAIT_MS) return false
        task.pendingAction = null
        task.pendingSinceMs = null
        task.previousActionMs = null
        return true
    }

    /**
     * 返回带 taskId 的脱敏状态映射。只认当前活动任务或最近一次终态结果；
     * 被替换、清掉或从未存在过的 ID 一律 unknown_task。查询入口同样复核截止时间，
     * 到点即按 timeout（或 acquire_unconfirmed）结束，不等待下一次事件。
     */
    fun query(taskId: String): Map<String, Any> {
        expireIfDue()
        val task = activeTask
        if (task != null && task.taskId == taskId) {
            return linkedMapOf(
                "taskId" to taskId,
                "status" to Status.RUNNING.apiName,
                "step" to task.step.apiName,
            )
        }
        val result = lastResult
        if (result != null && result.taskId == taskId) return result.toMap()
        return linkedMapOf(
            "taskId" to taskId,
            "status" to "unknown_task",
            "step" to Step.NONE.apiName,
        )
    }

    /** 到点即结束，即使没有任何新事件。 */
    fun expireIfDue(): TaskResult? {
        val task = activeTask ?: return null
        if (!isPastDeadline(task)) return null
        return finalize(task, Status.TIMEOUT, "timeout")
    }

    /** 按 taskId 结束并记录原因；过期回调无法结束或覆盖其他任务。 */
    fun endByTaskId(taskId: String, status: Status, reason: String): TaskResult? {
        val task = matchingActive(taskId) ?: return null
        if (status == Status.RUNNING || status == Status.SUCCESS) return null
        if (isPastDeadline(task)) {
            return finalize(task, Status.TIMEOUT, "timeout")
        }
        return finalize(task, status, reason)
    }

    /**
     * 仅当仍是同一 taskId 的活动任务且未过期时成功取消并返回 true。
     * 已过期按 timeout 结束并返回 false；已终态或旧 ID 返回 false。
     */
    fun cancel(taskId: String, reason: String = "user_cancelled"): TaskResult? {
        val task = matchingActive(taskId) ?: return null
        if (isPastDeadline(task)) {
            finalize(task, Status.TIMEOUT, "timeout")
            return null
        }
        return finalize(task, Status.CANCELLED, reason)
    }

    /**
     * 完成成功终态。PAGE_REACHED 只适用于未授权取码；ACQUIRED 必须存在已提交的取码动作；
     * ALREADY_AVAILABLE 不允许发生在提交取码之后。后两者把确认步骤推进到 ACQUIRED。
     */
    fun completeSuccess(taskId: String, outcome: Outcome): TaskResult? {
        val task = matchingActive(taskId) ?: return null
        if (isPastDeadline(task)) return finalize(task, Status.TIMEOUT, "timeout")
        when (outcome) {
            Outcome.PAGE_REACHED -> {
                if (task.autoTapAcquire) return null
                if (task.step.ordinal < Step.CODE_PAGE.ordinal) return null
                if (task.acquireSubmitted) return null
            }
            Outcome.ACQUIRED -> {
                if (!task.autoTapAcquire) return null
                if (task.step != Step.CODE_PAGE) return null
                if (!task.acquireSubmitted) return null
                task.step = Step.ACQUIRED
            }
            Outcome.ALREADY_AVAILABLE -> {
                if (!task.autoTapAcquire) return null
                if (task.step != Step.CODE_PAGE) return null
                if (task.acquireSubmitted) return null
                task.step = Step.ACQUIRED
            }
        }
        return finalize(task, Status.SUCCESS, outcome.apiName, outcome)
    }

    private fun matchingActive(taskId: String): ActiveTask? {
        val task = activeTask ?: return null
        return if (task.taskId == taskId) task else null
    }

    private fun isPastDeadline(task: ActiveTask, now: Long = clock()): Boolean = now >= task.deadlineAtMs

    private fun finalize(
        task: ActiveTask,
        status: Status,
        reason: String,
        outcome: Outcome? = null,
    ): TaskResult? {
        if (activeTask !== task) return null
        var finalStatus = status
        var finalOutcome = if (status == Status.SUCCESS) outcome else null
        var finalReason = reason
        // 取码已提交但结果不明时，任何非成功终态都优先返回 acquire_unconfirmed，禁止自动再取。
        if (status != Status.SUCCESS && task.acquireSubmitted) {
            finalStatus = Status.ACQUIRE_UNCONFIRMED
            finalOutcome = null
            finalReason = "acquire_unconfirmed"
        }
        val result = TaskResult(
            taskId = task.taskId,
            status = finalStatus,
            step = task.step,
            outcome = finalOutcome,
            reason = finalReason,
        )
        activeTask = null
        lastResult = result
        return result
    }
}

/**
 * 「无障碍一键取链（水码免抓包轨）」单任务状态机。
 *
 * 与现有 [WaterCodeTaskState] 和全局开屏跳过共存，不持有 Android View/节点/定时器；
 * 绝不保存完整 URL、query、JWT token 或页面文本，仅保存阶段名与脱敏失败原因码。
 */
class WaterLinkCaptureState(private val clock: () -> Long) {

    companion object {
        const val TOTAL_TIMEOUT_MS = 20_000L
        const val SPLASH_MAX_WAIT_MS = 3_000L
        const val SPLASH_POST_CLICK_DELAY_MS = 300L
        const val SPLASH_GESTURE_FALLBACK_DELAY_MS = 600L
        const val SPLASH_GESTURE_THROTTLE_MS = 1_000L
        const val POLL_INTERVAL_MS = 150L
        const val WATER_HOME_SETTLE_MS = 500L
        const val RETURN_DELAY_MS = 200L
        const val RETURN_VERIFY_POLL_MS = 300L
        const val RETURN_BACK_TRIGGER_DELAY_MS = 450L
        const val RETURN_BACK_INTERVAL_MS = 280L
        const val RETURN_MAX_BACK_ATTEMPTS = 4
        const val RETURN_MAX_DURATION_MS = 3_000L
        const val MIN_ACTION_INTERVAL_MS = 250L
        const val RETRY_INTERVAL_MS = 900L
        const val MAX_STEP_ATTEMPTS = 3

        private val ALLOWED_FAILURE_REASONS: Set<String> = setOf(
            "timeout",
            "timeout_at_launch",
            "timeout_at_splash",
            "timeout_at_water_entry",
            "timeout_at_water_home",
            "timeout_at_more_menu",
            "timeout_at_copy_link",
            "timeout_at_return",
            "user_left_app",
            "keyguard",
            "service_disconnected",
            "cancelled",
            "launch_failed",
            "sensitive_page",
        )

        fun sanitizeReason(reason: String?): String? {
            if (reason.isNullOrBlank()) return null
            return if (reason in ALLOWED_FAILURE_REASONS) reason else "UNKNOWN"
        }

        fun timeoutReasonFor(phase: Phase): String = when (phase) {
            Phase.LAUNCHING_YXY -> "timeout_at_launch"
            Phase.SKIPPING_SPLASH -> "timeout_at_splash"
            Phase.FINDING_WATER_ENTRY -> "timeout_at_water_entry"
            Phase.WAITING_WATER_HOME -> "timeout_at_water_home"
            Phase.OPENING_MORE_MENU -> "timeout_at_more_menu"
            Phase.CLICKING_COPY_LINK -> "timeout_at_copy_link"
            Phase.RETURNING_TO_APP -> "timeout_at_return"
            Phase.IDLE -> "timeout"
        }
    }

    enum class Phase(val apiName: String) {
        IDLE("IDLE"),
        LAUNCHING_YXY("LAUNCHING_YXY"),
        SKIPPING_SPLASH("SKIPPING_SPLASH"),
        FINDING_WATER_ENTRY("FINDING_WATER_ENTRY"),
        WAITING_WATER_HOME("WAITING_WATER_HOME"),
        OPENING_MORE_MENU("OPENING_MORE_MENU"),
        CLICKING_COPY_LINK("CLICKING_COPY_LINK"),
        RETURNING_TO_APP("RETURNING_TO_APP"),
    }

    data class Snapshot(
        val sessionId: Long,
        val targetPackage: String,
        val phase: Phase,
        val startedAtMs: Long,
        val deadlineAtMs: Long,
        val phaseEnteredAtMs: Long,
        val enteredTargetApp: Boolean,
        val lastActionAtMs: Long?,
        val attempts: Map<Phase, Int>,
        val pendingClipboardRead: Boolean,
        val lastFailureReason: String?,
        val lastFailurePhase: Phase?,
        val lastStatus: String,
    )

    private var sessionCounter = 0L
    private var sessionId = 0L
    private var targetPackage = ""
    private var phase: Phase = Phase.IDLE
    private var startedAtMs = 0L
    private var deadlineAtMs = 0L
    private var phaseEnteredAtMs = 0L
    private var enteredTargetApp = false
    private var lastActionAtMs: Long? = null
    private var previousActionAtMs: Long? = null
    private val attempts = EnumMap<Phase, Int>(Phase::class.java)
    private var pendingClipboardRead = false
    private var lastFailureReason: String? = null
    private var lastFailurePhase: Phase? = null
    private var lastStatus = "idle"

    fun isActive(): Boolean = phase != Phase.IDLE

    fun currentPhase(): Phase = phase

    fun activeSessionId(): Long = if (isActive()) sessionId else 0L

    fun hasPendingClipboardRead(): Boolean = pendingClipboardRead

    fun snapshot(): Snapshot = Snapshot(
        sessionId = sessionId,
        targetPackage = targetPackage,
        phase = phase,
        startedAtMs = startedAtMs,
        deadlineAtMs = deadlineAtMs,
        phaseEnteredAtMs = phaseEnteredAtMs,
        enteredTargetApp = enteredTargetApp,
        lastActionAtMs = lastActionAtMs,
        attempts = attempts.toMap(),
        pendingClipboardRead = pendingClipboardRead,
        lastFailureReason = lastFailureReason,
        lastFailurePhase = lastFailurePhase,
        lastStatus = lastStatus,
    )

    fun start(
        targetPackage: String,
        timeoutMs: Long = TOTAL_TIMEOUT_MS,
    ): Snapshot {
        val now = clock()
        sessionCounter += 1L
        sessionId = sessionCounter
        this.targetPackage = targetPackage
        phase = Phase.LAUNCHING_YXY
        startedAtMs = now
        deadlineAtMs = now + if (timeoutMs > 0L) timeoutMs else TOTAL_TIMEOUT_MS
        phaseEnteredAtMs = now
        enteredTargetApp = false
        lastActionAtMs = null
        previousActionAtMs = null
        attempts.clear()
        pendingClipboardRead = false
        lastFailureReason = null
        lastFailurePhase = null
        lastStatus = "running"
        return snapshot()
    }

    fun markEnteredTarget(forSessionId: Long = sessionId): Boolean {
        if (!isMatchingActive(forSessionId)) return false
        if (expireIfDue()) return false
        if (!enteredTargetApp) {
            enteredTargetApp = true
            if (phase == Phase.LAUNCHING_YXY) {
                phase = Phase.SKIPPING_SPLASH
                phaseEnteredAtMs = clock()
            }
        }
        return true
    }

    fun advance(next: Phase, forSessionId: Long = sessionId): Boolean {
        if (!isMatchingActive(forSessionId)) return false
        if (expireIfDue()) return false
        if (next == Phase.IDLE || next.ordinal <= phase.ordinal) return false
        phase = next
        phaseEnteredAtMs = clock()
        return true
    }

    fun phaseElapsedMs(): Long = if (isActive()) (clock() - phaseEnteredAtMs).coerceAtLeast(0L) else 0L

    fun canSubmitAction(forPhase: Phase, forSessionId: Long = sessionId): Boolean {
        if (!isMatchingActive(forSessionId) || phase != forPhase) return false
        val now = clock()
        if (now >= deadlineAtMs) return false
        val used = attempts[forPhase] ?: 0
        if (used >= MAX_STEP_ATTEMPTS) return false
        val prev = lastActionAtMs ?: return true
        val minWait = if (used == 0) MIN_ACTION_INTERVAL_MS else RETRY_INTERVAL_MS
        return now >= prev + minWait
    }

    fun recordAction(forPhase: Phase, forSessionId: Long = sessionId): Boolean {
        if (!canSubmitAction(forPhase, forSessionId)) return false
        val now = clock()
        previousActionAtMs = lastActionAtMs
        lastActionAtMs = now
        attempts[forPhase] = (attempts[forPhase] ?: 0) + 1
        return true
    }

    fun rollbackAction(forPhase: Phase, forSessionId: Long = sessionId) {
        if (!isMatchingActive(forSessionId)) return
        val used = attempts[forPhase] ?: 0
        if (used <= 1) attempts.remove(forPhase) else attempts[forPhase] = used - 1
        lastActionAtMs = previousActionAtMs
        previousActionAtMs = null
    }

    fun markReturningToApp(forSessionId: Long = sessionId): Boolean {
        if (!isMatchingActive(forSessionId)) return false
        if (expireIfDue()) return false
        phase = Phase.RETURNING_TO_APP
        phaseEnteredAtMs = clock()
        pendingClipboardRead = true
        lastFailureReason = null
        lastFailurePhase = null
        lastStatus = "returning"
        return true
    }

    /** 切回前台 intent 已发出，复位为 IDLE 并保留待读取剪贴板标记。 */
    fun finishReturnComplete(forSessionId: Long = sessionId): Boolean {
        if (sessionId != forSessionId) return false
        if (phase != Phase.RETURNING_TO_APP) return false
        phase = Phase.IDLE
        targetPackage = ""
        pendingClipboardRead = true
        lastFailureReason = null
        lastFailurePhase = null
        lastStatus = "awaiting_clipboard"
        return true
    }

    fun consumePendingClipboardRead(): Boolean {
        val pending = pendingClipboardRead
        pendingClipboardRead = false
        return pending
    }

    fun consumeLastFailure(): Pair<String, Phase?>? {
        val reason = lastFailureReason ?: return null
        val failedPhase = lastFailurePhase
        lastFailureReason = null
        lastFailurePhase = null
        if (!isActive() && lastStatus == "failed") lastStatus = "idle"
        return reason to failedPhase
    }

    fun expireIfDue(): Boolean {
        if (!isActive()) return false
        if (clock() < deadlineAtMs) return false
        // 已复制完链接正在切回本应用时，不再按超时丢弃 pendingClipboardRead。
        if (phase == Phase.RETURNING_TO_APP) {
            phase = Phase.IDLE
            targetPackage = ""
            lastStatus = "returning_complete"
            return false
        }
        val failedAt = phase
        phase = Phase.IDLE
        targetPackage = ""
        pendingClipboardRead = false
        lastFailurePhase = failedAt
        lastFailureReason = timeoutReasonFor(failedAt)
        lastStatus = "failed"
        return true
    }

    fun fail(reason: String, forSessionId: Long = sessionId): Boolean {
        if (!isMatchingActive(forSessionId)) return false
        val failedAt = phase
        val safe = sanitizeReason(reason) ?: "UNKNOWN"
        phase = Phase.IDLE
        targetPackage = ""
        pendingClipboardRead = false
        lastFailurePhase = failedAt
        lastFailureReason = safe
        lastStatus = if (safe == "cancelled") "cancelled" else "failed"
        return true
    }

    fun cancel(forSessionId: Long = sessionId): Boolean {
        if (!isActive()) return false
        if (forSessionId != 0L && sessionId != forSessionId) return false
        return fail("cancelled", sessionId)
    }

    fun reset() {
        phase = Phase.IDLE
        targetPackage = ""
        startedAtMs = 0L
        deadlineAtMs = 0L
        phaseEnteredAtMs = 0L
        enteredTargetApp = false
        lastActionAtMs = null
        previousActionAtMs = null
        attempts.clear()
        pendingClipboardRead = false
        lastFailureReason = null
        lastFailurePhase = null
        lastStatus = "idle"
    }

    fun statusMap(): Map<String, Any?> {
        expireIfDue()
        return linkedMapOf(
            "phase" to phase.apiName,
            "status" to lastStatus,
            "pendingClipboardRead" to pendingClipboardRead,
            "lastFailureReason" to sanitizeReason(lastFailureReason),
            "lastFailurePhase" to lastFailurePhase?.apiName,
        )
    }

    private fun isMatchingActive(forSessionId: Long): Boolean =
        phase != Phase.IDLE && forSessionId != 0L && sessionId == forSessionId
}

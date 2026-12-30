package io.github.yoim1ya2.renaicampus.assist

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class WaterCodeTaskStateTest {

    private class FakeClock(var now: Long = 1_000L) {
        fun advance(ms: Long) {
            now += ms
        }
    }

    private val clock = FakeClock()
    private val state = WaterCodeTaskState { clock.now }

    private fun launched(
        autoTapAcquire: Boolean,
        taskId: String = "task-1",
        timeoutMs: Long = WaterCodeTaskState.DEFAULT_TIMEOUT_MS,
    ): String {
        val task = state.arm("cn.com.yunma.school.app", autoTapAcquire, timeoutMs, taskId)
        clock.advance(100L)
        assertTrue(state.markLaunched(task.taskId))
        assertTrue(state.markEnteredTarget(task.taskId))
        return task.taskId
    }

    @Test
    fun armRecordsDeadlineAndFreshTaskIsRunning() {
        val task = state.arm("cn.com.yunma.school.app", false, taskId = "task-1")
        assertEquals(1_000L, task.armedAtMs)
        assertEquals(1_000L + WaterCodeTaskState.DEFAULT_TIMEOUT_MS, task.deadlineAtMs)
        assertTrue(state.isActive())
        assertEquals("task-1", state.activeTaskId())
        assertEquals(
            mapOf("taskId" to "task-1", "status" to "running", "step" to "NONE"),
            state.query("task-1"),
        )
        assertEquals(
            mapOf("taskId" to "other", "status" to "unknown_task", "step" to "NONE"),
            state.query("other"),
        )
    }

    @Test
    fun hotStartCanSkipPagesButNeverRegress() {
        val taskId = launched(autoTapAcquire = false)
        assertTrue(state.confirmStep(taskId, WaterCodeTaskState.Step.WATER_CONTROL))
        assertFalse(state.confirmStep(taskId, WaterCodeTaskState.Step.LAUNCHED))
        assertTrue(state.confirmStep(taskId, WaterCodeTaskState.Step.CODE_PAGE))
        assertFalse(state.confirmStep(taskId, WaterCodeTaskState.Step.WATER_CONTROL))
        assertEquals(WaterCodeTaskState.Step.CODE_PAGE, state.activeSnapshot()?.step)
    }

    @Test
    fun manualPageReachedOnlyWhenAutoTapNotRequested() {
        val taskId = launched(autoTapAcquire = false)
        assertNull(state.completeSuccess(taskId, WaterCodeTaskState.Outcome.PAGE_REACHED))
        assertTrue(state.confirmStep(taskId, WaterCodeTaskState.Step.CODE_PAGE))
        val result = state.completeSuccess(taskId, WaterCodeTaskState.Outcome.PAGE_REACHED)
        assertNotNull(result)
        assertEquals(WaterCodeTaskState.Status.SUCCESS, result?.status)
        assertEquals(WaterCodeTaskState.Step.CODE_PAGE, result?.step)
        assertEquals(WaterCodeTaskState.Outcome.PAGE_REACHED, result?.outcome)
        assertEquals("page_reached", result?.toMap()?.get("outcome"))
        assertFalse(state.isActive())
        assertEquals(result?.toMap(), state.query(taskId))
    }

    @Test
    fun authorizedTaskNeverFinishesAsPageReached() {
        val taskId = launched(autoTapAcquire = true)
        assertTrue(state.confirmStep(taskId, WaterCodeTaskState.Step.CODE_PAGE))
        assertNull(state.completeSuccess(taskId, WaterCodeTaskState.Outcome.PAGE_REACHED))
        assertTrue(state.isActive())
    }

    @Test
    fun alreadyAvailableRequiresAuthorizationAndNoSubmittedAcquire() {
        val taskId = launched(autoTapAcquire = true)
        assertTrue(state.confirmStep(taskId, WaterCodeTaskState.Step.CODE_PAGE))
        val result = state.completeSuccess(taskId, WaterCodeTaskState.Outcome.ALREADY_AVAILABLE)
        assertEquals(WaterCodeTaskState.Status.SUCCESS, result?.status)
        assertEquals(WaterCodeTaskState.Step.ACQUIRED, result?.step)
        assertEquals(WaterCodeTaskState.Outcome.ALREADY_AVAILABLE, result?.outcome)
    }

    @Test
    fun submittedAcquireOnlySucceedsWithVerifiedOutcomeAfterConfirmation() {
        val taskId = launched(autoTapAcquire = true)
        assertTrue(state.confirmStep(taskId, WaterCodeTaskState.Step.CODE_PAGE))
        assertNull(state.completeSuccess(taskId, WaterCodeTaskState.Outcome.ACQUIRED))
        assertEquals(
            WaterCodeTaskState.Submission.SUBMITTED,
            state.recordSubmission(taskId, WaterCodeTaskState.Action.ACQUIRE_CODE),
        )
        // 提交动作本身不推进已确认步骤。
        assertEquals(WaterCodeTaskState.Step.CODE_PAGE, state.activeSnapshot()?.step)
        assertEquals(
            "running",
            state.query(taskId)["status"],
        )
        assertTrue(state.activeSnapshot()?.acquireSubmitted == true)
        val result = state.completeSuccess(taskId, WaterCodeTaskState.Outcome.ACQUIRED)
        assertEquals(WaterCodeTaskState.Status.SUCCESS, result?.status)
        assertEquals(WaterCodeTaskState.Step.ACQUIRED, result?.step)
        assertEquals(WaterCodeTaskState.Outcome.ACQUIRED, result?.outcome)
    }

    @Test
    fun alreadyAvailableAfterSubmittedAcquireIsRejected() {
        val taskId = launched(autoTapAcquire = true)
        assertTrue(state.confirmStep(taskId, WaterCodeTaskState.Step.CODE_PAGE))
        assertEquals(
            WaterCodeTaskState.Submission.SUBMITTED,
            state.recordSubmission(taskId, WaterCodeTaskState.Action.ACQUIRE_CODE),
        )
        assertNull(state.completeSuccess(taskId, WaterCodeTaskState.Outcome.ALREADY_AVAILABLE))
    }

    @Test
    fun submittedAcquireBecomesUnconfirmedOnTimeoutNotAcquired() {
        val taskId = launched(autoTapAcquire = true)
        assertTrue(state.confirmStep(taskId, WaterCodeTaskState.Step.CODE_PAGE))
        assertEquals(
            WaterCodeTaskState.Submission.SUBMITTED,
            state.recordSubmission(taskId, WaterCodeTaskState.Action.ACQUIRE_CODE),
        )
        clock.advance(WaterCodeTaskState.DEFAULT_TIMEOUT_MS - 100L)
        assertEquals(1_000L + WaterCodeTaskState.DEFAULT_TIMEOUT_MS, clock.now)
        val result = state.expireIfDue()
        assertNotNull(result)
        assertEquals(WaterCodeTaskState.Status.ACQUIRE_UNCONFIRMED, result?.status)
        assertEquals(WaterCodeTaskState.Step.CODE_PAGE, result?.step)
        assertNull(result?.outcome)
        assertEquals("acquire_unconfirmed", state.query(taskId)["status"])
        assertEquals("CODE_PAGE", state.query(taskId)["step"])
        assertNull(state.expireIfDue())
    }

    @Test
    fun submittedAcquireTakesPriorityOnCancelAndDisconnect() {
        val taskId = launched(autoTapAcquire = true)
        assertTrue(state.confirmStep(taskId, WaterCodeTaskState.Step.CODE_PAGE))
        assertEquals(
            WaterCodeTaskState.Submission.SUBMITTED,
            state.recordSubmission(taskId, WaterCodeTaskState.Action.ACQUIRE_CODE),
        )
        val cancelled = state.cancel(taskId)
        assertEquals(WaterCodeTaskState.Status.ACQUIRE_UNCONFIRMED, cancelled?.status)
        assertEquals(WaterCodeTaskState.Step.CODE_PAGE, cancelled?.step)
        assertFalse(state.isActive())
        assertNull(state.cancel(taskId))

        val second = launched(autoTapAcquire = true, taskId = "task-2")
        assertTrue(state.confirmStep(second, WaterCodeTaskState.Step.CODE_PAGE))
        assertEquals(
            WaterCodeTaskState.Submission.SUBMITTED,
            state.recordSubmission(second, WaterCodeTaskState.Action.ACQUIRE_CODE),
        )
        val disconnected = state.endByTaskId(
            second,
            WaterCodeTaskState.Status.SERVICE_DISCONNECTED,
            "service_disconnected",
        )
        assertEquals(WaterCodeTaskState.Status.ACQUIRE_UNCONFIRMED, disconnected?.status)
        assertEquals(WaterCodeTaskState.Step.CODE_PAGE, disconnected?.step)
    }

    @Test
    fun timeoutIsEighteenSecondsFromArmAndDoesNotExtendOnEvents() {
        val taskId = launched(autoTapAcquire = false)
        assertTrue(state.confirmStep(taskId, WaterCodeTaskState.Step.WATER_CONTROL))
        clock.advance(8_000L)
        assertEquals("running", state.query(taskId)["status"])
        assertNull(state.expireIfDue())
        clock.advance(WaterCodeTaskState.DEFAULT_TIMEOUT_MS - 8_101L)
        assertNull(state.expireIfDue())
        clock.advance(1L)
        assertEquals(1_000L + WaterCodeTaskState.DEFAULT_TIMEOUT_MS, clock.now)
        // 到截止点但独立超时回调尚未投递时，查询入口也必须复核截止时间并给出 timeout。
        assertEquals("timeout", state.query(taskId)["status"])
        assertFalse(state.isActive())
        val result = state.latestResult()
        assertEquals(WaterCodeTaskState.Status.TIMEOUT, result?.status)
        assertEquals(WaterCodeTaskState.Step.WATER_CONTROL, result?.step)
        assertNull(result?.outcome)
        assertNull(state.expireIfDue())
    }

    @Test
    fun cancelOnlyMatchesCurrentActiveTask() {
        val taskId = launched(autoTapAcquire = false)
        assertNull(state.cancel("unknown"))
        val result = state.cancel(taskId)
        assertEquals(WaterCodeTaskState.Status.CANCELLED, result?.status)
        assertFalse(state.isActive())
        assertNull(state.cancel(taskId))
        assertEquals("cancelled", state.query(taskId)["status"])
        assertNull(state.disarm())
    }

    @Test
    fun newTaskInvalidatesOldIdAndDelayedCallbacks() {
        val first = launched(autoTapAcquire = false, taskId = "task-old")
        val second = state.arm("cn.com.yunma.school.app", false, taskId = "task-new")
        clock.advance(100L)
        assertTrue(state.markLaunched(second.taskId))
        assertTrue(state.markEnteredTarget(second.taskId))

        assertEquals(
            mapOf("taskId" to first, "status" to "unknown_task", "step" to "NONE"),
            state.query(first),
        )
        assertEquals(
            WaterCodeTaskState.Submission.STALE,
            state.recordSubmission(first, WaterCodeTaskState.Action.OPEN_WATER_CONTROL),
        )
        assertFalse(state.markEnteredTarget(first))
        assertFalse(state.confirmStep(first, WaterCodeTaskState.Step.CODE_PAGE))
        assertNull(state.cancel(first))
        assertNull(state.endByTaskId(first, WaterCodeTaskState.Status.CANCELLED, "stale"))

        // 新任务未受影响，且旧 ID 的 disarm 不能结束它。
        assertTrue(state.isActive())
        assertEquals(second.taskId, state.activeTaskId())
        assertEquals(WaterCodeTaskState.Step.LAUNCHED, state.activeSnapshot()?.step)
        assertNull(state.endByTaskId(second.taskId + "-other", WaterCodeTaskState.Status.CANCELLED, "x"))
        assertTrue(state.isActive())
    }

    @Test
    fun openingEntryIsThrottledAndOnlySubmittedAttemptsCount() {
        val taskId = launched(autoTapAcquire = false)
        assertEquals(
            WaterCodeTaskState.Submission.SUBMITTED,
            state.recordSubmission(taskId, WaterCodeTaskState.Action.OPEN_WATER_CONTROL),
        )
        // 未提交的真实失败要回滚，不消耗次数也不影响节流时间。
        assertTrue(state.rollbackSubmission(taskId, WaterCodeTaskState.Action.OPEN_WATER_CONTROL))
        assertNull(state.activeSnapshot()?.attempts?.get(WaterCodeTaskState.Action.OPEN_WATER_CONTROL))
        assertNull(state.activeSnapshot()?.lastActionMs)
        assertEquals(
            WaterCodeTaskState.Submission.SUBMITTED,
            state.recordSubmission(taskId, WaterCodeTaskState.Action.OPEN_WATER_CONTROL),
        )
        assertEquals(1, state.activeSnapshot()?.attempts?.get(WaterCodeTaskState.Action.OPEN_WATER_CONTROL))
        assertTrue(state.completePending(taskId, WaterCodeTaskState.Action.OPEN_WATER_CONTROL))
    }

    @Test
    fun pendingBlocksSecondActionUntilTwoSecondStableRetryAndCapsAtTwo() {
        val taskId = launched(autoTapAcquire = false)
        assertEquals(
            WaterCodeTaskState.Submission.SUBMITTED,
            state.recordSubmission(taskId, WaterCodeTaskState.Action.OPEN_WATER_CONTROL),
        )
        assertEquals(
            WaterCodeTaskState.Submission.BUSY,
            state.recordSubmission(taskId, WaterCodeTaskState.Action.OPEN_WATER_CONTROL),
        )
        assertFalse(
            state.releasePendingAfterUnchanged(taskId, WaterCodeTaskState.Action.OPEN_WATER_CONTROL),
        )
        clock.advance(1_999L)
        assertFalse(
            state.releasePendingAfterUnchanged(taskId, WaterCodeTaskState.Action.OPEN_WATER_CONTROL),
        )
        clock.advance(1L)
        assertTrue(state.releasePendingAfterUnchanged(taskId, WaterCodeTaskState.Action.OPEN_WATER_CONTROL))

        assertEquals(
            WaterCodeTaskState.Submission.SUBMITTED,
            state.recordSubmission(taskId, WaterCodeTaskState.Action.OPEN_WATER_CONTROL),
        )
        // 第二次提交后即使超过 2 秒释放，也达到两次上限。
        clock.advance(2_000L)
        assertTrue(state.releasePendingAfterUnchanged(taskId, WaterCodeTaskState.Action.OPEN_WATER_CONTROL))
        assertEquals(
            WaterCodeTaskState.Submission.LIMIT_REACHED,
            state.recordSubmission(taskId, WaterCodeTaskState.Action.OPEN_WATER_CONTROL),
        )
        assertNull(state.activeSnapshot()?.pendingAction)
    }

    @Test
    fun retryWaitAndActionIntervalAreBothEnforced() {
        val taskId = launched(autoTapAcquire = false)
        assertEquals(
            WaterCodeTaskState.Submission.SUBMITTED,
            state.recordSubmission(taskId, WaterCodeTaskState.Action.CLOSE_AD),
        )
        // 广告动作确认完成后，同一时刻的下一步动作仍应被 650ms 间隔拦截。
        assertTrue(state.completePending(taskId, WaterCodeTaskState.Action.CLOSE_AD))
        assertEquals(
            WaterCodeTaskState.Submission.THROTTLED,
            state.recordSubmission(taskId, WaterCodeTaskState.Action.OPEN_WATER_CONTROL),
        )
        clock.advance(649L)
        assertEquals(
            WaterCodeTaskState.Submission.THROTTLED,
            state.recordSubmission(taskId, WaterCodeTaskState.Action.OPEN_WATER_CONTROL),
        )
        clock.advance(1L)
        assertEquals(
            WaterCodeTaskState.Submission.SUBMITTED,
            state.recordSubmission(taskId, WaterCodeTaskState.Action.OPEN_WATER_CONTROL),
        )
    }

    @Test
    fun adSkipOnlyInsideWindowAndRespectsMaxAttempts() {
        val taskId = launched(autoTapAcquire = false)
        // launched() advanced clock by 100ms, so firstForeground = 1100.
        clock.advance(1_000L)
        assertEquals(
            WaterCodeTaskState.Submission.SUBMITTED,
            state.recordSubmission(taskId, WaterCodeTaskState.Action.CLOSE_AD),
        )
        assertTrue(state.completePending(taskId, WaterCodeTaskState.Action.CLOSE_AD))
        clock.advance(650L)
        assertEquals(
            WaterCodeTaskState.Submission.SUBMITTED,
            state.recordSubmission(taskId, WaterCodeTaskState.Action.CLOSE_AD),
        )
        assertTrue(state.completePending(taskId, WaterCodeTaskState.Action.CLOSE_AD))
        clock.advance(650L)
        assertEquals(
            WaterCodeTaskState.Submission.LIMIT_REACHED,
            state.recordSubmission(taskId, WaterCodeTaskState.Action.CLOSE_AD),
        )

        val second = WaterCodeTaskState { clock.now }
        val secondTask = second.arm("cn.com.yunma.school.app", false, taskId = "task-ad-2")
        clock.advance(100L)
        assertTrue(second.markLaunched(secondTask.taskId))
        assertTrue(second.markEnteredTarget(secondTask.taskId))
        // Window is strictly now < firstForeground + AD_SKIP_WINDOW_MS.
        clock.advance(WaterCodeTaskState.AD_SKIP_WINDOW_MS)
        assertEquals(
            WaterCodeTaskState.Submission.NOT_ALLOWED,
            second.recordSubmission(secondTask.taskId, WaterCodeTaskState.Action.CLOSE_AD),
        )
    }

    @Test
    fun rolledBackAcquireDoesNotLockFutureAcquisition() {
        val taskId = launched(autoTapAcquire = true)
        assertTrue(state.confirmStep(taskId, WaterCodeTaskState.Step.CODE_PAGE))
        assertEquals(
            WaterCodeTaskState.Submission.SUBMITTED,
            state.recordSubmission(taskId, WaterCodeTaskState.Action.ACQUIRE_CODE),
        )
        assertTrue(state.activeSnapshot()?.acquireSubmitted == true)
        assertTrue(state.rollbackSubmission(taskId, WaterCodeTaskState.Action.ACQUIRE_CODE))
        assertFalse(state.activeSnapshot()?.acquireSubmitted == true)
        assertNull(state.activeSnapshot()?.pendingAction)
        assertNull(state.activeSnapshot()?.attempts?.get(WaterCodeTaskState.Action.ACQUIRE_CODE))
        assertEquals(
            WaterCodeTaskState.Submission.SUBMITTED,
            state.recordSubmission(taskId, WaterCodeTaskState.Action.ACQUIRE_CODE),
        )
    }

    @Test
    fun expiryAtDeadlineUsesTimeoutResultNotSilentSuccess() {
        val taskId = launched(autoTapAcquire = false)
        assertTrue(state.confirmStep(taskId, WaterCodeTaskState.Step.CODE_PAGE))
        clock.advance(WaterCodeTaskState.DEFAULT_TIMEOUT_MS - 100L)
        val result = state.completeSuccess(taskId, WaterCodeTaskState.Outcome.PAGE_REACHED)
        assertEquals(WaterCodeTaskState.Status.TIMEOUT, result?.status)
        assertEquals(WaterCodeTaskState.Step.CODE_PAGE, result?.step)
        assertFalse(state.isActive())
    }

    @Test
    fun linkCaptureExpiryDuringReturnPreservesPendingClipboardRead() {
        val capture = WaterLinkCaptureState { clock.now }
        val snap = capture.start("cn.com.yunma.school.app")
        assertTrue(capture.markEnteredTarget(snap.sessionId))
        assertTrue(capture.markReturningToApp(snap.sessionId))
        clock.advance(WaterLinkCaptureState.TOTAL_TIMEOUT_MS + 1_000L)
        // 已经复制完链接正在切回阶段，跨过总时限时不得把 pendingClipboardRead 判失败丢弃。
        assertFalse(capture.expireIfDue())
        assertTrue(capture.hasPendingClipboardRead())
        assertEquals(WaterLinkCaptureState.Phase.IDLE, capture.currentPhase())
    }

    @Test
    fun resetClearsActiveTaskAndLatestResult() {
        val taskId = launched(autoTapAcquire = false)
        state.reset()
        assertFalse(state.isActive())
        assertEquals("unknown_task", state.query(taskId)["status"])
        assertEquals("NONE", state.query(taskId)["step"])
        assertNull(state.latestResult())
    }

    @Test
    fun linkCaptureFullHappyPathPreservesPendingClipboardFlag() {
        val capture = WaterLinkCaptureState { clock.now }
        assertEquals(WaterLinkCaptureState.Phase.IDLE, capture.currentPhase())
        val snap = capture.start("cn.com.yunma.school.app")
        assertEquals(WaterLinkCaptureState.Phase.LAUNCHING_YXY, snap.phase)
        assertTrue(capture.markEnteredTarget(snap.sessionId))
        assertEquals(WaterLinkCaptureState.Phase.SKIPPING_SPLASH, capture.currentPhase())
        assertTrue(capture.advance(WaterLinkCaptureState.Phase.FINDING_WATER_ENTRY, snap.sessionId))
        assertTrue(capture.recordAction(WaterLinkCaptureState.Phase.FINDING_WATER_ENTRY, snap.sessionId))
        assertTrue(capture.advance(WaterLinkCaptureState.Phase.WAITING_WATER_HOME, snap.sessionId))
        assertTrue(capture.advance(WaterLinkCaptureState.Phase.OPENING_MORE_MENU, snap.sessionId))
        assertTrue(capture.advance(WaterLinkCaptureState.Phase.CLICKING_COPY_LINK, snap.sessionId))
        assertTrue(capture.markReturningToApp(snap.sessionId))
        assertTrue(capture.hasPendingClipboardRead())
        assertTrue(capture.finishReturnComplete(snap.sessionId))
        assertEquals(WaterLinkCaptureState.Phase.IDLE, capture.currentPhase())
        assertTrue(capture.hasPendingClipboardRead())
        assertTrue(capture.consumePendingClipboardRead())
        assertFalse(capture.consumePendingClipboardRead())
    }

    @Test
    fun linkCaptureTimeoutRecordsSanitizedPhaseReason() {
        val capture = WaterLinkCaptureState { clock.now }
        val snap = capture.start("cn.com.yunma.school.app")
        assertEquals(20_000L, snap.deadlineAtMs - snap.startedAtMs)
        assertTrue(capture.markEnteredTarget(snap.sessionId))
        assertTrue(capture.advance(WaterLinkCaptureState.Phase.CLICKING_COPY_LINK, snap.sessionId))
        clock.advance(19_999L)
        assertFalse(capture.expireIfDue())
        clock.advance(1L)
        assertTrue(capture.expireIfDue())
        assertEquals(WaterLinkCaptureState.Phase.IDLE, capture.currentPhase())
        assertFalse(capture.hasPendingClipboardRead())
        val failure = capture.consumeLastFailure()
        assertNotNull(failure)
        assertEquals("timeout_at_copy_link", failure?.first)
        assertEquals(WaterLinkCaptureState.Phase.CLICKING_COPY_LINK, failure?.second)
        assertNull(capture.consumeLastFailure())
    }

    @Test
    fun linkCaptureUserLeftAppAndThrottlingWork() {
        val capture = WaterLinkCaptureState { clock.now }
        val snap = capture.start("cn.com.yunma.school.app")
        assertTrue(capture.markEnteredTarget(snap.sessionId))
        assertTrue(capture.advance(WaterLinkCaptureState.Phase.FINDING_WATER_ENTRY, snap.sessionId))
        assertTrue(capture.recordAction(WaterLinkCaptureState.Phase.FINDING_WATER_ENTRY, snap.sessionId))
        assertFalse(capture.canSubmitAction(WaterLinkCaptureState.Phase.FINDING_WATER_ENTRY, snap.sessionId))
        clock.advance(WaterLinkCaptureState.RETRY_INTERVAL_MS)
        assertTrue(capture.canSubmitAction(WaterLinkCaptureState.Phase.FINDING_WATER_ENTRY, snap.sessionId))
        assertTrue(capture.fail("user_left_app", snap.sessionId))
        assertEquals(WaterLinkCaptureState.Phase.IDLE, capture.currentPhase())
        assertEquals("user_left_app", capture.consumeLastFailure()?.first)
    }
}

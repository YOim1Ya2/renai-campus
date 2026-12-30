package io.github.yoim1ya2.renaicampus.reminder

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class ClassReminderStyleHelperTest {

    @Test
    fun brandAccentUsesUnifiedWarmPaperEmeraldInLightAndDarkModes() {
        assertEquals(0xFF157A4B.toInt(), ClassReminderStyleHelper.resolveAccentColor(isDark = false))
        assertEquals(0xFF34D399.toInt(), ClassReminderStyleHelper.resolveAccentColor(isDark = true))
    }

    @Test
    fun subTextIsolatesTestPreviewFromCountdownPill() {
        assertNull(ClassReminderStyleHelper.resolveSubText(isTest = false))
        assertEquals("测试预览", ClassReminderStyleHelper.resolveSubText(isTest = true))
        assertEquals("%s 后", ClassReminderStyleHelper.COLLAPSED_COUNTDOWN_FORMAT)
        assertEquals("%s 后上课", ClassReminderStyleHelper.EXPANDED_COUNTDOWN_FORMAT)
    }

    @Test
    fun countdownBaseAndAutoExpireTimeoutComputeAccurately() {
        val nowWall = 1_700_000_000_000L
        val nowElapsed = 500_000L
        val classStart = nowWall + 15 * 60_000L

        val remaining = ClassReminderStyleHelper.resolveRemainingMillis(
            classStartMillis = classStart,
            nowWallMillis = nowWall,
            leadMinutes = 15,
        )
        assertEquals(15 * 60_000L, remaining)
        assertEquals(
            nowElapsed + 15 * 60_000L,
            ClassReminderStyleHelper.resolveChronometerBase(remaining, nowElapsed),
        )
        assertEquals(
            20 * 60_000L,
            ClassReminderStyleHelper.resolveTimeoutAfterMillis(remaining),
        )

        // Past start clamps remaining to 0 and keeps a 5-minute post-start window.
        val overdueRemaining = ClassReminderStyleHelper.resolveRemainingMillis(
            classStartMillis = nowWall - 10_000L,
            nowWallMillis = nowWall,
            leadMinutes = 15,
        )
        assertEquals(0L, overdueRemaining)
        assertEquals(
            5 * 60_000L,
            ClassReminderStyleHelper.resolveTimeoutAfterMillis(overdueRemaining),
        )

        // Null start falls back to sanitized leadMinutes.
        assertEquals(
            15 * 60_000L,
            ClassReminderStyleHelper.resolveRemainingMillis(null, nowWall, leadMinutes = 99),
        )
    }

    @Test
    fun metaLinePrioritizesRoomAndFormatsFallbackBodyCleanly() {
        assertEquals(
            "教学楼 A201 · 08:00-09:35",
            ClassReminderStyleHelper.formatMetaLine(room = "教学楼 A201", timeText = "08:00-09:35"),
        )
        assertEquals(
            "08:00-09:35",
            ClassReminderStyleHelper.formatMetaLine(room = "  ", timeText = "08:00-09:35"),
        )
        assertEquals(
            "操场",
            ClassReminderStyleHelper.formatMetaLine(room = "操场", timeText = ""),
        )
        assertEquals(
            "",
            ClassReminderStyleHelper.formatMetaLine(room = " ", timeText = " "),
        )

        assertEquals(
            "教学楼 A201 · 08:00-09:35 · 张明 老师",
            ClassReminderStyleHelper.formatFallbackBody(
                room = "教学楼 A201",
                timeText = "08:00-09:35",
                teacher = "张明",
            ),
        )
        assertEquals(
            "教学楼 A201 · 08:00-09:35",
            ClassReminderStyleHelper.formatFallbackBody(
                room = "教学楼 A201",
                timeText = "08:00-09:35",
                teacher = "  ",
            ),
        )

        assertEquals(
            "高等数学 · 15分钟后上课",
            ClassReminderStyleHelper.formatFallbackTitle("高等数学", 15, isTest = false),
        )
        assertEquals(
            "测试 · 高等数学 · 5分钟后上课",
            ClassReminderStyleHelper.formatFallbackTitle("高等数学", 5, isTest = true),
        )
    }

    @Test
    fun sectionAndTeacherLabelsAvoidDuplicationAndAwkwardSuffixes() {
        assertEquals(
            "第 1-2 节",
            ClassReminderStyleHelper.formatSectionLabel("1-2", start = 1, end = 2, displayTimeRange = "08:00-09:35"),
        )
        assertEquals(
            "第 3 节",
            ClassReminderStyleHelper.formatSectionLabel("", start = 3, end = 3, displayTimeRange = "09:50-10:30"),
        )
        assertEquals(
            "第1-2节",
            ClassReminderStyleHelper.formatSectionLabel("1-2节", start = 0, end = 0, displayTimeRange = "08:00-09:35"),
        )
        assertEquals(
            "",
            ClassReminderStyleHelper.formatSectionLabel("1-2节", start = 1, end = 2, displayTimeRange = "第1-2节"),
        )

        assertEquals("张明 老师", ClassReminderStyleHelper.formatTeacherLabel("张明"))
        assertEquals("王教授", ClassReminderStyleHelper.formatTeacherLabel("王教授"))
        assertEquals("李老师", ClassReminderStyleHelper.formatTeacherLabel("李老师"))
        assertEquals("张三,李四", ClassReminderStyleHelper.formatTeacherLabel("张三,李四"))
        assertEquals("张三 李四", ClassReminderStyleHelper.formatTeacherLabel("张三 李四"))
        assertEquals("", ClassReminderStyleHelper.formatTeacherLabel("   "))
    }
}

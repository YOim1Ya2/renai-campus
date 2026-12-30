package io.github.yoim1ya2.renaicampus.reminder

import io.github.yoim1ya2.renaicampus.widget.TodayScheduleWidgetHelper
import org.junit.Assert.assertEquals
import org.junit.Test

class ClassReminderStyleHelperTest {

    @Test
    fun coursePaletteHashAndColorsStayAlignedWithTimetablePalette() {
        val samples = listOf("高等数学", "大学英语", "数据结构与算法", "Linear Algebra", "  体育  ")
        for (sample in samples) {
            assertEquals(
                TodayScheduleWidgetHelper.courseColorIndex(sample),
                ClassReminderStyleHelper.courseColorIndex(sample),
            )
            assertEquals(
                TodayScheduleWidgetHelper.resolveCourseColor(sample, null, isDark = false),
                ClassReminderStyleHelper.resolveAccentColor(sample, isDark = false),
            )
            assertEquals(
                TodayScheduleWidgetHelper.resolveCourseColor(sample, null, isDark = true),
                ClassReminderStyleHelper.resolveAccentColor(sample, isDark = true),
            )
        }
    }

    @Test
    fun customViewLabelsAndMetaLinesFormatWithoutStraySeparators() {
        assertEquals("15分钟后", ClassReminderStyleHelper.formatCollapsedPill(15, isTest = false))
        assertEquals("测试 · 20分钟后", ClassReminderStyleHelper.formatCollapsedPill(20, isTest = true))

        assertEquals("15 分钟后上课", ClassReminderStyleHelper.formatExpandedLeadLabel(15, isTest = false))
        assertEquals("测试 · 10 分钟后上课", ClassReminderStyleHelper.formatExpandedLeadLabel(10, isTest = true))

        assertEquals(
            "08:00-09:35 · 教学楼 A201",
            ClassReminderStyleHelper.formatMetaLine("08:00-09:35", "教学楼 A201"),
        )
        assertEquals("08:00-09:35", ClassReminderStyleHelper.formatMetaLine("08:00-09:35", "  "))
        assertEquals("操场", ClassReminderStyleHelper.formatMetaLine("", "操场"))
        assertEquals("", ClassReminderStyleHelper.formatMetaLine(" ", " "))

        assertEquals(
            "高等数学 · 15分钟后上课",
            ClassReminderStyleHelper.formatFallbackTitle("高等数学", 15, isTest = false),
        )
        assertEquals(
            "测试 · 高等数学 · 5分钟后上课",
            ClassReminderStyleHelper.formatFallbackTitle("高等数学", 5, isTest = true),
        )
    }
}

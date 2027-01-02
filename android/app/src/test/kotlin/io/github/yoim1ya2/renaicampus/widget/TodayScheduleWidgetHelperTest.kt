package io.github.yoim1ya2.renaicampus.widget

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.LocalDate
import java.time.ZoneId
import java.time.ZonedDateTime

class TodayScheduleWidgetHelperTest {

    @Test
    fun computeWeekHandlesNormalPreTermAndPostTermBoundaries() {
        // 2026-09-09 is Wednesday; Monday of that week is 2026-09-07.
        val semesterStart = LocalDate.of(2026, 9, 9)

        assertEquals(1, TodayScheduleWidgetHelper.computeWeek(semesterStart, LocalDate.of(2026, 9, 7), 99))
        assertEquals(1, TodayScheduleWidgetHelper.computeWeek(semesterStart, LocalDate.of(2026, 9, 13), 99))
        assertEquals(2, TodayScheduleWidgetHelper.computeWeek(semesterStart, LocalDate.of(2026, 9, 14), 99))
        assertEquals(0, TodayScheduleWidgetHelper.computeWeek(semesterStart, LocalDate.of(2026, 9, 6), 99))
        assertEquals(-1, TodayScheduleWidgetHelper.computeWeek(semesterStart, LocalDate.of(2026, 8, 30), 99))
        assertEquals(21, TodayScheduleWidgetHelper.computeWeek(semesterStart, LocalDate.of(2027, 1, 25), 99))
        assertEquals(5, TodayScheduleWidgetHelper.computeWeek(null, LocalDate.of(2026, 9, 14), 5))
    }

    @Test
    fun filterAndSortCoursesFiltersDayWeeksAndSortsByStartThenEnd() {
        val courses = listOf(
            WidgetCourse(name = "晚课", day = 2, start = 9, end = 10, weeks = listOf(3)),
            WidgetCourse(name = "下午长课", day = 2, start = 5, end = 8, weeks = emptyList()),
            WidgetCourse(name = "下午短课", day = 2, start = 5, end = 6, weeks = listOf(3, 4)),
            WidgetCourse(name = "早八", day = 2, start = 1, end = 2, weeks = listOf(1, 2, 3)),
            WidgetCourse(name = "他周课", day = 2, start = 3, end = 4, weeks = listOf(1, 2)),
            WidgetCourse(name = "他日课", day = 3, start = 1, end = 2, weeks = listOf(3)),
            WidgetCourse(name = "   ", day = 2, start = 1, end = 2, weeks = listOf(3)),
        )

        val sorted = TodayScheduleWidgetHelper.filterAndSortCourses(
            courses = courses,
            targetDayOfWeek = 2,
            targetWeek = 3,
        )

        assertEquals(
            listOf("早八", "下午短课", "下午长课", "晚课"),
            sorted.map { it.name },
        )
    }

    @Test
    fun courseHashAndPaletteMatchFlutterAlgorithmExactly() {
        // Recompute Dart's UTF-16 hash: (hash * 31 + unit) & 0x7fffffff % 8
        fun expectedDartIndex(name: String): Int {
            var h = 0L
            for (ch in name.trim()) {
                h = (h * 31L + ch.code.toLong()) and 0x7fffffffL
            }
            return (h % 8L).toInt()
        }

        val samples = listOf("高等数学", "大学英语", "数据结构与算法", "Linear Algebra", "  体育  ")
        for (sample in samples) {
            val idx = TodayScheduleWidgetHelper.courseColorIndex(sample)
            assertEquals("Hash mismatch for $sample", expectedDartIndex(sample), idx)
            assertEquals(
                TodayScheduleWidgetHelper.COURSE_PALETTE[idx].stripe,
                TodayScheduleWidgetHelper.resolveCourseColor(sample, null, isDark = false),
            )
            assertEquals(
                TodayScheduleWidgetHelper.COURSE_PALETTE[idx].darkStripe,
                TodayScheduleWidgetHelper.resolveCourseColor(sample, null, isDark = true),
            )
        }

        // Custom color matching palette maps light->dark cleanly.
        val emeraldLight = 0xFF15803D.toInt()
        val emeraldDark = 0xFF34D399.toInt()
        assertEquals(
            emeraldLight,
            TodayScheduleWidgetHelper.resolveCourseColor("任意课", emeraldLight, isDark = false),
        )
        assertEquals(
            emeraldDark,
            TodayScheduleWidgetHelper.resolveCourseColor("任意课", emeraldLight, isDark = true),
        )

        // Custom color outside palette passes through unchanged.
        val customColor = 0xFF123456.toInt()
        assertEquals(
            customColor,
            TodayScheduleWidgetHelper.resolveCourseColor("任意课", customColor, isDark = true),
        )
    }

    @Test
    fun resolveEffectiveOffsetResetsOnDayChangeAndClampsSameDay() {
        val today = LocalDate.of(2026, 9, 10).toEpochDay()
        val yesterday = LocalDate.of(2026, 9, 9).toEpochDay()

        assertEquals(2, TodayScheduleWidgetHelper.resolveEffectiveOffset(2, today, today))
        assertEquals(-3, TodayScheduleWidgetHelper.resolveEffectiveOffset(-3, today, today))
        assertEquals(
            TodayScheduleWidgetHelper.MAX_OFFSET_DAYS,
            TodayScheduleWidgetHelper.resolveEffectiveOffset(999, today, today),
        )
        // Crossing midnight resets stale offset back to 0.
        assertEquals(0, TodayScheduleWidgetHelper.resolveEffectiveOffset(2, yesterday, today))
        assertEquals(0, TodayScheduleWidgetHelper.resolveEffectiveOffset(-1, null, today))
    }

    @Test
    fun resolveThemeIsDarkHonorsThreeModesAndLegacyFallback() {
        assertTrue(TodayScheduleWidgetHelper.resolveThemeIsDark("dark", false, false))
        assertFalse(TodayScheduleWidgetHelper.resolveThemeIsDark("light", true, true))
        assertTrue(TodayScheduleWidgetHelper.resolveThemeIsDark("system", false, true))
        assertFalse(TodayScheduleWidgetHelper.resolveThemeIsDark("system", true, false))
        assertTrue(TodayScheduleWidgetHelper.resolveThemeIsDark(null, true, false))
        assertFalse(TodayScheduleWidgetHelper.resolveThemeIsDark(null, false, true))
        assertTrue(TodayScheduleWidgetHelper.resolveThemeIsDark(null, null, true))
    }

    @Test
    fun requestCodesAreUniqueAcrossWidgetIdsAndActions() {
        val codes = mutableSetOf<Int>()
        for (widgetId in listOf(1, 2, 15, 42)) {
            for (actionIdx in 0..4) {
                val code = TodayScheduleWidgetHelper.requestCodeFor(widgetId, actionIdx)
                assertTrue("Duplicate requestCode $code", codes.add(code))
            }
        }
        assertNotEquals(
            TodayScheduleWidgetHelper.requestCodeFor(1, TodayScheduleWidgetHelper.ACTION_INDEX_PREV),
            TodayScheduleWidgetHelper.requestCodeFor(2, TodayScheduleWidgetHelper.ACTION_INDEX_PREV),
        )
    }

    @Test
    fun maxVisibleCoursesAndMidnightTriggerBehaveExpectedly() {
        assertEquals(2, TodayScheduleWidgetHelper.maxVisibleCoursesForHeight(0))
        assertEquals(1, TodayScheduleWidgetHelper.maxVisibleCoursesForHeight(50))
        assertEquals(1, TodayScheduleWidgetHelper.maxVisibleCoursesForHeight(85))
        assertEquals(2, TodayScheduleWidgetHelper.maxVisibleCoursesForHeight(110))
        assertEquals(3, TodayScheduleWidgetHelper.maxVisibleCoursesForHeight(140))
        assertEquals(4, TodayScheduleWidgetHelper.maxVisibleCoursesForHeight(180))

        val zone = ZoneId.of("Asia/Shanghai")
        val now = ZonedDateTime.of(2026, 9, 10, 23, 50, 0, 0, zone)
        val expected = ZonedDateTime.of(2026, 9, 11, 0, 0, 5, 0, zone).toInstant().toEpochMilli()
        assertEquals(expected, TodayScheduleWidgetHelper.nextMidnightTriggerAtMillis(now))
    }
}

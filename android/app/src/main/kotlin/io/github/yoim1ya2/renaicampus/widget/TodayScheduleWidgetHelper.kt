package io.github.yoim1ya2.renaicampus.widget

import java.time.DayOfWeek
import java.time.LocalDate
import java.time.ZonedDateTime
import java.time.temporal.ChronoUnit
import java.time.temporal.TemporalAdjusters

internal data class WidgetCourse(
    val name: String,
    val room: String = "",
    val teacher: String = "",
    val day: Int,
    val start: Int,
    val end: Int,
    val section: String = "",
    val time: String = "",
    val timeRange: String = "",
    val weeks: List<Int> = emptyList(),
    val colorValue: Int? = null,
)

internal data class CoursePaletteEntry(
    val stripe: Int,
    val darkStripe: Int,
)

/**
 * Pure Kotlin helper for schedule widget date calculation, sorting, color
 * resolution (kept 100% aligned with Flutter's `week_grid_layout.dart`),
 * theme resolution, and PendingIntent requestCode isolation.
 */
internal object TodayScheduleWidgetHelper {
    const val MAX_OFFSET_DAYS = 365

    const val ACTION_INDEX_OPEN = 0
    const val ACTION_INDEX_PREV = 1
    const val ACTION_INDEX_NEXT = 2
    const val ACTION_INDEX_TODAY = 3
    const val ACTION_INDEX_REFRESH = 4

    private val WEEKDAY_SHORT = arrayOf("周一", "周二", "周三", "周四", "周五", "周六", "周日")

    // Exact 8-color table from lib/features/schedule/week_grid_layout.dart.
    val COURSE_PALETTE: List<CoursePaletteEntry> = listOf(
        CoursePaletteEntry(stripe = 0xFF2563EB.toInt(), darkStripe = 0xFF60A5FA.toInt()),
        CoursePaletteEntry(stripe = 0xFF15803D.toInt(), darkStripe = 0xFF34D399.toInt()),
        CoursePaletteEntry(stripe = 0xFFB45309.toInt(), darkStripe = 0xFFFBBF24.toInt()),
        CoursePaletteEntry(stripe = 0xFF7C3AED.toInt(), darkStripe = 0xFFA78BFA.toInt()),
        CoursePaletteEntry(stripe = 0xFFE11D48.toInt(), darkStripe = 0xFFFB7185.toInt()),
        CoursePaletteEntry(stripe = 0xFF0F766E.toInt(), darkStripe = 0xFF2DD4BF.toInt()),
        CoursePaletteEntry(stripe = 0xFFC2410C.toInt(), darkStripe = 0xFFFB923C.toInt()),
        CoursePaletteEntry(stripe = 0xFFA21CAF.toInt(), darkStripe = 0xFFE879F9.toInt()),
    )

    fun courseColorIndex(name: String): Int {
        var hash = 0L
        for (ch in name.trim()) {
            hash = (hash * 31L + ch.code.toLong()) and 0x7fffffffL
        }
        return (hash % COURSE_PALETTE.size).toInt()
    }

    fun resolveCourseColor(name: String, colorValue: Int?, isDark: Boolean): Int {
        if (colorValue != null) {
            val matched = COURSE_PALETTE.firstOrNull { it.stripe == colorValue }
            if (matched != null) {
                return if (isDark) matched.darkStripe else matched.stripe
            }
            return colorValue
        }
        val entry = COURSE_PALETTE[courseColorIndex(name)]
        return if (isDark) entry.darkStripe else entry.stripe
    }

    fun computeWeek(semesterStart: LocalDate?, targetDate: LocalDate, fallbackWeek: Int): Int {
        if (semesterStart == null) return fallbackWeek
        val startMonday = semesterStart.with(TemporalAdjusters.previousOrSame(DayOfWeek.MONDAY))
        return Math.floorDiv(ChronoUnit.DAYS.between(startMonday, targetDate), 7L).toInt() + 1
    }

    fun resolveEffectiveOffset(
        savedOffset: Int,
        anchorEpochDay: Long?,
        todayEpochDay: Long,
    ): Int {
        if (anchorEpochDay == null || anchorEpochDay != todayEpochDay) {
            return 0
        }
        return savedOffset.coerceIn(-MAX_OFFSET_DAYS, MAX_OFFSET_DAYS)
    }

    fun filterAndSortCourses(
        courses: List<WidgetCourse>,
        targetDayOfWeek: Int,
        targetWeek: Int,
    ): List<WidgetCourse> {
        return courses
            .asSequence()
            .filter { course ->
                course.name.isNotBlank() &&
                    course.day == targetDayOfWeek &&
                    (course.weeks.isEmpty() || targetWeek in course.weeks)
            }
            .sortedWith(compareBy<WidgetCourse>({ it.start }, { it.end }, { it.name }))
            .toList()
    }

    fun resolveThemeIsDark(
        themeModeRaw: String?,
        legacyDarkMode: Boolean?,
        systemIsDark: Boolean,
    ): Boolean {
        return when (themeModeRaw) {
            "dark" -> true
            "light" -> false
            "system" -> systemIsDark
            else -> legacyDarkMode ?: systemIsDark
        }
    }

    fun maxVisibleCoursesForHeight(minHeightDp: Int): Int {
        if (minHeightDp <= 0) return 2
        return when {
            minHeightDp < 90 -> 1
            minHeightDp < 130 -> 2
            minHeightDp < 170 -> 3
            else -> 4
        }
    }

    fun formatDisplayTime(course: WidgetCourse): String {
        return course.timeRange.trim()
            .ifEmpty { course.time.trim() }
            .ifEmpty { course.section.trim() }
    }

    fun formatHeading(
        today: LocalDate,
        targetDate: LocalDate,
        week: Int?,
        maxWeek: Int,
    ): String {
        val offset = ChronoUnit.DAYS.between(today, targetDate)
        val dayLabel = when (offset) {
            0L -> "今天"
            1L -> "明天"
            -1L -> "昨天"
            else -> "${targetDate.monthValue}/${targetDate.dayOfMonth}"
        }
        val weekday = WEEKDAY_SHORT[(targetDate.dayOfWeek.value - 1).coerceIn(0, 6)]
        val weekLabel = when {
            week == null -> ""
            week in 1..maxWeek -> "第${week}周"
            else -> "非教学周"
        }
        return if (weekLabel.isNotEmpty()) {
            "$dayLabel · $weekday · $weekLabel"
        } else {
            "$dayLabel · $weekday"
        }
    }

    fun emptyMessageForDay(offsetDays: Int): String {
        return when (offsetDays) {
            0 -> "今日无课，好好休息"
            1 -> "明天无课，好好休息"
            -1 -> "昨天无课"
            else -> "当日无课，好好休息"
        }
    }

    fun requestCodeFor(appWidgetId: Int, actionIndex: Int): Int {
        return (appWidgetId * 16) + (actionIndex and 0x0F)
    }

    fun nextMidnightTriggerAtMillis(now: ZonedDateTime): Long {
        return now.toLocalDate()
            .plusDays(1)
            .atTime(0, 0, 5)
            .atZone(now.zone)
            .toInstant()
            .toEpochMilli()
    }
}

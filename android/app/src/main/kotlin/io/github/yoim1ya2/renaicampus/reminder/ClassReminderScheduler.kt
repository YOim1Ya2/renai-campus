package io.github.yoim1ya2.renaicampus.reminder

import io.github.yoim1ya2.renaicampus.widget.TodayScheduleWidgetHelper
import java.time.Instant
import java.time.LocalDate
import java.time.LocalTime
import java.time.ZonedDateTime
import java.time.format.DateTimeFormatter
import java.time.temporal.ChronoUnit

internal data class ReminderCourse(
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
)

internal data class ScheduleProjection(
    val synced: Boolean,
    val semesterStart: LocalDate?,
    val fallbackWeek: Int,
    val maxWeek: Int,
    val courses: List<ReminderCourse>,
)

internal data class ReminderCourseEvent(
    val date: LocalDate,
    val course: ReminderCourse,
    val classStartMillis: Long,
    val triggerAtMillis: Long,
    val dedupKey: String,
    val displayTimeRange: String,
)

internal data class NextSchedulePlan(
    val triggerAtMillis: Long,
    val isFallbackCheck: Boolean,
    val events: List<ReminderCourseEvent>,
)

/**
 * Pure Kotlin class reminder scheduler.
 *
 * Computes upcoming reminders over a 14-day horizon from the persisted schedule
 * projection (`HomeWidgetPreferences` / `today_schedule_json`), handling
 * odd/even weeks, custom course edits, missing `timeRange` fallback, concurrent
 * courses, deduplication, and next-day `00:05` fallback checks.
 */
internal object ClassReminderScheduler {
    const val DEFAULT_LEAD_MINUTES = 15
    const val SCAN_DAYS = 14
    const val DEFAULT_EARLY_WINDOW_MILLIS = 30_000L
    const val DEDUP_RETENTION_MILLIS = 2L * 24L * 60L * 60L * 1000L
    const val TEST_NOTIFICATION_ID = 29999

    val ALLOWED_LEAD_MINUTES: Set<Int> = setOf(5, 10, 15, 20, 30)

    const val MODE_SOUND_VIBRATE = "sound_vibrate"
    const val MODE_VIBRATE_ONLY = "vibrate_only"
    const val MODE_SILENT = "silent"

    val ALLOWED_ALERT_MODES: Set<String> = setOf(
        MODE_SOUND_VIBRATE,
        MODE_VIBRATE_ONLY,
        MODE_SILENT,
    )

    // Exact default Tianjin Renai College timetable slots aligned with lib/core/slots.dart.
    val DEFAULT_SECTION_START_TIMES: Map<Int, LocalTime> = mapOf(
        1 to LocalTime.of(8, 0),
        2 to LocalTime.of(8, 50),
        3 to LocalTime.of(9, 50),
        4 to LocalTime.of(10, 35),
        5 to LocalTime.of(14, 0),
        6 to LocalTime.of(14, 50),
        7 to LocalTime.of(15, 45),
        8 to LocalTime.of(16, 35),
        9 to LocalTime.of(18, 30),
        10 to LocalTime.of(19, 30),
        11 to LocalTime.of(20, 30),
        12 to LocalTime.of(21, 15),
    )

    private val WEEKDAY_SHORT = arrayOf("周一", "周二", "周三", "周四", "周五", "周六", "周日")
    private val HH_MM_FORMATTER: DateTimeFormatter = DateTimeFormatter.ofPattern("HH:mm")
    private val TIME_PATTERN = Regex("""^(\d{1,2}):(\d{2})$""")

    fun sanitizeLeadMinutes(raw: Int): Int {
        return if (raw in ALLOWED_LEAD_MINUTES) raw else DEFAULT_LEAD_MINUTES
    }

    fun sanitizeAlertMode(raw: String?): String {
        return if (raw != null && raw in ALLOWED_ALERT_MODES) raw else MODE_SOUND_VIBRATE
    }

    fun dedupKey(date: LocalDate, start: Int, courseName: String): String {
        return "$date|$start|${courseName.trim()}"
    }

    fun notificationIdFor(dedupKey: String): Int {
        var hash = 0
        for (ch in dedupKey) {
            hash = hash * 31 + ch.code
        }
        return 30_000 + ((hash and 0x7fffffff) % 50_000)
    }

    fun parseClockTime(raw: String): LocalTime? {
        val trimmed = raw.trim()
        if (trimmed.isEmpty()) return null
        val match = TIME_PATTERN.matchEntire(trimmed) ?: return null
        val hour = match.groupValues[1].toIntOrNull() ?: return null
        val minute = match.groupValues[2].toIntOrNull() ?: return null
        if (hour !in 0..23 || minute !in 0..59) return null
        return LocalTime.of(hour, minute)
    }

    fun resolveStartTime(course: ReminderCourse): LocalTime? {
        val range = course.timeRange.trim()
        if (range.isNotEmpty()) {
            val startPart = range.split('-', '–', '—', limit = 2).firstOrNull()?.trim().orEmpty()
            parseClockTime(startPart)?.let { return it }
        }
        val directTime = course.time.trim()
        if (directTime.isNotEmpty()) {
            val startPart = directTime.split('-', '–', '—', limit = 2).firstOrNull()?.trim().orEmpty()
            parseClockTime(startPart)?.let { return it }
        }
        return DEFAULT_SECTION_START_TIMES[course.start]
    }

    fun formatDisplayTimeRange(course: ReminderCourse): String {
        val range = course.timeRange.trim()
        if (range.isNotEmpty()) return range
        val section = course.section.trim()
        if (section.isNotEmpty()) {
            return if (section.contains("节")) section else "第${section}节"
        }
        if (course.start > 0 && course.end >= course.start) {
            return if (course.start == course.end) {
                "第${course.start}节"
            } else {
                "第${course.start}-${course.end}节"
            }
        }
        return course.time.trim()
    }

    fun formatNotificationTitle(leadMinutes: Int, courseName: String): String {
        return "${sanitizeLeadMinutes(leadMinutes)}分钟后上课 · ${courseName.trim()}"
    }

    fun formatNotificationBody(course: ReminderCourse): String {
        val timePart = formatDisplayTimeRange(course)
        val roomPart = course.room.trim()
        return when {
            timePart.isNotEmpty() && roomPart.isNotEmpty() -> "$timePart · $roomPart"
            timePart.isNotEmpty() -> timePart
            else -> roomPart
        }
    }

    fun formatPreviewTime(triggerAtMillis: Long, now: ZonedDateTime): String {
        val triggerZdt = Instant.ofEpochMilli(triggerAtMillis).atZone(now.zone)
        val dayDiff = ChronoUnit.DAYS.between(now.toLocalDate(), triggerZdt.toLocalDate())
        val clock = triggerZdt.toLocalTime().format(HH_MM_FORMATTER)
        return when (dayDiff) {
            0L -> "今天 $clock"
            1L -> "明天 $clock"
            2L -> "后天 $clock"
            else -> {
                val weekday = WEEKDAY_SHORT[(triggerZdt.dayOfWeek.value - 1).coerceIn(0, 6)]
                "${triggerZdt.monthValue}月${triggerZdt.dayOfMonth}日 $weekday $clock"
            }
        }
    }

    fun nextFallbackCheckMillis(now: ZonedDateTime): Long {
        return now.toLocalDate()
            .plusDays(1)
            .atTime(0, 5, 0)
            .atZone(now.zone)
            .toInstant()
            .toEpochMilli()
    }

    fun pruneExpiredSentRecords(
        records: Map<String, Long>,
        nowMillis: Long,
        retentionMillis: Long = DEDUP_RETENTION_MILLIS,
    ): Map<String, Long> {
        val cutoff = nowMillis - retentionMillis
        return records.filterValues { sentAt -> sentAt >= cutoff }
    }

    /**
     * Returns all unsent course reminders whose trigger time has arrived
     * (within `earlyWindowMillis` early tolerance) and whose class has not yet
     * started.
     */
    fun findDueEvents(
        projection: ScheduleProjection,
        now: ZonedDateTime,
        leadMinutes: Int,
        sentKeys: Set<String>,
        earlyWindowMillis: Long = DEFAULT_EARLY_WINDOW_MILLIS,
    ): List<ReminderCourseEvent> {
        if (!projection.synced || projection.courses.isEmpty()) return emptyList()
        val effectiveLead = sanitizeLeadMinutes(leadMinutes)
        val nowMillis = now.toInstant().toEpochMilli()
        val today = now.toLocalDate()
        val due = mutableListOf<ReminderCourseEvent>()

        // Check today and tomorrow (in case a 00:00-00:30 edge case crosses midnight).
        for (dayOffset in 0..1) {
            val targetDate = today.plusDays(dayOffset.toLong())
            for (event in buildEventsForDate(projection, targetDate, now, effectiveLead)) {
                if (event.dedupKey in sentKeys) continue
                val triggerReached = event.triggerAtMillis <= nowMillis + earlyWindowMillis
                val beforeClassStart = nowMillis < event.classStartMillis
                if (triggerReached && beforeClassStart) {
                    due.add(event)
                }
            }
        }

        return due.sortedWith(
            compareBy<ReminderCourseEvent>(
                { it.triggerAtMillis },
                { it.course.start },
                { it.course.end },
                { it.course.name },
            ),
        )
    }

    /**
     * Computes the next reminder alarm plan over the upcoming 14 days.
     *
     * If multiple courses share the exact earliest trigger timestamp, all of
     * them are returned together so they can be dispatched without overwriting
     * one another. If no reminder exists in the next 14 days, returns a
     * lightweight fallback alarm at `00:05` the next day.
     */
    fun computeNextPlan(
        projection: ScheduleProjection,
        now: ZonedDateTime,
        leadMinutes: Int,
        sentKeys: Set<String>,
    ): NextSchedulePlan {
        val fallbackMillis = nextFallbackCheckMillis(now)
        if (!projection.synced || projection.courses.isEmpty()) {
            return NextSchedulePlan(
                triggerAtMillis = fallbackMillis,
                isFallbackCheck = true,
                events = emptyList(),
            )
        }

        val effectiveLead = sanitizeLeadMinutes(leadMinutes)
        val nowMillis = now.toInstant().toEpochMilli()
        val horizonEndMillis = nowMillis + SCAN_DAYS.toLong() * 24L * 60L * 60L * 1000L
        val today = now.toLocalDate()

        var earliestTrigger: Long? = null
        val earliestEvents = mutableListOf<ReminderCourseEvent>()

        for (dayOffset in 0..SCAN_DAYS) {
            val targetDate = today.plusDays(dayOffset.toLong())
            val dayEvents = buildEventsForDate(projection, targetDate, now, effectiveLead)
            for (event in dayEvents) {
                if (event.dedupKey in sentKeys) continue
                if (event.triggerAtMillis <= nowMillis) continue
                if (event.classStartMillis > horizonEndMillis) continue

                val currentEarliest = earliestTrigger
                when {
                    currentEarliest == null || event.triggerAtMillis < currentEarliest -> {
                        earliestTrigger = event.triggerAtMillis
                        earliestEvents.clear()
                        earliestEvents.add(event)
                    }
                    event.triggerAtMillis == currentEarliest -> {
                        earliestEvents.add(event)
                    }
                }
            }
            // Dates are monotonically increasing; once we found an earlier day's
            // trigger and the next day's earliest possible midnight minus lead
            // is strictly after it, we can stop scanning early.
            val found = earliestTrigger
            if (found != null) {
                val nextDayEarliestPossible = targetDate.plusDays(1)
                    .atStartOfDay(now.zone)
                    .toInstant()
                    .toEpochMilli() - effectiveLead * 60_000L
                if (nextDayEarliestPossible > found) {
                    break
                }
            }
        }

        if (earliestTrigger == null || earliestEvents.isEmpty()) {
            return NextSchedulePlan(
                triggerAtMillis = fallbackMillis,
                isFallbackCheck = true,
                events = emptyList(),
            )
        }

        earliestEvents.sortWith(
            compareBy<ReminderCourseEvent>(
                { it.course.start },
                { it.course.end },
                { it.course.name },
            ),
        )
        return NextSchedulePlan(
            triggerAtMillis = earliestTrigger,
            isFallbackCheck = false,
            events = earliestEvents,
        )
    }

    private fun buildEventsForDate(
        projection: ScheduleProjection,
        targetDate: LocalDate,
        now: ZonedDateTime,
        leadMinutes: Int,
    ): List<ReminderCourseEvent> {
        val computedWeek = TodayScheduleWidgetHelper.computeWeek(
            semesterStart = projection.semesterStart,
            targetDate = targetDate,
            fallbackWeek = projection.fallbackWeek,
        )
        if (computedWeek !in 1..projection.maxWeek) return emptyList()

        val targetDay = targetDate.dayOfWeek.value
        val result = mutableListOf<ReminderCourseEvent>()
        for (course in projection.courses) {
            if (course.name.isBlank()) continue
            if (course.day != targetDay) continue
            if (course.weeks.isNotEmpty() && computedWeek !in course.weeks) continue

            val startTime = resolveStartTime(course) ?: continue
            val classStartMillis = ZonedDateTime.of(targetDate, startTime, now.zone)
                .toInstant()
                .toEpochMilli()
            val triggerAtMillis = classStartMillis - leadMinutes * 60_000L
            result.add(
                ReminderCourseEvent(
                    date = targetDate,
                    course = course,
                    classStartMillis = classStartMillis,
                    triggerAtMillis = triggerAtMillis,
                    dedupKey = dedupKey(targetDate, course.start, course.name),
                    displayTimeRange = formatDisplayTimeRange(course),
                ),
            )
        }
        return result
    }
}

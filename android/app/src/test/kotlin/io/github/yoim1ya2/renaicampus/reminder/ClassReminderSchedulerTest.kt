package io.github.yoim1ya2.renaicampus.reminder

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.LocalDate
import java.time.LocalTime
import java.time.ZoneId
import java.time.ZonedDateTime

class ClassReminderSchedulerTest {
    private val zone: ZoneId = ZoneId.of("Asia/Shanghai")
    // 2026-09-07 is Monday (Week 1).
    private val semesterStart: LocalDate = LocalDate.of(2026, 9, 7)

    @Test
    fun leadMinutesCalculationSupportsAllConfiguredOptions() {
        val projection = ScheduleProjection(
            synced = true,
            semesterStart = semesterStart,
            fallbackWeek = 1,
            maxWeek = 20,
            courses = listOf(
                ReminderCourse(
                    name = "高等数学",
                    room = "教学楼 A201",
                    day = 1,
                    start = 1,
                    end = 2,
                    timeRange = "08:00-09:35",
                    weeks = listOf(1),
                ),
            ),
        )
        val now = ZonedDateTime.of(2026, 9, 7, 7, 0, 0, 0, zone)

        for (lead in listOf(5, 10, 15, 20, 30)) {
            val plan = ClassReminderScheduler.computeNextPlan(
                projection = projection,
                now = now,
                leadMinutes = lead,
                sentKeys = emptySet(),
            )
            assertFalse(plan.isFallbackCheck)
            assertEquals(1, plan.events.size)
            val expectedTrigger = ZonedDateTime.of(2026, 9, 7, 8, 0, 0, 0, zone)
                .minusMinutes(lead.toLong())
                .toInstant()
                .toEpochMilli()
            assertEquals("Lead $lead mismatch", expectedTrigger, plan.triggerAtMillis)
            assertEquals("${lead}分钟后上课 · 高等数学", ClassReminderScheduler.formatNotificationTitle(lead, "高等数学"))
        }

        // Unsupported lead value falls back cleanly to 15 minutes.
        assertEquals(15, ClassReminderScheduler.sanitizeLeadMinutes(99))
    }

    @Test
    fun crossDayAndWeekendRolloverFindsMondayClass() {
        val projection = ScheduleProjection(
            synced = true,
            semesterStart = semesterStart,
            fallbackWeek = 1,
            maxWeek = 20,
            courses = listOf(
                ReminderCourse(
                    name = "数据结构",
                    room = "三教 305",
                    day = 5, // Friday
                    start = 1,
                    end = 2,
                    timeRange = "08:00-09:35",
                    weeks = listOf(1, 2),
                ),
                ReminderCourse(
                    name = "大学物理",
                    room = "一教 102",
                    day = 1, // Monday
                    start = 3,
                    end = 4,
                    timeRange = "09:50-11:20",
                    weeks = listOf(1, 2),
                ),
            ),
        )
        // Friday 15:00 in Week 1; Saturday & Sunday have no classes -> must roll over to Monday (Week 2).
        val fridayAfternoon = ZonedDateTime.of(2026, 9, 11, 15, 0, 0, 0, zone)
        val plan = ClassReminderScheduler.computeNextPlan(
            projection = projection,
            now = fridayAfternoon,
            leadMinutes = 15,
            sentKeys = emptySet(),
        )

        assertFalse(plan.isFallbackCheck)
        assertEquals(1, plan.events.size)
        val event = plan.events.first()
        assertEquals("大学物理", event.course.name)
        assertEquals(LocalDate.of(2026, 9, 14), event.date)
        val expectedTrigger = ZonedDateTime.of(2026, 9, 14, 9, 35, 0, 0, zone)
            .toInstant()
            .toEpochMilli()
        assertEquals(expectedTrigger, plan.triggerAtMillis)
    }

    @Test
    fun oddEvenWeeksAndCustomCoursesAreRespectedAcrossWeeks() {
        val projection = ScheduleProjection(
            synced = true,
            semesterStart = semesterStart,
            fallbackWeek = 1,
            maxWeek = 20,
            courses = listOf(
                ReminderCourse(
                    name = "单周实验",
                    room = "实验楼 201",
                    day = 2,
                    start = 1,
                    end = 2,
                    timeRange = "08:00-09:35",
                    weeks = listOf(1, 3, 5),
                ),
                ReminderCourse(
                    name = "双周研讨",
                    room = "二教 402",
                    day = 2,
                    start = 1,
                    end = 2,
                    timeRange = "08:00-09:35",
                    weeks = listOf(2, 4, 6),
                ),
                ReminderCourse(
                    name = "自定义加课",
                    room = "图书馆研讨室",
                    day = 4,
                    start = 9,
                    end = 10,
                    timeRange = "18:30-20:15",
                    weeks = listOf(2),
                ),
            ),
        )

        // Monday evening of Week 1 -> Tuesday morning should pick "单周实验".
        val week1Mon = ZonedDateTime.of(2026, 9, 7, 20, 0, 0, 0, zone)
        val week1Plan = ClassReminderScheduler.computeNextPlan(projection, week1Mon, 15, emptySet())
        assertEquals("单周实验", week1Plan.events.single().course.name)
        assertEquals(LocalDate.of(2026, 9, 8), week1Plan.events.single().date)

        // Tuesday afternoon of Week 1 -> next matching class is Week 2 Tuesday "双周研讨".
        val week1TueAfternoon = ZonedDateTime.of(2026, 9, 8, 14, 0, 0, 0, zone)
        val week2TuePlan = ClassReminderScheduler.computeNextPlan(projection, week1TueAfternoon, 15, emptySet())
        assertEquals("双周研讨", week2TuePlan.events.single().course.name)
        assertEquals(LocalDate.of(2026, 9, 15), week2TuePlan.events.single().date)

        // Tuesday afternoon of Week 2 -> next matching class is Week 2 Thursday custom course.
        val week2TueAfternoon = ZonedDateTime.of(2026, 9, 15, 14, 0, 0, 0, zone)
        val customPlan = ClassReminderScheduler.computeNextPlan(projection, week2TueAfternoon, 15, emptySet())
        assertEquals("自定义加课", customPlan.events.single().course.name)
        assertEquals(LocalDate.of(2026, 9, 17), customPlan.events.single().date)
    }

    @Test
    fun concurrentCoursesShareBatchAndUseDistinctNotificationIds() {
        val projection = ScheduleProjection(
            synced = true,
            semesterStart = semesterStart,
            fallbackWeek = 1,
            maxWeek = 20,
            courses = listOf(
                ReminderCourse(
                    name = "线性代数",
                    room = "一教 301",
                    day = 3,
                    start = 5,
                    end = 6,
                    timeRange = "14:00-15:35",
                    weeks = listOf(1),
                ),
                ReminderCourse(
                    name = "重修英语",
                    room = "外语楼 108",
                    day = 3,
                    start = 5,
                    end = 6,
                    timeRange = "14:00-15:35",
                    weeks = listOf(1),
                ),
            ),
        )

        val wedNoon = ZonedDateTime.of(2026, 9, 9, 12, 0, 0, 0, zone)
        val plan = ClassReminderScheduler.computeNextPlan(projection, wedNoon, 15, emptySet())
        assertFalse(plan.isFallbackCheck)
        assertEquals(2, plan.events.size)

        val id1 = ClassReminderScheduler.notificationIdFor(plan.events[0].dedupKey)
        val id2 = ClassReminderScheduler.notificationIdFor(plan.events[1].dedupKey)
        assertNotEquals(id1, id2)

        // At trigger time (13:45), both courses are due together.
        val triggerNow = ZonedDateTime.of(2026, 9, 9, 13, 45, 5, 0, zone)
        val due = ClassReminderScheduler.findDueEvents(projection, triggerNow, 15, emptySet())
        assertEquals(2, due.size)
        assertEquals(setOf("线性代数", "重修英语"), due.map { it.course.name }.toSet())
    }

    @Test
    fun deduplicationPreventsDuplicateAlertsAndPrunesOldRecords() {
        val date = LocalDate.of(2026, 9, 7)
        val projection = ScheduleProjection(
            synced = true,
            semesterStart = semesterStart,
            fallbackWeek = 1,
            maxWeek = 20,
            courses = listOf(
                ReminderCourse(
                    name = "高等数学",
                    room = "A201",
                    day = 1,
                    start = 1,
                    end = 2,
                    timeRange = "08:00-09:35",
                    weeks = listOf(1),
                ),
                ReminderCourse(
                    name = "程序设计",
                    room = "机房 B102",
                    day = 1,
                    start = 3,
                    end = 4,
                    timeRange = "09:50-11:20",
                    weeks = listOf(1),
                ),
            ),
        )

        val sentKey = ClassReminderScheduler.dedupKey(date, 1, "高等数学")
        val sentSet = setOf(sentKey)

        // Even at 07:45 (inside trigger window), already-sent course must NOT trigger again.
        val atTrigger = ZonedDateTime.of(2026, 9, 7, 7, 45, 10, 0, zone)
        val due = ClassReminderScheduler.findDueEvents(projection, atTrigger, 15, sentSet)
        assertTrue(due.isEmpty())

        // And computeNextPlan skips the already-sent class and moves directly to 09:50 class.
        val nextPlan = ClassReminderScheduler.computeNextPlan(projection, atTrigger, 15, sentSet)
        assertEquals("程序设计", nextPlan.events.single().course.name)

        // Verify 2-day retention pruning drops stale entries and keeps recent entries.
        val nowMillis = atTrigger.toInstant().toEpochMilli()
        val staleMillis = nowMillis - ClassReminderScheduler.DEDUP_RETENTION_MILLIS - 1_000L
        val recentMillis = nowMillis - 60_000L
        val pruned = ClassReminderScheduler.pruneExpiredSentRecords(
            records = mapOf("old" to staleMillis, "fresh" to recentMillis),
            nowMillis = nowMillis,
        )
        assertFalse("old" in pruned)
        assertTrue("fresh" in pruned)
    }

    @Test
    fun missingTimeRangeFallsBackToDefaultRenaiTimetableAndFormatsBodyCleanly() {
        val courseWithoutTimeRange = ReminderCourse(
            name = "体育",
            room = "",
            day = 2,
            start = 5,
            end = 6,
            section = "",
            time = "",
            timeRange = "",
            weeks = listOf(1),
        )

        // Default slot 5 starts at 14:00 (aligned with lib/core/slots.dart).
        assertEquals(LocalTime.of(14, 0), ClassReminderScheduler.resolveStartTime(courseWithoutTimeRange))
        // Body omits empty room and separator, falling back to section range.
        assertEquals("第5-6节", ClassReminderScheduler.formatNotificationBody(courseWithoutTimeRange))

        val courseWithRoomOnly = courseWithoutTimeRange.copy(room = "操场")
        assertEquals("第5-6节 · 操场", ClassReminderScheduler.formatNotificationBody(courseWithRoomOnly))

        val projection = ScheduleProjection(
            synced = true,
            semesterStart = semesterStart,
            fallbackWeek = 1,
            maxWeek = 20,
            courses = listOf(courseWithoutTimeRange),
        )
        val tueMorning = ZonedDateTime.of(2026, 9, 8, 10, 0, 0, 0, zone)
        val plan = ClassReminderScheduler.computeNextPlan(projection, tueMorning, 20, emptySet())
        assertFalse(plan.isFallbackCheck)
        val expectedTrigger = ZonedDateTime.of(2026, 9, 8, 13, 40, 0, 0, zone)
            .toInstant()
            .toEpochMilli()
        assertEquals(expectedTrigger, plan.triggerAtMillis)
    }

    @Test
    fun emptyUpcomingHorizonSchedulesNextDay0005FallbackCheck() {
        val projection = ScheduleProjection(
            synced = true,
            semesterStart = semesterStart,
            fallbackWeek = 1,
            maxWeek = 20,
            courses = listOf(
                ReminderCourse(
                    name = "期末专题",
                    day = 1,
                    start = 1,
                    end = 2,
                    timeRange = "08:00-09:35",
                    weeks = listOf(18),
                ),
            ),
        )
        val week1Now = ZonedDateTime.of(2026, 9, 7, 10, 0, 0, 0, zone)
        val plan = ClassReminderScheduler.computeNextPlan(projection, week1Now, 15, emptySet())
        assertTrue(plan.isFallbackCheck)
        assertTrue(plan.events.isEmpty())

        val expectedFallback = ZonedDateTime.of(2026, 9, 8, 0, 5, 0, 0, zone)
            .toInstant()
            .toEpochMilli()
        assertEquals(expectedFallback, plan.triggerAtMillis)
    }
}

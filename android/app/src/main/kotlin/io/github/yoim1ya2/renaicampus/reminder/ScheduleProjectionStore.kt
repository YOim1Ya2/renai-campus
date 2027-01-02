package io.github.yoim1ya2.renaicampus.reminder

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject
import java.time.LocalDate

/**
 * Reads the persisted schedule projection written by Flutter's `WidgetPublisher`
 * (`HomeWidgetPreferences` -> `today_schedule_json`).
 */
internal object ScheduleProjectionStore {
    private const val WIDGET_PREFS = "HomeWidgetPreferences"
    private const val SCHEDULE_KEY = "today_schedule_json"

    fun load(context: Context): ScheduleProjection {
        val raw = context.getSharedPreferences(WIDGET_PREFS, Context.MODE_PRIVATE)
            .getString(SCHEDULE_KEY, null)
        return parse(raw)
    }

    fun parse(raw: String?): ScheduleProjection {
        if (raw.isNullOrBlank()) {
            return ScheduleProjection(
                synced = false,
                semesterStart = null,
                fallbackWeek = 1,
                maxWeek = 20,
                courses = emptyList(),
            )
        }
        return try {
            val data = JSONObject(raw)
            if (data.optString("state") != "synced") {
                return ScheduleProjection(
                    synced = false,
                    semesterStart = null,
                    fallbackWeek = 1,
                    maxWeek = 20,
                    courses = emptyList(),
                )
            }
            val start = runCatching {
                LocalDate.parse(data.optString("semesterStart"))
            }.getOrNull()
            val maxWeek = data.optInt("maxWeek", 20).coerceAtLeast(1)
            val fallbackWeek = data.optInt("week", 1)
            val courses = parseCourses(data.optJSONArray("courses"))
            ScheduleProjection(
                synced = true,
                semesterStart = start,
                fallbackWeek = fallbackWeek,
                maxWeek = maxWeek,
                courses = courses,
            )
        } catch (_: Exception) {
            ScheduleProjection(
                synced = false,
                semesterStart = null,
                fallbackWeek = 1,
                maxWeek = 20,
                courses = emptyList(),
            )
        }
    }

    private fun parseCourses(array: JSONArray?): List<ReminderCourse> {
        if (array == null) return emptyList()
        val result = ArrayList<ReminderCourse>(array.length())
        for (i in 0 until array.length()) {
            val obj = array.optJSONObject(i) ?: continue
            val weeksArr = obj.optJSONArray("weeks")
            val weeks = if (weeksArr != null && weeksArr.length() > 0) {
                List(weeksArr.length()) { idx -> weeksArr.optInt(idx) }
            } else {
                emptyList()
            }
            result.add(
                ReminderCourse(
                    name = obj.optString("name").trim(),
                    room = obj.optString("room").trim(),
                    teacher = obj.optString("teacher").trim(),
                    day = obj.optInt("day"),
                    start = obj.optInt("start"),
                    end = obj.optInt("end"),
                    section = obj.optString("section").trim(),
                    time = obj.optString("time").trim(),
                    timeRange = obj.optString("timeRange").trim(),
                    weeks = weeks,
                ),
            )
        }
        return result
    }
}

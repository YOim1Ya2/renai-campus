package io.github.yoim1ya2.renaicampus.widget

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import android.net.Uri
import android.os.Bundle
import android.view.View
import android.widget.RemoteViews
import io.github.yoim1ya2.renaicampus.MainActivity
import io.github.yoim1ya2.renaicampus.R
import org.json.JSONArray
import org.json.JSONObject
import java.time.LocalDate
import java.time.ZonedDateTime

/** Offline schedule home-screen widget with per-instance day navigation and light/dark sync. */
class TodayScheduleWidgetProvider : AppWidgetProvider() {

    override fun onEnabled(context: Context) {
        super.onEnabled(context)
        scheduleMidnightRefresh(context)
    }

    override fun onDisabled(context: Context) {
        super.onDisabled(context)
        cancelMidnightRefresh(context)
    }

    override fun onDeleted(context: Context, appWidgetIds: IntArray) {
        super.onDeleted(context, appWidgetIds)
        val editor = statePrefs(context).edit()
        for (id in appWidgetIds) {
            editor.remove(offsetKey(id))
            editor.remove(anchorKey(id))
        }
        editor.apply()
    }

    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        if (ids.isNotEmpty()) {
            scheduleMidnightRefresh(context)
        }
        ids.forEach { render(context, manager, it) }
    }

    override fun onAppWidgetOptionsChanged(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int,
        newOptions: Bundle,
    ) {
        super.onAppWidgetOptionsChanged(context, appWidgetManager, appWidgetId, newOptions)
        render(context, appWidgetManager, appWidgetId)
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        val action = intent.action ?: return
        val manager = AppWidgetManager.getInstance(context)
        val targetId = intent.getIntExtra(
            AppWidgetManager.EXTRA_APPWIDGET_ID,
            AppWidgetManager.INVALID_APPWIDGET_ID,
        )
        when (action) {
            ACTION_PREV_DAY -> {
                if (targetId != AppWidgetManager.INVALID_APPWIDGET_ID) {
                    stepOffset(context, targetId, -1)
                    render(context, manager, targetId)
                }
            }
            ACTION_NEXT_DAY -> {
                if (targetId != AppWidgetManager.INVALID_APPWIDGET_ID) {
                    stepOffset(context, targetId, +1)
                    render(context, manager, targetId)
                }
            }
            ACTION_TODAY -> {
                if (targetId != AppWidgetManager.INVALID_APPWIDGET_ID) {
                    saveOffset(context, targetId, 0, LocalDate.now().toEpochDay())
                    render(context, manager, targetId)
                }
            }
            ACTION_REFRESH -> {
                scheduleMidnightRefresh(context)
                if (targetId != AppWidgetManager.INVALID_APPWIDGET_ID) {
                    render(context, manager, targetId)
                } else {
                    refreshAll(context)
                }
            }
            in SYSTEM_REFRESH_ACTIONS -> {
                refreshAll(context)
            }
        }
    }

    companion object {
        const val ACTION_REFRESH = "io.github.yoim1ya2.renaicampus.widget.REFRESH_SCHEDULE"
        const val ACTION_PREV_DAY = "io.github.yoim1ya2.renaicampus.widget.PREV_DAY"
        const val ACTION_NEXT_DAY = "io.github.yoim1ya2.renaicampus.widget.NEXT_DAY"
        const val ACTION_TODAY = "io.github.yoim1ya2.renaicampus.widget.TODAY"
        const val ACTION_MIDNIGHT_REFRESH = "io.github.yoim1ya2.renaicampus.widget.MIDNIGHT_REFRESH"

        private val SYSTEM_REFRESH_ACTIONS = setOf(
            ACTION_MIDNIGHT_REFRESH,
            Intent.ACTION_DATE_CHANGED,
            Intent.ACTION_BOOT_COMPLETED,
            Intent.ACTION_TIME_CHANGED,
            Intent.ACTION_TIMEZONE_CHANGED,
            Intent.ACTION_MY_PACKAGE_REPLACED,
        )

        private const val WIDGET_PREFS = "HomeWidgetPreferences"
        private const val SCHEDULE_KEY = "today_schedule_json"
        private const val STATE_PREFS = "RenaiWidgetState"
        private const val FLUTTER_PREFS = "FlutterSharedPreferences"
        private const val THEME_MODE_KEY = "flutter.app.themeMode.v1"
        private const val LEGACY_DARK_MODE_KEY = "flutter.app.darkMode.v1"
        private const val MIDNIGHT_REQUEST_CODE = 7001

        private const val COLOR_INK_LIGHT = 0xFF181816.toInt()
        private const val COLOR_MUTED_LIGHT = 0xFF64615A.toInt()
        private const val COLOR_INK_DARK = 0xFFF5F4EF.toInt()
        private const val COLOR_MUTED_DARK = 0xFFA3A098.toInt()

        private val ROW_IDS = intArrayOf(
            R.id.widget_course_row_0,
            R.id.widget_course_row_1,
            R.id.widget_course_row_2,
            R.id.widget_course_row_3,
        )
        private val BAR_IDS = intArrayOf(
            R.id.widget_course_bar_0,
            R.id.widget_course_bar_1,
            R.id.widget_course_bar_2,
            R.id.widget_course_bar_3,
        )
        private val NAME_IDS = intArrayOf(
            R.id.widget_course_name_0,
            R.id.widget_course_name_1,
            R.id.widget_course_name_2,
            R.id.widget_course_name_3,
        )
        private val TIME_IDS = intArrayOf(
            R.id.widget_course_time_0,
            R.id.widget_course_time_1,
            R.id.widget_course_time_2,
            R.id.widget_course_time_3,
        )
        private val ROOM_IDS = intArrayOf(
            R.id.widget_course_room_0,
            R.id.widget_course_room_1,
            R.id.widget_course_room_2,
            R.id.widget_course_room_3,
        )

        fun refreshAll(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val ids = manager.getAppWidgetIds(
                ComponentName(context, TodayScheduleWidgetProvider::class.java),
            )
            if (ids.isNotEmpty()) {
                scheduleMidnightRefresh(context)
                ids.forEach { render(context, manager, it) }
            }
        }

        fun scheduleMidnightRefresh(context: Context) {
            runCatching {
                val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager
                    ?: return
                val triggerAt = TodayScheduleWidgetHelper.nextMidnightTriggerAtMillis(ZonedDateTime.now())
                val pending = midnightPendingIntent(context)
                alarmManager.setAndAllowWhileIdle(AlarmManager.RTC, triggerAt, pending)
            }
        }

        private fun cancelMidnightRefresh(context: Context) {
            runCatching {
                val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager
                    ?: return
                alarmManager.cancel(midnightPendingIntent(context))
            }
        }

        private fun midnightPendingIntent(context: Context): PendingIntent {
            val intent = Intent(context, TodayScheduleWidgetProvider::class.java)
                .setAction(ACTION_MIDNIGHT_REFRESH)
            return PendingIntent.getBroadcast(
                context,
                MIDNIGHT_REQUEST_CODE,
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
        }

        private fun statePrefs(context: Context) =
            context.getSharedPreferences(STATE_PREFS, Context.MODE_PRIVATE)

        private fun offsetKey(appWidgetId: Int) = "offset_days_$appWidgetId"
        private fun anchorKey(appWidgetId: Int) = "offset_anchor_day_$appWidgetId"

        private fun readOffset(context: Context, appWidgetId: Int, todayEpochDay: Long): Int {
            val prefs = statePrefs(context)
            val savedOffset = prefs.getInt(offsetKey(appWidgetId), 0)
            val anchor = if (prefs.contains(anchorKey(appWidgetId))) {
                prefs.getLong(anchorKey(appWidgetId), Long.MIN_VALUE)
            } else {
                null
            }
            val effective = TodayScheduleWidgetHelper.resolveEffectiveOffset(
                savedOffset = savedOffset,
                anchorEpochDay = anchor,
                todayEpochDay = todayEpochDay,
            )
            if (effective == 0 && (savedOffset != 0 || (anchor != null && anchor != todayEpochDay))) {
                saveOffset(context, appWidgetId, 0, todayEpochDay)
            }
            return effective
        }

        private fun stepOffset(context: Context, appWidgetId: Int, delta: Int) {
            val todayEpochDay = LocalDate.now().toEpochDay()
            val current = readOffset(context, appWidgetId, todayEpochDay)
            val next = (current + delta).coerceIn(
                -TodayScheduleWidgetHelper.MAX_OFFSET_DAYS,
                TodayScheduleWidgetHelper.MAX_OFFSET_DAYS,
            )
            saveOffset(context, appWidgetId, next, todayEpochDay)
        }

        private fun saveOffset(context: Context, appWidgetId: Int, offset: Int, todayEpochDay: Long) {
            statePrefs(context).edit()
                .putInt(offsetKey(appWidgetId), offset)
                .putLong(anchorKey(appWidgetId), todayEpochDay)
                .apply()
        }

        private fun resolveIsDark(context: Context): Boolean {
            val flutterPrefs = context.getSharedPreferences(FLUTTER_PREFS, Context.MODE_PRIVATE)
            val themeMode = flutterPrefs.getString(THEME_MODE_KEY, null)
            val legacyDark = if (flutterPrefs.contains(LEGACY_DARK_MODE_KEY)) {
                flutterPrefs.all[LEGACY_DARK_MODE_KEY] as? Boolean
            } else {
                null
            }
            val systemIsDark = (context.resources.configuration.uiMode and
                Configuration.UI_MODE_NIGHT_MASK) == Configuration.UI_MODE_NIGHT_YES
            return TodayScheduleWidgetHelper.resolveThemeIsDark(
                themeModeRaw = themeMode,
                legacyDarkMode = legacyDark,
                systemIsDark = systemIsDark,
            )
        }

        private fun parseCourses(array: JSONArray?): List<WidgetCourse> {
            if (array == null) return emptyList()
            val result = ArrayList<WidgetCourse>(array.length())
            for (i in 0 until array.length()) {
                val obj = array.optJSONObject(i) ?: continue
                val weeksArr = obj.optJSONArray("weeks")
                val weeks = if (weeksArr != null && weeksArr.length() > 0) {
                    List(weeksArr.length()) { idx -> weeksArr.optInt(idx) }
                } else {
                    emptyList()
                }
                val colorValue = if (obj.has("colorValue") && !obj.isNull("colorValue")) {
                    obj.optInt("colorValue")
                } else {
                    null
                }
                result.add(
                    WidgetCourse(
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
                        colorValue = colorValue,
                    ),
                )
            }
            return result
        }

        private fun render(context: Context, manager: AppWidgetManager, id: Int) {
            val views = RemoteViews(context.packageName, R.layout.widget_renai_today)
            val isDark = resolveIsDark(context)
            applyTheme(views, isDark)

            val today = LocalDate.now()
            val offsetDays = readOffset(context, id, today.toEpochDay())
            val targetDate = today.plusDays(offsetDays.toLong())

            val minHeightDp = manager.getAppWidgetOptions(id)
                .getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT, 0)
            val maxVisible = TodayScheduleWidgetHelper.maxVisibleCoursesForHeight(minHeightDp)

            val raw = context.getSharedPreferences(WIDGET_PREFS, Context.MODE_PRIVATE)
                .getString(SCHEDULE_KEY, null)

            var heading = TodayScheduleWidgetHelper.formatHeading(today, targetDate, null, 20)
            var emptyMessage = "尚未同步课表，打开应用登录教务并刷新"
            var dayCourses: List<WidgetCourse> = emptyList()

            try {
                val data = raw?.let { JSONObject(it) }
                if (data != null && data.optString("state") == "synced") {
                    val start = runCatching {
                        LocalDate.parse(data.optString("semesterStart"))
                    }.getOrNull()
                    val maxWeek = data.optInt("maxWeek", 20).coerceAtLeast(1)
                    val targetWeek = TodayScheduleWidgetHelper.computeWeek(
                        semesterStart = start,
                        targetDate = targetDate,
                        fallbackWeek = data.optInt("week", 1),
                    )
                    heading = TodayScheduleWidgetHelper.formatHeading(
                        today = today,
                        targetDate = targetDate,
                        week = targetWeek,
                        maxWeek = maxWeek,
                    )
                    if (targetWeek !in 1..maxWeek) {
                        emptyMessage = if (targetWeek < 1) {
                            "尚未开学，当前为非教学周"
                        } else {
                            "本学期教学周已结束，当前为假期"
                        }
                    } else {
                        val allCourses = parseCourses(data.optJSONArray("courses"))
                        dayCourses = TodayScheduleWidgetHelper.filterAndSortCourses(
                            courses = allCourses,
                            targetDayOfWeek = targetDate.dayOfWeek.value,
                            targetWeek = targetWeek,
                        )
                        if (dayCourses.isEmpty()) {
                            emptyMessage = TodayScheduleWidgetHelper.emptyMessageForDay(offsetDays)
                        }
                    }
                }
            } catch (_: Exception) {
                emptyMessage = "课表缓存读取失败，请打开应用刷新"
            }

            views.setTextViewText(R.id.widget_title, heading)

            if (dayCourses.isEmpty()) {
                views.setViewVisibility(R.id.widget_courses_container, View.GONE)
                views.setViewVisibility(R.id.widget_empty, View.VISIBLE)
                views.setTextViewText(R.id.widget_empty, emptyMessage)
            } else {
                views.setViewVisibility(R.id.widget_courses_container, View.VISIBLE)
                views.setViewVisibility(R.id.widget_empty, View.GONE)

                val visibleCount = minOf(maxVisible, dayCourses.size, ROW_IDS.size)
                for (i in ROW_IDS.indices) {
                    if (i < visibleCount) {
                        val course = dayCourses[i]
                        val accentColor = TodayScheduleWidgetHelper.resolveCourseColor(
                            name = course.name,
                            colorValue = course.colorValue,
                            isDark = isDark,
                        )
                        views.setViewVisibility(ROW_IDS[i], View.VISIBLE)
                        views.setInt(BAR_IDS[i], "setColorFilter", accentColor)
                        views.setTextViewText(NAME_IDS[i], course.name)
                        views.setTextViewText(
                            TIME_IDS[i],
                            TodayScheduleWidgetHelper.formatDisplayTime(course),
                        )
                        if (course.room.isNotEmpty()) {
                            views.setViewVisibility(ROOM_IDS[i], View.VISIBLE)
                            views.setTextViewText(ROOM_IDS[i], course.room)
                        } else {
                            views.setViewVisibility(ROOM_IDS[i], View.GONE)
                        }
                    } else {
                        views.setViewVisibility(ROW_IDS[i], View.GONE)
                    }
                }

                val remaining = dayCourses.size - visibleCount
                if (remaining > 0) {
                    views.setViewVisibility(R.id.widget_more, View.VISIBLE)
                    views.setTextViewText(
                        R.id.widget_more,
                        "还有 $remaining 门课，点击查看完整课表",
                    )
                } else {
                    views.setViewVisibility(R.id.widget_more, View.GONE)
                }
            }

            bindClickIntents(context, views, id)
            manager.updateAppWidget(id, views)
        }

        private fun applyTheme(views: RemoteViews, isDark: Boolean) {
            val bgRes = if (isDark) R.drawable.widget_renai_bg_dark else R.drawable.widget_renai_bg
            val btnBgRes = if (isDark) {
                R.drawable.widget_renai_btn_bg_dark
            } else {
                R.drawable.widget_renai_btn_bg_light
            }
            val rowBgRes = if (isDark) {
                R.drawable.widget_renai_row_bg_dark
            } else {
                R.drawable.widget_renai_row_bg_light
            }
            val ink = if (isDark) COLOR_INK_DARK else COLOR_INK_LIGHT
            val muted = if (isDark) COLOR_MUTED_DARK else COLOR_MUTED_LIGHT

            views.setInt(R.id.widget_root, "setBackgroundResource", bgRes)
            views.setTextColor(R.id.widget_title, ink)
            views.setTextColor(R.id.widget_empty, muted)
            views.setTextColor(R.id.widget_more, muted)

            for (btnId in intArrayOf(R.id.widget_prev_day, R.id.widget_next_day, R.id.widget_refresh)) {
                views.setInt(btnId, "setBackgroundResource", btnBgRes)
                views.setTextColor(btnId, ink)
            }
            for (i in ROW_IDS.indices) {
                views.setInt(ROW_IDS[i], "setBackgroundResource", rowBgRes)
                views.setTextColor(NAME_IDS[i], ink)
                views.setTextColor(TIME_IDS[i], muted)
                views.setTextColor(ROOM_IDS[i], muted)
            }
        }

        private fun bindClickIntents(context: Context, views: RemoteViews, id: Int) {
            val openIntent = Intent(context, MainActivity::class.java).apply {
                action = Intent.ACTION_VIEW
                data = Uri.parse("newclass://schedule")
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or
                    Intent.FLAG_ACTIVITY_CLEAR_TOP or
                    Intent.FLAG_ACTIVITY_SINGLE_TOP
            }
            val openPending = PendingIntent.getActivity(
                context,
                TodayScheduleWidgetHelper.requestCodeFor(id, TodayScheduleWidgetHelper.ACTION_INDEX_OPEN),
                openIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            views.setOnClickPendingIntent(R.id.widget_root, openPending)
            views.setOnClickPendingIntent(R.id.widget_courses_container, openPending)
            views.setOnClickPendingIntent(R.id.widget_empty, openPending)
            views.setOnClickPendingIntent(R.id.widget_more, openPending)

            views.setOnClickPendingIntent(
                R.id.widget_prev_day,
                actionPendingIntent(
                    context = context,
                    appWidgetId = id,
                    action = ACTION_PREV_DAY,
                    actionIndex = TodayScheduleWidgetHelper.ACTION_INDEX_PREV,
                ),
            )
            views.setOnClickPendingIntent(
                R.id.widget_next_day,
                actionPendingIntent(
                    context = context,
                    appWidgetId = id,
                    action = ACTION_NEXT_DAY,
                    actionIndex = TodayScheduleWidgetHelper.ACTION_INDEX_NEXT,
                ),
            )
            views.setOnClickPendingIntent(
                R.id.widget_title,
                actionPendingIntent(
                    context = context,
                    appWidgetId = id,
                    action = ACTION_TODAY,
                    actionIndex = TodayScheduleWidgetHelper.ACTION_INDEX_TODAY,
                ),
            )
            views.setOnClickPendingIntent(
                R.id.widget_refresh,
                actionPendingIntent(
                    context = context,
                    appWidgetId = id,
                    action = ACTION_REFRESH,
                    actionIndex = TodayScheduleWidgetHelper.ACTION_INDEX_REFRESH,
                ),
            )
        }

        private fun actionPendingIntent(
            context: Context,
            appWidgetId: Int,
            action: String,
            actionIndex: Int,
        ): PendingIntent {
            val intent = Intent(context, TodayScheduleWidgetProvider::class.java).apply {
                this.action = action
                putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, appWidgetId)
            }
            return PendingIntent.getBroadcast(
                context,
                TodayScheduleWidgetHelper.requestCodeFor(appWidgetId, actionIndex),
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
        }
    }
}

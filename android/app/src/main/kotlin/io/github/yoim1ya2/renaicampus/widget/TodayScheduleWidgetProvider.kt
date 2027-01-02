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
import java.time.LocalTime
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

        // Dual-theme frosted glass typography & hairline tokens
        private const val COLOR_PRIMARY_LIGHT = 0xFF161614.toInt()
        private const val COLOR_SECONDARY_LIGHT = 0xFF4B4943.toInt()
        private const val COLOR_WEAK_LIGHT = 0xFF636059.toInt()
        private const val COLOR_DIVIDER_LIGHT = 0x14181816
        private const val COLOR_ICON_LIGHT = 0xFF1E1D1B.toInt()

        private const val COLOR_PRIMARY_DARK = 0xFFF5F4F0.toInt()
        private const val COLOR_SECONDARY_DARK = 0xFFB5B4AE.toInt()
        private const val COLOR_WEAK_DARK = 0xFF95948E.toInt()
        private const val COLOR_DIVIDER_DARK = 0x1AFFFFFF
        private const val COLOR_ICON_DARK = 0xFFE8E7E3.toInt()

        private val WEEKDAY_SHORT = arrayOf("周一", "周二", "周三", "周四", "周五", "周六", "周日")

        private val QUEUE_ROW_IDS = intArrayOf(
            R.id.widget_queue_row_0,
            R.id.widget_queue_row_1,
        )
        private val QUEUE_DOT_IDS = intArrayOf(
            R.id.widget_queue_dot_0,
            R.id.widget_queue_dot_1,
        )
        private val QUEUE_TIME_IDS = intArrayOf(
            R.id.widget_queue_time_0,
            R.id.widget_queue_time_1,
        )
        private val QUEUE_NAME_IDS = intArrayOf(
            R.id.widget_queue_name_0,
            R.id.widget_queue_name_1,
        )
        private val QUEUE_ROOM_IDS = intArrayOf(
            R.id.widget_queue_room_0,
            R.id.widget_queue_room_1,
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
            val isDark = resolveIsDark(context)
            val today = LocalDate.now()
            val offsetDays = readOffset(context, id, today.toEpochDay())
            val targetDate = today.plusDays(offsetDays.toLong())

            val options = manager.getAppWidgetOptions(id)
            val minHeightDp = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT, 0)
            val maxHeightDp = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT, 0)
            val effectiveHeightDp = if (maxHeightDp > 0) maxHeightDp else minHeightDp
            val isCompact = effectiveHeightDp in 1..104
            val sizeType = if (isCompact) {
                WidgetGlassBackgroundRenderer.SizeType.COMPACT_4X1
            } else {
                WidgetGlassBackgroundRenderer.SizeType.STANDARD_4X2
            }

            val raw = context.getSharedPreferences(WIDGET_PREFS, Context.MODE_PRIVATE)
                .getString(SCHEDULE_KEY, null)

            var targetWeek: Int? = null
            var maxWeek = 20
            var emptyTitle = "尚未同步课表"
            var emptySubtitle = "打开应用登录教务并刷新"
            var dayCourses: List<WidgetCourse> = emptyList()

            try {
                val data = raw?.let { JSONObject(it) }
                if (data != null && data.optString("state") == "synced") {
                    val start = runCatching {
                        LocalDate.parse(data.optString("semesterStart"))
                    }.getOrNull()
                    maxWeek = data.optInt("maxWeek", 20).coerceAtLeast(1)
                    val computedWeek = TodayScheduleWidgetHelper.computeWeek(
                        semesterStart = start,
                        targetDate = targetDate,
                        fallbackWeek = data.optInt("week", 1),
                    )
                    targetWeek = computedWeek
                    if (computedWeek !in 1..maxWeek) {
                        emptyTitle = if (computedWeek < 1) "尚未开学" else "教学周已结束"
                        emptySubtitle = if (computedWeek < 1) {
                            "当前为非教学周"
                        } else {
                            "当前为假期，好好休息"
                        }
                    } else {
                        val allCourses = parseCourses(data.optJSONArray("courses"))
                        dayCourses = TodayScheduleWidgetHelper.filterAndSortCourses(
                            courses = allCourses,
                            targetDayOfWeek = targetDate.dayOfWeek.value,
                            targetWeek = computedWeek,
                        )
                        if (dayCourses.isEmpty()) {
                            val pair = emptyStateCopyForDay(offsetDays)
                            emptyTitle = pair.first
                            emptySubtitle = pair.second
                        }
                    }
                }
            } catch (_: Exception) {
                emptyTitle = "课表缓存读取失败"
                emptySubtitle = "打开应用重新同步课表"
            }

            val displayCourses = prioritizeCoursesForDisplay(dayCourses, offsetDays)
            val fluidHueIndex = if (displayCourses.isNotEmpty()) {
                WidgetGlassBackgroundRenderer.hueIndexForCourse(
                    name = displayCourses[0].name,
                    colorValue = displayCourses[0].colorValue,
                )
            } else {
                WidgetGlassBackgroundRenderer.EMPTY_HUE_INDEX
            }

            val layoutRes = if (isCompact) {
                R.layout.widget_renai_today_compact
            } else {
                R.layout.widget_renai_today
            }
            val views = RemoteViews(context.packageName, layoutRes)

            val glassBitmap = WidgetGlassBackgroundRenderer.render(
                density = context.resources.displayMetrics.density,
                sizeType = sizeType,
                isDark = isDark,
                fluidHueIndex = fluidHueIndex,
            )
            views.setImageViewBitmap(R.id.widget_bg_image, glassBitmap)

            if (isCompact) {
                applyCompactTheme(views, isDark)
                bindCompactContent(
                    views = views,
                    targetDate = targetDate,
                    offsetDays = offsetDays,
                    displayCourses = displayCourses,
                    emptyTitle = emptyTitle,
                    emptySubtitle = emptySubtitle,
                    isDark = isDark,
                )
            } else {
                applyStandardTheme(views, isDark)
                val maxQueueRows = if (effectiveHeightDp in 105..144) 1 else QUEUE_ROW_IDS.size
                bindStandardContent(
                    views = views,
                    today = today,
                    targetDate = targetDate,
                    offsetDays = offsetDays,
                    week = targetWeek,
                    maxWeek = maxWeek,
                    displayCourses = displayCourses,
                    maxQueueRows = maxQueueRows,
                    emptyTitle = emptyTitle,
                    emptySubtitle = emptySubtitle,
                    isDark = isDark,
                )
            }

            bindClickIntents(context, views, id, isCompact)
            manager.updateAppWidget(id, views)
        }

        private fun bindStandardContent(
            views: RemoteViews,
            today: LocalDate,
            targetDate: LocalDate,
            offsetDays: Int,
            week: Int?,
            maxWeek: Int,
            displayCourses: List<WidgetCourse>,
            maxQueueRows: Int,
            emptyTitle: String,
            emptySubtitle: String,
            isDark: Boolean,
        ) {
            views.setTextViewText(
                R.id.widget_title,
                formatMinimalHeading(today, targetDate, offsetDays, week, maxWeek),
            )

            if (displayCourses.isEmpty()) {
                views.setViewVisibility(R.id.widget_courses_container, View.GONE)
                views.setViewVisibility(R.id.widget_empty_container, View.VISIBLE)
                views.setTextViewText(R.id.widget_empty_title, emptyTitle)
                views.setTextViewText(R.id.widget_empty_subtitle, emptySubtitle)
                return
            }

            views.setViewVisibility(R.id.widget_courses_container, View.VISIBLE)
            views.setViewVisibility(R.id.widget_empty_container, View.GONE)

            val focus = displayCourses[0]
            val focusHue = WidgetGlassBackgroundRenderer.hueIndexForCourse(focus.name, focus.colorValue)
            val focusBarColor = WidgetGlassBackgroundRenderer.accentBarColor(focusHue, isDark)
            views.setInt(R.id.widget_focus_bar, "setColorFilter", focusBarColor)
            views.setTextViewText(R.id.widget_focus_name, focus.name)
            views.setTextViewText(
                R.id.widget_focus_time,
                TodayScheduleWidgetHelper.formatDisplayTime(focus),
            )

            if (focus.room.isNotEmpty()) {
                views.setViewVisibility(R.id.widget_focus_room, View.VISIBLE)
                views.setTextViewText(R.id.widget_focus_room, focus.room)
            } else {
                views.setViewVisibility(R.id.widget_focus_room, View.GONE)
            }

            val sectionText = formatSectionLabel(focus)
            if (sectionText.isNotEmpty()) {
                views.setViewVisibility(R.id.widget_focus_section, View.VISIBLE)
                views.setTextViewText(R.id.widget_focus_section, sectionText)
            } else {
                views.setViewVisibility(R.id.widget_focus_section, View.GONE)
            }

            val queueCount = minOf(maxQueueRows, (displayCourses.size - 1).coerceAtLeast(0))
            views.setViewVisibility(
                R.id.widget_focus_divider,
                if (queueCount > 0) View.VISIBLE else View.GONE,
            )

            for (i in QUEUE_ROW_IDS.indices) {
                if (i < queueCount) {
                    val course = displayCourses[i + 1]
                    val hue = WidgetGlassBackgroundRenderer.hueIndexForCourse(
                        course.name,
                        course.colorValue,
                    )
                    val dotColor = WidgetGlassBackgroundRenderer.accentBarColor(hue, isDark)
                    views.setViewVisibility(QUEUE_ROW_IDS[i], View.VISIBLE)
                    views.setInt(QUEUE_DOT_IDS[i], "setColorFilter", dotColor)
                    views.setTextViewText(QUEUE_TIME_IDS[i], formatStartTime(course))
                    views.setTextViewText(QUEUE_NAME_IDS[i], course.name)
                    if (course.room.isNotEmpty()) {
                        views.setViewVisibility(QUEUE_ROOM_IDS[i], View.VISIBLE)
                        views.setTextViewText(QUEUE_ROOM_IDS[i], course.room)
                    } else {
                        views.setViewVisibility(QUEUE_ROOM_IDS[i], View.GONE)
                    }
                } else {
                    views.setViewVisibility(QUEUE_ROW_IDS[i], View.GONE)
                }
            }
        }

        private fun bindCompactContent(
            views: RemoteViews,
            targetDate: LocalDate,
            offsetDays: Int,
            displayCourses: List<WidgetCourse>,
            emptyTitle: String,
            emptySubtitle: String,
            isDark: Boolean,
        ) {
            val capsuleLabel = when (offsetDays) {
                0 -> WEEKDAY_SHORT[(targetDate.dayOfWeek.value - 1).coerceIn(0, 6)]
                1 -> "明天"
                -1 -> "昨天"
                else -> "${targetDate.monthValue}/${targetDate.dayOfMonth}"
            }
            views.setTextViewText(R.id.widget_title, capsuleLabel)

            if (displayCourses.isEmpty()) {
                views.setViewVisibility(R.id.widget_focus_row, View.GONE)
                views.setViewVisibility(R.id.widget_empty_container, View.VISIBLE)
                views.setTextViewText(R.id.widget_empty_title, emptyTitle)
                views.setTextViewText(R.id.widget_empty_subtitle, emptySubtitle)
                return
            }

            views.setViewVisibility(R.id.widget_focus_row, View.VISIBLE)
            views.setViewVisibility(R.id.widget_empty_container, View.GONE)

            val focus = displayCourses[0]
            val focusHue = WidgetGlassBackgroundRenderer.hueIndexForCourse(focus.name, focus.colorValue)
            val focusBarColor = WidgetGlassBackgroundRenderer.accentBarColor(focusHue, isDark)
            views.setInt(R.id.widget_focus_bar, "setColorFilter", focusBarColor)
            views.setTextViewText(R.id.widget_focus_name, focus.name)

            val timeText = TodayScheduleWidgetHelper.formatDisplayTime(focus)
            val metaText = when {
                focus.room.isNotEmpty() && timeText.isNotEmpty() -> "${focus.room} · $timeText"
                focus.room.isNotEmpty() -> focus.room
                else -> timeText
            }
            views.setTextViewText(R.id.widget_focus_meta, metaText)
        }

        private fun applyStandardTheme(views: RemoteViews, isDark: Boolean) {
            val primary = if (isDark) COLOR_PRIMARY_DARK else COLOR_PRIMARY_LIGHT
            val secondary = if (isDark) COLOR_SECONDARY_DARK else COLOR_SECONDARY_LIGHT
            val weak = if (isDark) COLOR_WEAK_DARK else COLOR_WEAK_LIGHT
            val divider = if (isDark) COLOR_DIVIDER_DARK else COLOR_DIVIDER_LIGHT
            val iconColor = if (isDark) COLOR_ICON_DARK else COLOR_ICON_LIGHT
            val capsuleRes = if (isDark) {
                R.drawable.widget_renai_capsule_dark
            } else {
                R.drawable.widget_renai_capsule_light
            }

            views.setInt(R.id.widget_topbar_capsule, "setBackgroundResource", capsuleRes)
            views.setInt(R.id.widget_capsule_div_1, "setBackgroundColor", divider)
            views.setInt(R.id.widget_capsule_div_2, "setBackgroundColor", divider)
            views.setInt(R.id.widget_focus_divider, "setBackgroundColor", divider)

            views.setTextColor(R.id.widget_title, weak)
            views.setInt(R.id.widget_prev_day, "setColorFilter", iconColor)
            views.setInt(R.id.widget_next_day, "setColorFilter", iconColor)
            views.setInt(R.id.widget_refresh, "setColorFilter", iconColor)

            views.setTextColor(R.id.widget_focus_name, primary)
            views.setTextColor(R.id.widget_focus_time, secondary)
            views.setTextColor(R.id.widget_focus_room, primary)
            views.setTextColor(R.id.widget_focus_section, weak)

            for (i in QUEUE_ROW_IDS.indices) {
                views.setTextColor(QUEUE_TIME_IDS[i], secondary)
                views.setTextColor(QUEUE_NAME_IDS[i], primary)
                views.setTextColor(QUEUE_ROOM_IDS[i], secondary)
            }

            views.setTextColor(R.id.widget_empty_title, primary)
            views.setTextColor(R.id.widget_empty_subtitle, weak)
        }

        private fun applyCompactTheme(views: RemoteViews, isDark: Boolean) {
            val primary = if (isDark) COLOR_PRIMARY_DARK else COLOR_PRIMARY_LIGHT
            val secondary = if (isDark) COLOR_SECONDARY_DARK else COLOR_SECONDARY_LIGHT
            val weak = if (isDark) COLOR_WEAK_DARK else COLOR_WEAK_LIGHT
            val iconColor = if (isDark) COLOR_ICON_DARK else COLOR_ICON_LIGHT
            val capsuleRes = if (isDark) {
                R.drawable.widget_renai_capsule_compact_dark
            } else {
                R.drawable.widget_renai_capsule_compact_light
            }

            views.setInt(R.id.widget_topbar_capsule, "setBackgroundResource", capsuleRes)
            views.setTextColor(R.id.widget_title, secondary)
            views.setInt(R.id.widget_prev_day, "setColorFilter", iconColor)
            views.setInt(R.id.widget_next_day, "setColorFilter", iconColor)

            views.setTextColor(R.id.widget_focus_name, primary)
            views.setTextColor(R.id.widget_focus_meta, secondary)
            views.setTextColor(R.id.widget_empty_title, primary)
            views.setTextColor(R.id.widget_empty_subtitle, weak)
        }

        private fun formatMinimalHeading(
            today: LocalDate,
            targetDate: LocalDate,
            offsetDays: Int,
            week: Int?,
            maxWeek: Int,
        ): String {
            if (offsetDays != 0) {
                return TodayScheduleWidgetHelper.formatHeading(today, targetDate, week, maxWeek)
            }
            val weekday = WEEKDAY_SHORT[(targetDate.dayOfWeek.value - 1).coerceIn(0, 6)]
            val weekLabel = when {
                week == null -> ""
                week in 1..maxWeek -> "第${week}周"
                else -> "非教学周"
            }
            return if (weekLabel.isNotEmpty()) "$weekday · $weekLabel" else weekday
        }

        private fun formatStartTime(course: WidgetCourse): String {
            val time = course.time.trim()
            if (time.isNotEmpty() && !time.contains("-")) {
                return time
            }
            val range = course.timeRange.trim()
            if (range.contains("-")) {
                val start = range.substringBefore("-").trim()
                if (start.isNotEmpty()) return start
            }
            return time.ifEmpty { course.section.trim() }
        }

        private fun formatSectionLabel(course: WidgetCourse): String {
            if (course.section.isNotEmpty()) {
                return if (course.section.contains("节")) {
                    course.section
                } else {
                    "第${course.section}节"
                }
            }
            if (course.start > 0 && course.end >= course.start) {
                return if (course.start == course.end) {
                    "第${course.start}节"
                } else {
                    "第${course.start}-${course.end}节"
                }
            }
            return ""
        }

        private fun prioritizeCoursesForDisplay(
            courses: List<WidgetCourse>,
            offsetDays: Int,
        ): List<WidgetCourse> {
            if (courses.size <= 1 || offsetDays != 0) return courses
            val now = LocalTime.now()
            val upcomingIdx = courses.indexOfFirst { course ->
                val endTime = parseEndTime(course.timeRange)
                endTime == null || endTime.isAfter(now)
            }
            return if (upcomingIdx > 0) {
                courses.subList(upcomingIdx, courses.size)
            } else {
                courses
            }
        }

        private fun parseEndTime(timeRange: String): LocalTime? {
            val trimmed = timeRange.trim()
            if (!trimmed.contains("-")) return null
            val endPart = trimmed.substringAfter("-").trim()
            return runCatching { LocalTime.parse(endPart) }.getOrNull()
        }

        private fun emptyStateCopyForDay(offsetDays: Int): Pair<String, String> {
            return when (offsetDays) {
                0 -> "今日无课" to "好好休息，点击查看完整课表"
                1 -> "明天无课" to "提前安排自由时间"
                -1 -> "昨天无课" to "点击顶栏日期回到今天"
                else -> "当日无课" to "好好休息，点击查看完整课表"
            }
        }

        private fun bindClickIntents(
            context: Context,
            views: RemoteViews,
            id: Int,
            isCompact: Boolean,
        ) {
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
            views.setOnClickPendingIntent(R.id.widget_bg_image, openPending)
            views.setOnClickPendingIntent(R.id.widget_empty_container, openPending)
            if (isCompact) {
                views.setOnClickPendingIntent(R.id.widget_focus_row, openPending)
            } else {
                views.setOnClickPendingIntent(R.id.widget_courses_container, openPending)
            }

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
            if (!isCompact) {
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

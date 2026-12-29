package io.github.yoim1ya2.renaicampus.widget

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.view.View
import android.widget.RemoteViews
import io.github.yoim1ya2.renaicampus.MainActivity
import io.github.yoim1ya2.renaicampus.R
import org.json.JSONArray
import java.time.DayOfWeek
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.temporal.ChronoUnit
import java.time.temporal.TemporalAdjusters

/** Timeline widget driven solely by the app's local schedule cache. */
class TodayScheduleWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        ids.forEach { render(context, manager, it) }
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        if (intent.action in REFRESH_ACTIONS) {
            val manager = AppWidgetManager.getInstance(context)
            val ids = manager.getAppWidgetIds(ComponentName(context, TodayScheduleWidgetProvider::class.java))
            ids.forEach { render(context, manager, it) }
        }
    }

    companion object {
        const val ACTION_REFRESH = "io.github.yoim1ya2.renaicampus.widget.REFRESH_SCHEDULE"
        private val REFRESH_ACTIONS = setOf(
            ACTION_REFRESH,
            Intent.ACTION_DATE_CHANGED,
            Intent.ACTION_BOOT_COMPLETED,
            Intent.ACTION_TIME_CHANGED,
            Intent.ACTION_TIMEZONE_CHANGED,
            Intent.ACTION_MY_PACKAGE_REPLACED,
        )
        private const val PREFS = "HomeWidgetPreferences"
        private const val KEY = "today_schedule_json"

        private fun render(context: Context, manager: AppWidgetManager, id: Int) {
            val views = RemoteViews(context.packageName, R.layout.widget_renai_today)
            val raw = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getString(KEY, null)
            var heading = "仁爱校园 · 今日课表"
            var lines = ""
            var message = "尚未同步课表，打开应用登录教务并刷新"
            try {
                val data = raw?.let { org.json.JSONObject(it) }
                if (data != null && data.optString("state") == "synced") {
                    val today = LocalDateTime.now().toLocalDate()
                    val start = runCatching { LocalDate.parse(data.optString("semesterStart")) }.getOrNull()
                    val maxWeek = data.optInt("maxWeek", 20).coerceAtLeast(1)
                    val week = if (start != null) {
                        val startMonday = start.with(TemporalAdjusters.previousOrSame(DayOfWeek.MONDAY))
                        Math.floorDiv(ChronoUnit.DAYS.between(startMonday, today), 7L).toInt() + 1
                    } else data.optInt("week", 1)
                    if (week !in 1..maxWeek) {
                        heading = "仁爱校园 · 非教学周"
                        message = if (week < 1) {
                            "尚未开学，当前为非教学周"
                        } else {
                            "本学期教学周已结束，当前为假期"
                        }
                    } else {
                        heading = "仁爱校园 · 第 $week 周 · 今日课表"
                        val out = ArrayList<String>()
                        val courses: JSONArray = data.optJSONArray("courses") ?: JSONArray()
                        for (i in 0 until courses.length()) {
                            val c = courses.optJSONObject(i) ?: continue
                            if (c.optInt("day") != today.dayOfWeek.value) continue
                            val weeks = c.optJSONArray("weeks")
                            if (weeks != null && weeks.length() > 0 &&
                                (0 until weeks.length()).none { weeks.optInt(it) == week }) continue
                            val name = c.optString("name").trim()
                            if (name.isEmpty()) continue
                            val time = c.optString("time").trim()
                            val room = c.optString("room").trim()
                            // The launcher widget is compact: keep each lesson on
                            // one line (no teacher) so a normal-height widget shows
                            // all three lessons instead of clipping the last one.
                            val shortName = if (name.length > 11) name.take(10) + "…" else name
                            val shortRoom = if (room.length > 8) room.take(7) + "…" else room
                            out.add((if (time.isNotEmpty()) "$time  " else "") + shortName +
                                if (shortRoom.isNotEmpty()) "  @$shortRoom" else "")
                        }
                        if (out.isEmpty()) message = "今天没有课程，好好休息" else {
                            lines = if (out.size <= 3) out.joinToString("\n")
                                else out.take(2).joinToString("\n") + "\n另有 ${out.size - 2} 门课，点开查看"
                        }
                    }
                }
            } catch (_: Exception) {
                message = "课表缓存读取失败，请打开应用刷新"
            }
            views.setTextViewText(R.id.widget_title, heading)
            views.setTextViewText(R.id.widget_courses, lines)
            views.setViewVisibility(R.id.widget_courses, if (lines.isEmpty()) View.GONE else View.VISIBLE)
            views.setViewVisibility(R.id.widget_empty, if (lines.isEmpty()) View.VISIBLE else View.GONE)
            views.setTextViewText(R.id.widget_empty, message)
            val open = Intent(context, MainActivity::class.java).apply {
                action = Intent.ACTION_VIEW
                data = Uri.parse("newclass://schedule")
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
            }
            views.setOnClickPendingIntent(R.id.widget_root, PendingIntent.getActivity(
                context, 10, open, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            ))
            val refresh = Intent(context, TodayScheduleWidgetProvider::class.java).setAction(ACTION_REFRESH)
            views.setOnClickPendingIntent(R.id.widget_refresh, PendingIntent.getBroadcast(
                context, 11, refresh, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            ))
            manager.updateAppWidget(id, views)
        }
    }
}

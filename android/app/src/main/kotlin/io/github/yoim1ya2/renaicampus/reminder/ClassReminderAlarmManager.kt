package io.github.yoim1ya2.renaicampus.reminder

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.PowerManager
import java.time.ZonedDateTime

/**
 * Coordinates AlarmManager scheduling (exclusively via permission-free
 * `setAndAllowWhileIdle`), alarm trigger dispatch, deduplication, and
 * status snapshots for Flutter.
 */
internal object ClassReminderAlarmManager {
    const val ACTION_TRIGGER = "io.github.yoim1ya2.renaicampus.reminder.ACTION_TRIGGER"
    private const val ALARM_REQUEST_CODE = 8101

    fun reschedule(context: Context): NextSchedulePlan? {
        val appContext = context.applicationContext
        val settings = ClassReminderPrefs.loadSettings(appContext)
        if (!settings.enabled) {
            cancelAlarm(appContext)
            return null
        }

        ClassReminderNotifier.ensureChannels(appContext)
        val now = ZonedDateTime.now()
        val nowMillis = now.toInstant().toEpochMilli()
        val projection = ScheduleProjectionStore.load(appContext)
        val sentKeys = ClassReminderPrefs.loadActiveSentKeys(appContext, nowMillis)
        val plan = ClassReminderScheduler.computeNextPlan(
            projection = projection,
            now = now,
            leadMinutes = settings.leadMinutes,
            sentKeys = sentKeys,
        )

        scheduleAlarm(appContext, plan.triggerAtMillis)
        return plan
    }

    fun handleAlarmTriggered(context: Context) {
        val appContext = context.applicationContext
        val settings = ClassReminderPrefs.loadSettings(appContext)
        if (!settings.enabled) {
            cancelAlarm(appContext)
            return
        }

        val now = ZonedDateTime.now()
        val nowMillis = now.toInstant().toEpochMilli()
        val projection = ScheduleProjectionStore.load(appContext)
        val sentKeys = ClassReminderPrefs.loadActiveSentKeys(appContext, nowMillis)

        if (ClassReminderNotifier.areNotificationsEnabled(appContext)) {
            val dueEvents = ClassReminderScheduler.findDueEvents(
                projection = projection,
                now = now,
                leadMinutes = settings.leadMinutes,
                sentKeys = sentKeys,
            )
            if (dueEvents.isNotEmpty()) {
                val dispatchedKeys = mutableListOf<String>()
                for (event in dueEvents) {
                    val sent = ClassReminderNotifier.showClassReminder(
                        context = appContext,
                        event = event,
                        leadMinutes = settings.leadMinutes,
                        alertMode = settings.alertMode,
                    )
                    if (sent) {
                        dispatchedKeys.add(event.dedupKey)
                    }
                }
                if (dispatchedKeys.isNotEmpty()) {
                    ClassReminderPrefs.markSent(appContext, dispatchedKeys, nowMillis)
                }
            }
        }

        reschedule(appContext)
    }

    fun isIgnoringBatteryOptimizations(context: Context): Boolean {
        val appContext = context.applicationContext
        val powerManager = appContext.getSystemService(Context.POWER_SERVICE) as? PowerManager
            ?: return false
        return runCatching {
            powerManager.isIgnoringBatteryOptimizations(appContext.packageName)
        }.getOrDefault(false)
    }

    fun buildStatusMap(context: Context): Map<String, Any?> {
        val appContext = context.applicationContext
        val settings = ClassReminderPrefs.loadSettings(appContext)
        val now = ZonedDateTime.now()
        val nowMillis = now.toInstant().toEpochMilli()
        val projection = ScheduleProjectionStore.load(appContext)
        val sentKeys = ClassReminderPrefs.loadActiveSentKeys(appContext, nowMillis)
        val plan = ClassReminderScheduler.computeNextPlan(
            projection = projection,
            now = now,
            leadMinutes = settings.leadMinutes,
            sentKeys = sentKeys,
        )

        val nextReminderMap: Map<String, Any?>? = if (!plan.isFallbackCheck && plan.events.isNotEmpty()) {
            val first = plan.events.first()
            linkedMapOf<String, Any?>(
                "courseName" to first.course.name,
                "triggerAtMillis" to first.triggerAtMillis,
                "triggerText" to ClassReminderScheduler.formatPreviewTime(first.triggerAtMillis, now),
                "classTime" to first.displayTimeRange,
                "room" to first.course.room,
                "concurrentCount" to plan.events.size,
            )
        } else {
            null
        }

        return linkedMapOf<String, Any?>(
            "enabled" to settings.enabled,
            "leadMinutes" to settings.leadMinutes,
            "alertMode" to settings.alertMode,
            "notificationsEnabled" to ClassReminderNotifier.areNotificationsEnabled(appContext),
            "isIgnoringBatteryOptimizations" to isIgnoringBatteryOptimizations(appContext),
            "nextReminder" to nextReminderMap,
        )
    }

    private fun scheduleAlarm(context: Context, triggerAtMillis: Long) {
        runCatching {
            val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager
                ?: return
            val pendingIntent = alarmPendingIntent(context)
            alarmManager.setAndAllowWhileIdle(
                AlarmManager.RTC_WAKEUP,
                triggerAtMillis,
                pendingIntent,
            )
        }
    }

    fun cancelAlarm(context: Context) {
        runCatching {
            val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager
                ?: return
            alarmManager.cancel(alarmPendingIntent(context))
        }
    }

    private fun alarmPendingIntent(context: Context): PendingIntent {
        val intent = Intent(context, ClassReminderReceiver::class.java).apply {
            action = ACTION_TRIGGER
        }
        return PendingIntent.getBroadcast(
            context,
            ALARM_REQUEST_CODE,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }
}

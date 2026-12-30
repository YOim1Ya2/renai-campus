package io.github.yoim1ya2.renaicampus.reminder

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.media.AudioAttributes
import android.media.RingtoneManager
import android.net.Uri
import android.os.Build
import android.os.SystemClock
import android.view.View
import android.widget.RemoteViews
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import io.github.yoim1ya2.renaicampus.MainActivity
import io.github.yoim1ya2.renaicampus.R

/**
 * Dispatches high-priority heads-up class reminder notifications using 3 stable
 * Android 8.0+ channels (`sound_vibrate`, `vibrate_only`, `silent`) and
 * `DecoratedCustomViewStyle` with transparent RemoteViews, unified Warm Paper
 * Emerald accents, live countdown `Chronometer`, and automatic post-start
 * expiration.
 */
internal object ClassReminderNotifier {
    const val CHANNEL_SOUND_VIBRATE = "renai_class_reminder_sound_vibrate"
    const val CHANNEL_VIBRATE_ONLY = "renai_class_reminder_vibrate_only"
    const val CHANNEL_SILENT = "renai_class_reminder_silent"

    private val VIBRATION_PATTERN = longArrayOf(0L, 220L, 120L, 220L)
    private const val SCHEDULE_DEEP_LINK = "newclass://schedule"

    fun channelIdFor(alertMode: String): String {
        return when (ClassReminderScheduler.sanitizeAlertMode(alertMode)) {
            ClassReminderScheduler.MODE_VIBRATE_ONLY -> CHANNEL_VIBRATE_ONLY
            ClassReminderScheduler.MODE_SILENT -> CHANNEL_SILENT
            else -> CHANNEL_SOUND_VIBRATE
        }
    }

    fun areNotificationsEnabled(context: Context): Boolean {
        val appContext = context.applicationContext
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            val granted = ContextCompat.checkSelfPermission(
                appContext,
                Manifest.permission.POST_NOTIFICATIONS,
            ) == PackageManager.PERMISSION_GRANTED
            if (!granted) return false
        }
        return NotificationManagerCompat.from(appContext).areNotificationsEnabled()
    }

    fun ensureChannels(context: Context) {
        val manager = context.applicationContext
            .getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
            ?: return

        val defaultSoundUri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
        val audioAttrs = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_NOTIFICATION_EVENT)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build()

        val soundVibrate = NotificationChannel(
            CHANNEL_SOUND_VIBRATE,
            "上课提醒（响铃与震动）",
            NotificationManager.IMPORTANCE_HIGH,
        ).apply {
            description = "课前高优先级横幅提醒，伴随提示音与震动"
            setSound(defaultSoundUri, audioAttrs)
            enableVibration(true)
            vibrationPattern = VIBRATION_PATTERN
            lockscreenVisibility = Notification.VISIBILITY_PUBLIC
            setShowBadge(true)
        }

        val vibrateOnly = NotificationChannel(
            CHANNEL_VIBRATE_ONLY,
            "上课提醒（仅震动）",
            NotificationManager.IMPORTANCE_HIGH,
        ).apply {
            description = "课前高优先级横幅提醒，静音仅震动"
            setSound(null, null)
            enableVibration(true)
            vibrationPattern = VIBRATION_PATTERN
            lockscreenVisibility = Notification.VISIBILITY_PUBLIC
            setShowBadge(true)
        }

        val silent = NotificationChannel(
            CHANNEL_SILENT,
            "上课提醒（静音横幅）",
            NotificationManager.IMPORTANCE_HIGH,
        ).apply {
            description = "课前高优先级横幅提醒，无声无震动"
            setSound(null, null)
            enableVibration(false)
            lockscreenVisibility = Notification.VISIBILITY_PUBLIC
            setShowBadge(true)
        }

        manager.createNotificationChannels(listOf(soundVibrate, vibrateOnly, silent))
    }

    fun showClassReminder(
        context: Context,
        event: ReminderCourseEvent,
        leadMinutes: Int,
        alertMode: String,
    ): Boolean {
        val effectiveLead = ClassReminderScheduler.sanitizeLeadMinutes(leadMinutes)
        val notificationId = ClassReminderScheduler.notificationIdFor(event.dedupKey)
        return postNotification(
            context = context,
            notificationId = notificationId,
            courseName = event.course.name.trim(),
            timeText = event.displayTimeRange.trim(),
            room = event.course.room.trim(),
            teacher = event.course.teacher.trim(),
            section = event.course.section.trim(),
            startSection = event.course.start,
            endSection = event.course.end,
            classStartMillis = event.classStartMillis,
            leadMinutes = effectiveLead,
            isTest = false,
            alertMode = alertMode,
        )
    }

    fun sendTestNotification(
        context: Context,
        leadMinutes: Int,
        alertMode: String,
    ): Boolean {
        val effectiveLead = ClassReminderScheduler.sanitizeLeadMinutes(leadMinutes)
        val simulatedStartMillis = System.currentTimeMillis() + effectiveLead * 60_000L
        return postNotification(
            context = context,
            notificationId = ClassReminderScheduler.TEST_NOTIFICATION_ID,
            courseName = "高等数学",
            timeText = "08:00-09:35",
            room = "教学楼 A201",
            teacher = "张明",
            section = "1-2",
            startSection = 1,
            endSection = 2,
            classStartMillis = simulatedStartMillis,
            leadMinutes = effectiveLead,
            isTest = true,
            alertMode = alertMode,
        )
    }

    private fun postNotification(
        context: Context,
        notificationId: Int,
        courseName: String,
        timeText: String,
        room: String,
        teacher: String,
        section: String,
        startSection: Int,
        endSection: Int,
        classStartMillis: Long?,
        leadMinutes: Int,
        isTest: Boolean,
        alertMode: String,
    ): Boolean {
        val appContext = context.applicationContext
        if (!areNotificationsEnabled(appContext)) return false
        ensureChannels(appContext)

        val normalizedMode = ClassReminderScheduler.sanitizeAlertMode(alertMode)
        val channelId = channelIdFor(normalizedMode)
        val pendingIntent = buildOpenSchedulePendingIntent(appContext, notificationId)

        val nowWallMillis = System.currentTimeMillis()
        val nowElapsedRealtime = SystemClock.elapsedRealtime()
        val remainingMillis = ClassReminderStyleHelper.resolveRemainingMillis(
            classStartMillis = classStartMillis,
            nowWallMillis = nowWallMillis,
            leadMinutes = leadMinutes,
        )
        val chronometerBase = ClassReminderStyleHelper.resolveChronometerBase(
            remainingMillis = remainingMillis,
            nowElapsedRealtime = nowElapsedRealtime,
        )
        val timeoutAfterMillis = ClassReminderStyleHelper.resolveTimeoutAfterMillis(remainingMillis)

        val safeCourseName = courseName.trim().ifEmpty { "课程提醒" }
        val fallbackTitle = ClassReminderStyleHelper.formatFallbackTitle(
            courseName = safeCourseName,
            leadMinutes = leadMinutes,
            isTest = isTest,
        )
        val metaLine = ClassReminderStyleHelper.formatMetaLine(room = room, timeText = timeText)
        val teacherLabel = ClassReminderStyleHelper.formatTeacherLabel(teacher)
        val sectionLabel = ClassReminderStyleHelper.formatSectionLabel(
            section = section,
            start = startSection,
            end = endSection,
            displayTimeRange = timeText,
        )
        val fallbackBody = ClassReminderStyleHelper.formatFallbackBody(
            room = room,
            timeText = timeText,
            teacher = teacher,
        )
        val accentColor = ClassReminderStyleHelper.resolveAccentColor(
            isDark = ClassReminderStyleHelper.isSystemNightMode(appContext),
        )

        val builder = NotificationCompat.Builder(appContext, channelId)
            .setSmallIcon(R.drawable.ic_stat_notice)
            .setColor(accentColor)
            .setContentTitle(fallbackTitle)
            .setContentText(fallbackBody)
            .setCategory(NotificationCompat.CATEGORY_REMINDER)
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setAutoCancel(true)
            .setTimeoutAfter(timeoutAfterMillis)
            .setContentIntent(pendingIntent)
            .addAction(0, "查看课表", pendingIntent)
            .setWhen(nowWallMillis)
            .setShowWhen(true)

        ClassReminderStyleHelper.resolveSubText(isTest)?.let { subText ->
            builder.setSubText(subText)
        }

        val customViews = try {
            buildCollapsedViews(
                context = appContext,
                courseName = safeCourseName,
                metaLine = metaLine,
                chronometerBase = chronometerBase,
            ) to buildExpandedViews(
                context = appContext,
                courseName = safeCourseName,
                metaLine = metaLine,
                hasRoom = room.isNotBlank(),
                teacherLabel = teacherLabel,
                sectionLabel = sectionLabel,
                chronometerBase = chronometerBase,
            )
        } catch (_: Throwable) {
            null
        }

        if (customViews != null) {
            builder
                .setStyle(NotificationCompat.DecoratedCustomViewStyle())
                .setCustomContentView(customViews.first)
                .setCustomBigContentView(customViews.second)
        } else {
            builder.setStyle(NotificationCompat.BigTextStyle().bigText(fallbackBody))
        }

        when (normalizedMode) {
            ClassReminderScheduler.MODE_SOUND_VIBRATE -> {
                builder.setDefaults(NotificationCompat.DEFAULT_SOUND or NotificationCompat.DEFAULT_VIBRATE)
            }
            ClassReminderScheduler.MODE_VIBRATE_ONLY -> {
                builder.setSound(null)
                builder.setVibrate(VIBRATION_PATTERN)
            }
            ClassReminderScheduler.MODE_SILENT -> {
                builder.setSilent(true)
            }
        }

        return try {
            NotificationManagerCompat.from(appContext).notify(notificationId, builder.build())
            true
        } catch (_: SecurityException) {
            false
        } catch (_: Exception) {
            false
        }
    }

    private fun buildCollapsedViews(
        context: Context,
        courseName: String,
        metaLine: String,
        chronometerBase: Long,
    ): RemoteViews {
        return RemoteViews(context.packageName, R.layout.notification_class_reminder_collapsed).apply {
            setTextViewText(R.id.notification_course_name, courseName)
            setChronometer(
                R.id.notification_lead_chronometer,
                chronometerBase,
                ClassReminderStyleHelper.COLLAPSED_COUNTDOWN_FORMAT,
                true,
            )
            setChronometerCountDown(R.id.notification_lead_chronometer, true)
            if (metaLine.isNotEmpty()) {
                setViewVisibility(R.id.notification_meta, View.VISIBLE)
                setTextViewText(R.id.notification_meta, metaLine)
            } else {
                setViewVisibility(R.id.notification_meta, View.GONE)
            }
        }
    }

    private fun buildExpandedViews(
        context: Context,
        courseName: String,
        metaLine: String,
        hasRoom: Boolean,
        teacherLabel: String,
        sectionLabel: String,
        chronometerBase: Long,
    ): RemoteViews {
        return RemoteViews(context.packageName, R.layout.notification_class_reminder_expanded).apply {
            setChronometer(
                R.id.notification_lead_chronometer,
                chronometerBase,
                ClassReminderStyleHelper.EXPANDED_COUNTDOWN_FORMAT,
                true,
            )
            setChronometerCountDown(R.id.notification_lead_chronometer, true)
            if (sectionLabel.isNotEmpty()) {
                setViewVisibility(R.id.notification_section_label, View.VISIBLE)
                setTextViewText(R.id.notification_section_label, sectionLabel)
            } else {
                setViewVisibility(R.id.notification_section_label, View.GONE)
            }
            setTextViewText(R.id.notification_course_name, courseName)
            if (metaLine.isNotEmpty()) {
                setViewVisibility(R.id.notification_location_row, View.VISIBLE)
                setImageViewResource(
                    R.id.notification_location_icon,
                    if (hasRoom) R.drawable.ic_notification_location else R.drawable.ic_notification_clock,
                )
                setTextViewText(R.id.notification_meta, metaLine)
            } else {
                setViewVisibility(R.id.notification_location_row, View.GONE)
            }
            if (teacherLabel.isNotEmpty()) {
                setViewVisibility(R.id.notification_teacher_row, View.VISIBLE)
                setTextViewText(R.id.notification_teacher, teacherLabel)
            } else {
                setViewVisibility(R.id.notification_teacher_row, View.GONE)
            }
        }
    }

    private fun buildOpenSchedulePendingIntent(
        context: Context,
        requestCode: Int,
    ): PendingIntent {
        val intent = Intent(context, MainActivity::class.java).apply {
            action = Intent.ACTION_VIEW
            data = Uri.parse(SCHEDULE_DEEP_LINK)
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or
                Intent.FLAG_ACTIVITY_CLEAR_TOP or
                Intent.FLAG_ACTIVITY_SINGLE_TOP
        }
        return PendingIntent.getActivity(
            context,
            requestCode,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }
}

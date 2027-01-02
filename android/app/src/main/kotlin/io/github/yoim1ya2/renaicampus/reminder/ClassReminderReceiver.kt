package io.github.yoim1ya2.renaicampus.reminder

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * Receives scheduled class reminder alarms, dispatches due high-priority
 * notifications with deduplication, and immediately chains the next alarm.
 */
class ClassReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        if (intent?.action != ClassReminderAlarmManager.ACTION_TRIGGER) return
        ClassReminderAlarmManager.handleAlarmTriggered(context.applicationContext)
    }
}

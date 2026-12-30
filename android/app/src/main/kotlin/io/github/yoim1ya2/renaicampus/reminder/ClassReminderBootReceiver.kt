package io.github.yoim1ya2.renaicampus.reminder

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * Idempotently restores the scheduled class reminder alarm after device reboot,
 * app upgrade, manual clock adjustments, or timezone changes.
 */
class ClassReminderBootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        val action = intent?.action ?: return
        if (action !in RESCHEDULE_ACTIONS) return
        ClassReminderAlarmManager.reschedule(context.applicationContext)
    }

    companion object {
        private val RESCHEDULE_ACTIONS = setOf(
            Intent.ACTION_BOOT_COMPLETED,
            Intent.ACTION_MY_PACKAGE_REPLACED,
            Intent.ACTION_TIME_CHANGED,
            Intent.ACTION_TIMEZONE_CHANGED,
        )
    }
}

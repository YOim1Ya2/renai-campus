package io.github.yoim1ya2.renaicampus.reminder

import android.content.Context
import org.json.JSONObject

internal data class ClassReminderSettings(
    val enabled: Boolean,
    val leadMinutes: Int,
    val alertMode: String,
)

/**
 * Isolated SharedPreferences store for class reminder settings and deduplication history.
 */
internal object ClassReminderPrefs {
    private const val PREFS_NAME = "RenaiClassReminderPrefs"
    private const val KEY_ENABLED = "enabled"
    private const val KEY_LEAD_MINUTES = "lead_minutes"
    private const val KEY_ALERT_MODE = "alert_mode"
    private const val KEY_SENT_RECORDS = "sent_records_json"

    private fun prefs(context: Context) =
        context.applicationContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

    fun loadSettings(context: Context): ClassReminderSettings {
        val sp = prefs(context)
        return ClassReminderSettings(
            enabled = sp.getBoolean(KEY_ENABLED, false),
            leadMinutes = ClassReminderScheduler.sanitizeLeadMinutes(
                sp.getInt(KEY_LEAD_MINUTES, ClassReminderScheduler.DEFAULT_LEAD_MINUTES),
            ),
            alertMode = ClassReminderScheduler.sanitizeAlertMode(
                sp.getString(KEY_ALERT_MODE, ClassReminderScheduler.MODE_SOUND_VIBRATE),
            ),
        )
    }

    fun updateSettings(
        context: Context,
        enabled: Boolean? = null,
        leadMinutes: Int? = null,
        alertMode: String? = null,
    ): ClassReminderSettings {
        val current = loadSettings(context)
        val next = ClassReminderSettings(
            enabled = enabled ?: current.enabled,
            leadMinutes = leadMinutes?.let(ClassReminderScheduler::sanitizeLeadMinutes)
                ?: current.leadMinutes,
            alertMode = alertMode?.let(ClassReminderScheduler::sanitizeAlertMode)
                ?: current.alertMode,
        )
        prefs(context).edit()
            .putBoolean(KEY_ENABLED, next.enabled)
            .putInt(KEY_LEAD_MINUTES, next.leadMinutes)
            .putString(KEY_ALERT_MODE, next.alertMode)
            .apply()
        return next
    }

    fun loadActiveSentKeys(context: Context, nowMillis: Long): Set<String> {
        val records = loadSentRecords(context)
        val pruned = ClassReminderScheduler.pruneExpiredSentRecords(records, nowMillis)
        if (pruned.size != records.size) {
            saveSentRecords(context, pruned)
        }
        return pruned.keys
    }

    fun markSent(context: Context, dedupKeys: Collection<String>, nowMillis: Long) {
        if (dedupKeys.isEmpty()) return
        val existing = ClassReminderScheduler.pruneExpiredSentRecords(
            loadSentRecords(context),
            nowMillis,
        ).toMutableMap()
        for (key in dedupKeys) {
            existing[key] = nowMillis
        }
        saveSentRecords(context, existing)
    }

    private fun loadSentRecords(context: Context): Map<String, Long> {
        val raw = prefs(context).getString(KEY_SENT_RECORDS, null) ?: return emptyMap()
        return try {
            val obj = JSONObject(raw)
            val result = LinkedHashMap<String, Long>(obj.length())
            val keys = obj.keys()
            while (keys.hasNext()) {
                val key = keys.next()
                val value = obj.optLong(key, -1L)
                if (value > 0L) {
                    result[key] = value
                }
            }
            result
        } catch (_: Exception) {
            emptyMap()
        }
    }

    private fun saveSentRecords(context: Context, records: Map<String, Long>) {
        val obj = JSONObject()
        for ((key, value) in records) {
            obj.put(key, value)
        }
        prefs(context).edit()
            .putString(KEY_SENT_RECORDS, obj.toString())
            .apply()
    }
}

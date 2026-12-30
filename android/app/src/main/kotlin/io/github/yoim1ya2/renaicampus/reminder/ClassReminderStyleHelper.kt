package io.github.yoim1ya2.renaicampus.reminder

import android.content.Context
import android.content.res.Configuration

/**
 * Pure Kotlin subject-color palette & text formatting helper for custom
 * class reminder notifications. Keeps the exact 8-color Flutter coursePalette
 * and UTF-16 hash without touching TodayScheduleWidgetProvider.
 */
internal object ClassReminderStyleHelper {
    private data class AccentPair(
        val light: Int,
        val dark: Int,
    )

    // Exact 8-color table aligned with Flutter's lib/features/schedule/week_grid_layout.dart.
    private val COURSE_PALETTE: List<AccentPair> = listOf(
        AccentPair(light = 0xFF2563EB.toInt(), dark = 0xFF60A5FA.toInt()),
        AccentPair(light = 0xFF15803D.toInt(), dark = 0xFF34D399.toInt()),
        AccentPair(light = 0xFFB45309.toInt(), dark = 0xFFFBBF24.toInt()),
        AccentPair(light = 0xFF7C3AED.toInt(), dark = 0xFFA78BFA.toInt()),
        AccentPair(light = 0xFFE11D48.toInt(), dark = 0xFFFB7185.toInt()),
        AccentPair(light = 0xFF0F766E.toInt(), dark = 0xFF2DD4BF.toInt()),
        AccentPair(light = 0xFFC2410C.toInt(), dark = 0xFFFB923C.toInt()),
        AccentPair(light = 0xFFA21CAF.toInt(), dark = 0xFFE879F9.toInt()),
    )

    fun isSystemNightMode(context: Context): Boolean {
        return (context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK) ==
            Configuration.UI_MODE_NIGHT_YES
    }

    fun courseColorIndex(courseName: String): Int {
        var hash = 0L
        for (ch in courseName.trim()) {
            hash = (hash * 31L + ch.code.toLong()) and 0x7fffffffL
        }
        return (hash % COURSE_PALETTE.size).toInt()
    }

    fun resolveAccentColor(courseName: String, isDark: Boolean): Int {
        val pair = COURSE_PALETTE[courseColorIndex(courseName)]
        return if (isDark) pair.dark else pair.light
    }

    fun formatFallbackTitle(
        courseName: String,
        leadMinutes: Int,
        isTest: Boolean,
    ): String {
        val minutes = ClassReminderScheduler.sanitizeLeadMinutes(leadMinutes)
        val cleanName = courseName.trim().ifEmpty { "课程提醒" }
        return if (isTest) {
            "测试 · $cleanName · ${minutes}分钟后上课"
        } else {
            "$cleanName · ${minutes}分钟后上课"
        }
    }

    fun formatCollapsedPill(leadMinutes: Int, isTest: Boolean): String {
        val minutes = ClassReminderScheduler.sanitizeLeadMinutes(leadMinutes)
        return if (isTest) "测试 · ${minutes}分钟后" else "${minutes}分钟后"
    }

    fun formatExpandedLeadLabel(leadMinutes: Int, isTest: Boolean): String {
        val minutes = ClassReminderScheduler.sanitizeLeadMinutes(leadMinutes)
        return if (isTest) "测试 · $minutes 分钟后上课" else "$minutes 分钟后上课"
    }

    fun formatMetaLine(timeText: String, room: String): String {
        val cleanTime = timeText.trim()
        val cleanRoom = room.trim()
        return when {
            cleanTime.isNotEmpty() && cleanRoom.isNotEmpty() -> "$cleanTime · $cleanRoom"
            cleanTime.isNotEmpty() -> cleanTime
            else -> cleanRoom
        }
    }
}

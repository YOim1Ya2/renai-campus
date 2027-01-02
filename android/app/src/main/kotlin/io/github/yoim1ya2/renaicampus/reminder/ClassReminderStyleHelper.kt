package io.github.yoim1ya2.renaicampus.reminder

import android.content.Context
import android.content.res.Configuration

/**
 * Pure Kotlin visual token, countdown timing & text formatting helper for
 * class reminder notifications.
 *
 * Uses the unified Warm Paper Emerald (A2) lesson palette aligned with
 * Flutter's `WarmPaper.lesson` (`#15803D`) instead of random high-saturation
 * course hash hues, while keeping body copy delegated to system notification
 * text appearances for reliable light/dark frosted-glass contrast.
 */
internal object ClassReminderStyleHelper {
    const val BRAND_ACCENT_LIGHT: Int = 0xFF157A4B.toInt()
    const val BRAND_ACCENT_DARK: Int = 0xFF34D399.toInt()

    const val TEST_SUB_TEXT: String = "测试预览"
    const val COLLAPSED_COUNTDOWN_FORMAT: String = "%s 后"
    const val EXPANDED_COUNTDOWN_FORMAT: String = "%s 后上课"

    const val AUTO_EXPIRE_AFTER_START_MILLIS: Long = 5L * 60_000L
    const val MIN_TIMEOUT_AFTER_MILLIS: Long = 60_000L

    private val TEACHER_TITLE_SUFFIXES = listOf(
        "老师",
        "教授",
        "讲师",
        "博士",
        "导师",
        "教练",
        "助教",
        "主任",
        "院长",
        "工程师",
    )

    fun isSystemNightMode(context: Context): Boolean {
        return (context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK) ==
            Configuration.UI_MODE_NIGHT_YES
    }

    fun resolveAccentColor(isDark: Boolean): Int {
        return if (isDark) BRAND_ACCENT_DARK else BRAND_ACCENT_LIGHT
    }

    fun resolveSubText(isTest: Boolean): String? {
        return if (isTest) TEST_SUB_TEXT else null
    }

    fun resolveRemainingMillis(
        classStartMillis: Long?,
        nowWallMillis: Long,
        leadMinutes: Int,
    ): Long {
        if (classStartMillis != null) {
            return (classStartMillis - nowWallMillis).coerceAtLeast(0L)
        }
        return ClassReminderScheduler.sanitizeLeadMinutes(leadMinutes) * 60_000L
    }

    fun resolveChronometerBase(
        remainingMillis: Long,
        nowElapsedRealtime: Long,
    ): Long {
        return nowElapsedRealtime + remainingMillis.coerceAtLeast(0L)
    }

    fun resolveTimeoutAfterMillis(remainingMillis: Long): Long {
        return (remainingMillis.coerceAtLeast(0L) + AUTO_EXPIRE_AFTER_START_MILLIS)
            .coerceAtLeast(MIN_TIMEOUT_AFTER_MILLIS)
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

    /**
     * Places classroom location ahead of clock range so students walking to
     * class can scan the room immediately.
     */
    fun formatMetaLine(room: String, timeText: String): String {
        val cleanRoom = room.trim()
        val cleanTime = timeText.trim()
        return when {
            cleanRoom.isNotEmpty() && cleanTime.isNotEmpty() -> "$cleanRoom · $cleanTime"
            cleanRoom.isNotEmpty() -> cleanRoom
            else -> cleanTime
        }
    }

    fun formatFallbackBody(
        room: String,
        timeText: String,
        teacher: String,
    ): String {
        val meta = formatMetaLine(room = room, timeText = timeText)
        val teacherLabel = formatTeacherLabel(teacher)
        return when {
            meta.isNotEmpty() && teacherLabel.isNotEmpty() -> "$meta · $teacherLabel"
            meta.isNotEmpty() -> meta
            else -> teacherLabel
        }
    }

    /**
     * Formats the section badge shown on the top-right of the expanded view.
     * Returns empty when `displayTimeRange` already fell back to section text
     * so the expanded card never duplicates the section label.
     */
    fun formatSectionLabel(
        section: String,
        start: Int,
        end: Int,
        displayTimeRange: String = "",
    ): String {
        if (displayTimeRange.contains("节")) return ""
        if (start > 0 && end >= start) {
            return if (start == end) {
                "第 $start 节"
            } else {
                "第 $start-$end 节"
            }
        }
        val clean = section.trim()
        if (clean.isEmpty()) return ""
        return when {
            clean.startsWith("第") && clean.endsWith("节") -> clean
            clean.endsWith("节") -> "第$clean"
            else -> "第 $clean 节"
        }
    }

    fun formatTeacherLabel(teacher: String): String {
        val clean = teacher.trim()
        if (clean.isEmpty()) return ""
        val hasTitleSuffix = TEACHER_TITLE_SUFFIXES.any { clean.endsWith(it) }
        val isMultipleOrSpaced = clean.any {
            it == ',' || it == '，' || it == '、' || it == '/' || it == ';' || it == '；' || it.isWhitespace()
        }
        return if (hasTitleSuffix || isMultipleOrSpaced) {
            clean
        } else {
            "$clean 老师"
        }
    }
}

package io.github.yoim1ya2.renaicampus.assist

import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.content.pm.PackageManager

/**
 * 快捷助手的偏好设置与保护名单。
 *
 * 只持久化三个键：全局开屏跳过开关、跳过计数、用户白名单。任务、窗口树、节点、坐标、
 * 界面文本和码值均不落盘。同一进程内对计数与集合的读写都在同一把锁内完成，并始终使用副本，
 * 避免 SharedPreferences.getStringSet 返回的共享集合被外部改写。
 */
class CampusAssistPrefs private constructor(context: Context) {

    companion object {
        const val PREFS_NAME = "renai_campus_assist"
        const val KEY_AD_SKIP_ENABLED = "ad_skip_enabled"
        const val KEY_SKIP_COUNT = "skip_count"
        const val KEY_WHITELIST_PACKAGES = "whitelist_packages"

        const val TARGET_PACKAGE = "cn.com.yunma.school.app"
        const val SYSTEM_UI_PACKAGE = "com.android.systemui"
        const val SETTINGS_PACKAGE = "com.android.settings"

        /** 仅在白名单键从未初始化时写入；用户保存的空集合不会回退到这组默认值。 */
        val DEFAULT_USER_WHITELIST: Set<String> = linkedSetOf(
            "com.tencent.mm",
            "com.eg.android.AlipayGphone",
            "com.tencent.mobileqq",
        )

        @Volatile
        private var instance: CampusAssistPrefs? = null

        fun getInstance(context: Context): CampusAssistPrefs {
            val app = context.applicationContext
            return instance ?: synchronized(this) {
                instance ?: CampusAssistPrefs(app).also { instance = it }
            }
        }
    }

    private val appContext: Context = context.applicationContext
    private val prefs: SharedPreferences =
        appContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
    private val lock = Any()
    private var cachedHomePackage: String? = null
    private var cachedHomeResolvedAtMs: Long = 0L

    // ---- 全局开屏跳过 ----

    /** 未写入过该键时默认关闭，遵循无障碍授权页「需单独开启」的承诺。 */
    fun isAdSkipEnabled(): Boolean = synchronized(lock) {
        prefs.getBoolean(KEY_AD_SKIP_ENABLED, false)
    }

    /** 保存全局开屏跳过开关；保存成功返回 true。 */
    fun setAdSkipEnabled(enabled: Boolean): Boolean = synchronized(lock) {
        prefs.edit().putBoolean(KEY_AD_SKIP_ENABLED, enabled).commit()
    }

    fun skipCount(): Int = synchronized(lock) {
        prefs.getInt(KEY_SKIP_COUNT, 0)
    }

    /**
     * 仅在跳过点击已成功提交给系统后调用；每次广告由调用方保证最多一次。
     * 返回递增后的计数。
     */
    fun incrementSkipCount(): Int = synchronized(lock) {
        val current = prefs.getInt(KEY_SKIP_COUNT, 0)
        val next = if (current == Int.MAX_VALUE) current else current + 1
        if (next != current) {
            prefs.edit().putInt(KEY_SKIP_COUNT, next).commit()
        }
        next
    }

    // ---- 白名单 ----

    /** 读取用户名单的副本。首次读取时初始化默认项；已保存的空集合保持为空集合。 */
    fun userWhitelist(): Set<String> = synchronized(lock) {
        readUserWhitelistLocked().toSet()
    }

    /** 保存已经校验并去重的用户名单；空集合是合法值，不能覆盖强制保护项。 */
    fun setUserWhitelist(packages: Collection<String>): Boolean = synchronized(lock) {
        val copy = HashSet(packages)
        prefs.edit().putStringSet(KEY_WHITELIST_PACKAGES, copy).commit()
    }

    /**
     * 强制保护项：本应用、当前默认桌面、系统界面、系统设置。
     * 默认桌面每次都通过 ACTION_MAIN + CATEGORY_HOME 重新计算，系统选择器不算桌面。
     */
    fun forcedProtectedPackages(): Set<String> = synchronized(lock) {
        forcedProtectedPackagesLocked()
    }

    /** 完整有效名单 = 用户名单 ∪ 强制保护项；getStatus 返回该名单。 */
    fun effectiveWhitelist(): Set<String> = synchronized(lock) {
        val merged = LinkedHashSet<String>()
        merged.addAll(forcedProtectedPackagesLocked())
        merged.addAll(readUserWhitelistLocked())
        merged
    }

    /** 白名单表示免于自动跳广告；强制保护项始终命中。 */
    fun isWhitelisted(packageName: String): Boolean = synchronized(lock) {
        if (packageName.isBlank()) return@synchronized false
        if (forcedProtectedPackagesLocked().contains(packageName)) return@synchronized true
        readUserWhitelistLocked().contains(packageName)
    }

    /** 当前默认桌面包名；用于冷启动过渡期忽略 Launcher，避免误取消任务。 */
    fun isDefaultHomePackage(packageName: String): Boolean = synchronized(lock) {
        if (packageName.isBlank()) return@synchronized false
        resolveDefaultHomePackage() == packageName
    }

    private fun readUserWhitelistLocked(): Set<String> {
        if (!prefs.contains(KEY_WHITELIST_PACKAGES)) {
            val defaults = HashSet(DEFAULT_USER_WHITELIST)
            prefs.edit().putStringSet(KEY_WHITELIST_PACKAGES, defaults).commit()
            return defaults
        }
        val stored = prefs.getStringSet(KEY_WHITELIST_PACKAGES, emptySet()) ?: emptySet()
        return HashSet(stored)
    }

    private fun forcedProtectedPackagesLocked(): Set<String> {
        val forced = LinkedHashSet<String>()
        forced.add(appContext.packageName)
        resolveDefaultHomePackage()?.let(forced::add)
        forced.add(SYSTEM_UI_PACKAGE)
        forced.add(SETTINGS_PACKAGE)
        return forced
    }

    private fun resolveDefaultHomePackage(): String? {
        val now = android.os.SystemClock.elapsedRealtime()
        if (cachedHomeResolvedAtMs > 0L && now - cachedHomeResolvedAtMs < 60_000L) {
            return cachedHomePackage
        }
        val pm = appContext.packageManager
        // 仅使用公开 API：按默认 HOME 过滤器解析当前首选桌面；若结果是 Resolver/Chooser 则丢弃。
        val homeIntent = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME)
        val resolved = try {
            pm.resolveActivity(homeIntent, PackageManager.MATCH_DEFAULT_ONLY)
        } catch (_: Exception) {
            null
        }
        val packageName = resolved?.activityInfo?.packageName
        val className = resolved?.activityInfo?.name
        val result = if (packageName != null && isRealHomePackage(packageName, className)) {
            packageName
        } else {
            null
        }
        cachedHomePackage = result
        cachedHomeResolvedAtMs = now
        return result
    }

    private fun isRealHomePackage(packageName: String, className: String?): Boolean {
        if (packageName == "android") return false
        if (packageName == "com.android.internal.app") return false
        val cls = className ?: return true
        if (cls.contains("ResolverActivity", ignoreCase = true)) return false
        if (cls.contains("ChooserActivity", ignoreCase = true)) return false
        if (cls.contains("IntentResolver", ignoreCase = true)) return false
        return true
    }
}

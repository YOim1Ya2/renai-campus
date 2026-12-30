package io.github.yoim1ya2.renaicampus.water

import android.content.Context
import android.content.SharedPreferences
import android.net.Uri
import android.util.Base64
import com.aggapp.core.storage.SafeEncryptedPrefs
import java.util.Locale
import org.json.JSONObject

internal class WaterCodePrefs(context: Context) {
    private val prefs: SharedPreferences = openEncryptedWithMigration(context.applicationContext)

    fun getUrl(): String? = validatedUrl(prefs.getString(KEY_SAVED_URL, null))

    fun saveUrl(raw: String): Boolean {
        val url = validatedUrl(raw) ?: return false
        return prefs.edit()
            .putString(KEY_SAVED_URL, url)
            .remove(KEY_CACHED_UWC_ENTRY_URL)
            .remove(KEY_LEGACY_CACHED_ENTRY_URL)
            .remove(KEY_CACHED_ENTRY_EXP_MS)
            .remove(KEY_CACHED_ENTRY_EXP_PARSED)
            .remove(KEY_LAST_EXCHANGE_AT_MS)
            .remove(KEY_WAF_BLOCKED_UNTIL_MS)
            .commit()
    }

    fun clearUrl(): Boolean = prefs.edit()
        .remove(KEY_SAVED_URL)
        .remove(KEY_CACHED_UWC_ENTRY_URL)
        .remove(KEY_LEGACY_CACHED_ENTRY_URL)
        .remove(KEY_CACHED_ENTRY_EXP_MS)
        .remove(KEY_CACHED_ENTRY_EXP_PARSED)
        .remove(KEY_LAST_EXCHANGE_AT_MS)
        .remove(KEY_WAF_BLOCKED_UNTIL_MS)
        .commit()

    fun getCachedUwcEntryUrl(): String? {
        val raw = prefs.getString(KEY_CACHED_UWC_ENTRY_URL, null)
            ?: prefs.getString(KEY_LEGACY_CACHED_ENTRY_URL, null)
        val cached = validatedUrl(raw) ?: return null
        return cached.takeIf { isPrimaryWaterEntryUrl(it) }
    }

    fun getUsableCachedEntryUrl(nowMs: Long = System.currentTimeMillis()): String? {
        val primary = getUrl()
        if (primary != null && !isAuthExchangeUrl(primary)) return null
        val cached = getCachedUwcEntryUrl() ?: return null
        val token = extractToken(cached) ?: return null
        val jwtExpMs = parseJwtExpMs(token)
        if (jwtExpMs != null) {
            return if (jwtExpMs - nowMs > EXP_SAFETY_MARGIN_MS) cached else null
        }
        val expMs = prefs.getLong(KEY_CACHED_ENTRY_EXP_MS, 0L)
        if (expMs <= 0L) return null
        val expParsed = prefs.getBoolean(KEY_CACHED_ENTRY_EXP_PARSED, false)
        if (expParsed) return null
        val remaining = expMs - nowMs
        return if (remaining > 0L && remaining <= FALLBACK_CACHE_TTL_MS) cached else null
    }

    fun getEffectiveEntryUrl(nowMs: Long = System.currentTimeMillis()): String? =
        getUrl() ?: getUsableCachedEntryUrl(nowMs)

    fun describeCachedJwtState(nowMs: Long = System.currentTimeMillis()): String {
        val primary = getUrl()
        if (primary != null && !isAuthExchangeUrl(primary)) return "direct"
        val cached = getCachedUwcEntryUrl() ?: return "none"
        val token = extractToken(cached) ?: return "none"
        val jwtExpMs = parseJwtExpMs(token)
        if (jwtExpMs != null) {
            val remaining = jwtExpMs - nowMs
            return when {
                remaining <= 0L -> "expired"
                remaining <= EXP_SAFETY_MARGIN_MS -> "expiring"
                else -> "valid"
            }
        }
        val fallbackExpMs = prefs.getLong(KEY_CACHED_ENTRY_EXP_MS, 0L)
        val remaining = fallbackExpMs - nowMs
        return if (remaining > 0L && remaining <= FALLBACK_CACHE_TTL_MS) "unparsed_valid" else "unparsed_expired"
    }

    fun saveCachedUwcEntryUrl(raw: String, nowMs: Long = System.currentTimeMillis()): Boolean {
        val url = validatedUrl(raw) ?: return false
        if (!isPrimaryWaterEntryUrl(url)) return false
        val token = extractToken(url) ?: return false
        val jwtExpMs = parseJwtExpMs(token)
        val expMs = jwtExpMs ?: (nowMs + FALLBACK_CACHE_TTL_MS)
        return prefs.edit()
            .putString(KEY_CACHED_UWC_ENTRY_URL, url)
            .remove(KEY_LEGACY_CACHED_ENTRY_URL)
            .putLong(KEY_CACHED_ENTRY_EXP_MS, expMs)
            .putBoolean(KEY_CACHED_ENTRY_EXP_PARSED, jwtExpMs != null)
            .commit()
    }

    fun clearCachedEntry(): Boolean = prefs.edit()
        .remove(KEY_CACHED_UWC_ENTRY_URL)
        .remove(KEY_LEGACY_CACHED_ENTRY_URL)
        .remove(KEY_CACHED_ENTRY_EXP_MS)
        .remove(KEY_CACHED_ENTRY_EXP_PARSED)
        .commit()

    fun exchangeCooldownRemainingMs(nowMs: Long = System.currentTimeMillis()): Long {
        val last = prefs.getLong(KEY_LAST_EXCHANGE_AT_MS, 0L)
        if (last <= 0L || nowMs < last) return 0L
        val elapsed = nowMs - last
        return (EXCHANGE_COOLDOWN_MS - elapsed).coerceAtLeast(0L)
    }

    fun canExchangeNow(nowMs: Long = System.currentTimeMillis()): Boolean =
        exchangeCooldownRemainingMs(nowMs) == 0L

    fun recordExchangeAttempt(nowMs: Long = System.currentTimeMillis()): Boolean =
        prefs.edit().putLong(KEY_LAST_EXCHANGE_AT_MS, nowMs).commit()

    fun wafCircuitRemainingMs(nowMs: Long = System.currentTimeMillis()): Long {
        val until = prefs.getLong(KEY_WAF_BLOCKED_UNTIL_MS, 0L)
        if (until <= 0L) return 0L
        val remaining = until - nowMs
        if (remaining <= 0L || remaining > WAF_CIRCUIT_BREAKER_MS) return 0L
        return remaining
    }

    fun isWafCircuitOpen(nowMs: Long = System.currentTimeMillis()): Boolean =
        wafCircuitRemainingMs(nowMs) > 0L

    fun recordWafBlocked(nowMs: Long = System.currentTimeMillis()): Boolean =
        prefs.edit().putLong(KEY_WAF_BLOCKED_UNTIL_MS, nowMs + WAF_CIRCUIT_BREAKER_MS).commit()

    fun clearWafCircuit(): Boolean =
        prefs.edit().remove(KEY_WAF_BLOCKED_UNTIL_MS).commit()

    companion object {
        private const val LEGACY_PREFS_NAME = "renai_water_code_prefs"
        private const val ENCRYPTED_PREFS_NAME = "renai_water_code_prefs_enc"
        private val migrationLock = Any()

        private const val KEY_SAVED_URL = "saved_url"
        private const val KEY_CACHED_UWC_ENTRY_URL = "cached_uwc_entry_url"
        private const val KEY_LEGACY_CACHED_ENTRY_URL = "cached_entry_url"
        private const val KEY_CACHED_ENTRY_EXP_MS = "cached_entry_exp_ms"
        private const val KEY_CACHED_ENTRY_EXP_PARSED = "cached_entry_exp_parsed"
        private const val KEY_LAST_EXCHANGE_AT_MS = "last_exchange_at_ms"
        private const val KEY_WAF_BLOCKED_UNTIL_MS = "waf_blocked_until_ms"

        private fun openEncryptedWithMigration(app: Context): SharedPreferences {
            val handle = SafeEncryptedPrefs.open(app, ENCRYPTED_PREFS_NAME)
            val target = handle.prefs
            synchronized(migrationLock) {
                val legacy = app.getSharedPreferences(LEGACY_PREFS_NAME, Context.MODE_PRIVATE)
                val hasLegacyData = legacy.contains(KEY_SAVED_URL) ||
                    legacy.contains(KEY_CACHED_UWC_ENTRY_URL) ||
                    legacy.contains(KEY_LEGACY_CACHED_ENTRY_URL) ||
                    legacy.contains(KEY_CACHED_ENTRY_EXP_MS) ||
                    legacy.contains(KEY_CACHED_ENTRY_EXP_PARSED) ||
                    legacy.contains(KEY_LAST_EXCHANGE_AT_MS) ||
                    legacy.contains(KEY_WAF_BLOCKED_UNTIL_MS)
                if (!hasLegacyData) return target

                val hasEncryptedUrls = target.contains(KEY_SAVED_URL) ||
                    target.contains(KEY_CACHED_UWC_ENTRY_URL) ||
                    target.contains(KEY_LEGACY_CACHED_ENTRY_URL)

                var migratedOk = true
                if (!hasEncryptedUrls) {
                    val editor = target.edit()
                    legacy.getString(KEY_SAVED_URL, null)?.let { editor.putString(KEY_SAVED_URL, it) }
                    legacy.getString(KEY_CACHED_UWC_ENTRY_URL, null)?.let {
                        editor.putString(KEY_CACHED_UWC_ENTRY_URL, it)
                    }
                    legacy.getString(KEY_LEGACY_CACHED_ENTRY_URL, null)?.let {
                        editor.putString(KEY_LEGACY_CACHED_ENTRY_URL, it)
                    }
                    if (legacy.contains(KEY_CACHED_ENTRY_EXP_MS)) {
                        editor.putLong(KEY_CACHED_ENTRY_EXP_MS, legacy.getLong(KEY_CACHED_ENTRY_EXP_MS, 0L))
                    }
                    if (legacy.contains(KEY_CACHED_ENTRY_EXP_PARSED)) {
                        editor.putBoolean(
                            KEY_CACHED_ENTRY_EXP_PARSED,
                            legacy.getBoolean(KEY_CACHED_ENTRY_EXP_PARSED, false),
                        )
                    }
                    if (legacy.contains(KEY_LAST_EXCHANGE_AT_MS)) {
                        editor.putLong(KEY_LAST_EXCHANGE_AT_MS, legacy.getLong(KEY_LAST_EXCHANGE_AT_MS, 0L))
                    }
                    if (legacy.contains(KEY_WAF_BLOCKED_UNTIL_MS)) {
                        editor.putLong(KEY_WAF_BLOCKED_UNTIL_MS, legacy.getLong(KEY_WAF_BLOCKED_UNTIL_MS, 0L))
                    }
                    migratedOk = runCatching { editor.commit() }.getOrDefault(false)
                }

                // 仅在持久化加密库确认落盘成功后，才清理旧明文文件中的敏感与关联字段。
                if (migratedOk && handle.encrypted && handle.persistent) {
                    runCatching {
                        legacy.edit()
                            .remove(KEY_SAVED_URL)
                            .remove(KEY_CACHED_UWC_ENTRY_URL)
                            .remove(KEY_LEGACY_CACHED_ENTRY_URL)
                            .remove(KEY_CACHED_ENTRY_EXP_MS)
                            .remove(KEY_CACHED_ENTRY_EXP_PARSED)
                            .remove(KEY_LAST_EXCHANGE_AT_MS)
                            .remove(KEY_WAF_BLOCKED_UNTIL_MS)
                            .commit()
                    }
                }
            }
            return target
        }

        const val EXP_SAFETY_MARGIN_MS = 5 * 60 * 1000L
        const val FALLBACK_CACHE_TTL_MS = 15 * 60 * 1000L
        const val EXCHANGE_COOLDOWN_MS = 90 * 1000L
        const val WAF_CIRCUIT_BREAKER_MS = 10 * 60 * 1000L

        private val PRIMARY_HASH_ROUTES = setOf("", "/home", "home", "/index", "index", "/main", "main")

        fun isAllowedWaterHost(host: String?): Boolean {
            val clean = host?.trim()?.lowercase(Locale.ROOT)?.trimEnd('.') ?: return false
            if (clean.isEmpty()) return false
            return clean == "ykt.tjrac.edu.cn" ||
                clean.endsWith(".tjrac.edu.cn") ||
                clean == "open.xiaofubao.com" ||
                clean.endsWith(".xiaofubao.com") ||
                clean.endsWith(".yunma.com.cn") ||
                clean.endsWith(".17wanxiao.com")
        }

        fun validatedUrl(raw: String?): String? {
            val url = raw?.trim() ?: return null
            if (url.any { it.isWhitespace() || it.isISOControl() || it == '\\' }) return null
            val uri = Uri.parse(url).normalizeScheme()
            if (uri.scheme !in setOf("http", "https") || !isAllowedWaterHost(uri.host)) return null
            return uri.toString()
        }

        fun isAuthExchangeUrl(raw: String?): Boolean {
            val url = validatedUrl(raw) ?: return false
            val host = Uri.parse(url).host?.lowercase(Locale.ROOT) ?: return false
            return host == "open.xiaofubao.com"
        }

        fun isStrictAuthExchangeEntryUrl(raw: String?): Boolean {
            val url = validatedUrl(raw) ?: return false
            if (!isAuthExchangeUrl(url)) return false
            val path = Uri.parse(url).path.orEmpty().lowercase(Locale.ROOT)
            return path.contains("/getcodev2")
        }

        fun isTjracWaterHost(raw: String?): Boolean {
            val url = validatedUrl(raw) ?: return false
            val host = Uri.parse(url).host?.lowercase(Locale.ROOT) ?: return false
            return host == "ykt.tjrac.edu.cn"
        }

        fun isUwcWebAppPath(raw: String?): Boolean {
            val url = validatedUrl(raw) ?: return false
            val path = Uri.parse(url).path.orEmpty().lowercase(Locale.ROOT)
            return path == "/uwc_webapp" || path.startsWith("/uwc_webapp/")
        }

        fun isTjracPrimaryWaterEntryUrl(raw: String?): Boolean {
            if (!isTjracWaterHost(raw)) return false
            return isPrimaryWaterEntryUrl(raw)
        }

        fun isPrimaryWaterEntryUrl(raw: String?): Boolean {
            val url = validatedUrl(raw) ?: return false
            if (isAuthExchangeUrl(url)) return false
            val uri = Uri.parse(url)
            val path = uri.path.orEmpty().lowercase(Locale.ROOT).trimEnd('/')
            val isPrimaryPath = path == "/uwc_webapp" ||
                path.endsWith("/uwc_webapp") ||
                path == "/uwc_webapp/index.html" ||
                path.endsWith("/uwc_webapp/index.html")
            if (!isPrimaryPath) return false
            val fragRoute = uri.encodedFragment.orEmpty()
                .substringBefore('?')
                .trim()
                .lowercase(Locale.ROOT)
                .trimEnd('/')
            if (fragRoute !in PRIMARY_HASH_ROUTES) return false
            return extractToken(uri) != null
        }

        fun extractToken(raw: String?): String? {
            val url = validatedUrl(raw) ?: return null
            return extractToken(Uri.parse(url))
        }

        private fun extractToken(uri: Uri): String? {
            val fromQuery = uri.getQueryParameter("token")?.trim()
            if (!fromQuery.isNullOrEmpty()) return fromQuery
            val queryNames = runCatching { uri.queryParameterNames }.getOrNull().orEmpty()
            for (name in queryNames) {
                if (name.equals("token", ignoreCase = true)) {
                    val value = uri.getQueryParameter(name)?.trim()
                    if (!value.isNullOrEmpty()) return value
                }
            }
            val frag = uri.encodedFragment.orEmpty()
            val queryPart = frag.substringAfter('?', "")
            if (queryPart.isEmpty()) return null
            for (pair in queryPart.split('&')) {
                val eq = pair.indexOf('=')
                if (eq <= 0) continue
                val key = Uri.decode(pair.substring(0, eq)).trim()
                if (key.equals("token", ignoreCase = true)) {
                    val value = Uri.decode(pair.substring(eq + 1)).trim()
                    if (value.isNotEmpty()) return value
                }
            }
            return null
        }

        fun parseJwtExpMs(token: String): Long? {
            val parts = token.trim().split('.')
            if (parts.size < 2 || parts[1].isBlank()) return null
            return runCatching {
                val b64 = parts[1].replace('-', '+').replace('_', '/')
                val padded = when (b64.length % 4) {
                    0 -> b64
                    2 -> "$b64=="
                    3 -> "$b64="
                    else -> return@runCatching null
                }
                val bytes = Base64.decode(padded, Base64.DEFAULT)
                val json = JSONObject(String(bytes, Charsets.UTF_8))
                if (!json.has("exp") || json.isNull("exp")) return@runCatching null
                val raw = json.opt("exp")?.toString()?.toDoubleOrNull()?.toLong() ?: return@runCatching null
                if (raw <= 0L) return@runCatching null
                if (raw < 10_000_000_000L) raw * 1000L else raw
            }.getOrNull()
        }
    }
}

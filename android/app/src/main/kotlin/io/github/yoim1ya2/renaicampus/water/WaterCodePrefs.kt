package io.github.yoim1ya2.renaicampus.water

import android.content.Context
import android.content.SharedPreferences
import com.aggapp.core.storage.SafeEncryptedPrefs
import java.io.ByteArrayOutputStream
import java.util.Base64
import java.util.Locale

internal class WaterCodePrefs internal constructor(
    private val prefs: SharedPreferences,
) {
    constructor(context: Context) : this(openEncryptedWithMigration(context.applicationContext))

    fun getUrl(): String? = validatedUrl(prefs.getString(KEY_SAVED_URL, null))

    fun saveUrl(raw: String): Boolean {
        return when (val resolved = resolveEntryUrl(raw)) {
            is EntryUrlResolution.Primary -> savePrimaryUrl(resolved.url)
            is EntryUrlResolution.UwcShortLink -> {
                // 落地短链仅写入独立缓存，绝不覆盖加密主入口。
                saveCachedUwcEntryUrl(resolved.url)
            }
            EntryUrlResolution.InvalidAuthorizeUnionId,
            EntryUrlResolution.InvalidUrl,
            -> false
        }
    }

    private fun savePrimaryUrl(url: String): Boolean = prefs.edit()
        .putString(KEY_SAVED_URL, url)
        .remove(KEY_CACHED_UWC_ENTRY_URL)
        .remove(KEY_LEGACY_CACHED_ENTRY_URL)
        .remove(KEY_CACHED_ENTRY_EXP_MS)
        .remove(KEY_CACHED_ENTRY_EXP_PARSED)
        .remove(KEY_LAST_EXCHANGE_AT_MS)
        .remove(KEY_WAF_BLOCKED_UNTIL_MS)
        .commit()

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

        const val LONG_TERM_GET_CODE_V2_PREFIX =
            "https://open.xiaofubao.com/routeauth/auth/route/ua/authorize/getCodeV2" +
                "?ymAppId=2402536380937764865" +
                "&callbackUrl=https%3A%2F%2Fykt.tjrac.edu.cn%2Fuias%2Fauthentication%2Findex%2Feschool%2Fcallback%3FappEnvIp%3Dhttp%253A%252F%252Fykt.tjrac.edu.cn%252Fuwc_webapp%252F%2523%252Fhome%26appId%3D615c5336e3784f70826cf65f8e1d5fde" +
                "&authType=2" +
                "&authAppid=16314038" +
                "&unionid="

        private val UNION_ID_REGEX = Regex("^[0-9]{6,32}$")
        private val JWT_EXP_REGEX = Regex("""(?:^|[{,\s])"exp"\s*:\s*"?(\d+(?:\.\d+)?)"?(?=\s*[,}\s]|$)""")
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

        internal data class ParsedHttpUrl(
            val normalizedUrl: String,
            val scheme: String,
            val host: String,
            val encodedPath: String,
            val encodedQuery: String,
            val encodedFragment: String,
        )

        internal sealed interface EntryUrlResolution {
            data class Primary(val url: String, val convertedFromAuthorize: Boolean = false) : EntryUrlResolution
            data class UwcShortLink(val url: String) : EntryUrlResolution
            data object InvalidAuthorizeUnionId : EntryUrlResolution
            data object InvalidUrl : EntryUrlResolution
        }

        internal fun parseHttpUrl(raw: String?): ParsedHttpUrl? {
            val trimmed = raw?.trim() ?: return null
            if (trimmed.isEmpty()) return null
            if (trimmed.any { it.isWhitespace() || it.isISOControl() || it == '\\' }) return null
            val schemeEnd = trimmed.indexOf("://")
            if (schemeEnd <= 0) return null
            val scheme = trimmed.substring(0, schemeEnd).lowercase(Locale.ROOT)
            if (scheme != "http" && scheme != "https") return null
            val normalizedUrl = scheme + trimmed.substring(schemeEnd)
            val afterScheme = normalizedUrl.substring(scheme.length + 3)

            var authorityEnd = afterScheme.length
            for (i in afterScheme.indices) {
                val c = afterScheme[i]
                if (c == '/' || c == '?' || c == '#') {
                    authorityEnd = i
                    break
                }
            }
            val authority = afterScheme.substring(0, authorityEnd)
            if (authority.isEmpty()) return null
            val hostPort = authority.substringAfterLast('@')
            if (hostPort.isEmpty()) return null

            val host: String
            if (hostPort.startsWith("[")) {
                val closing = hostPort.indexOf(']')
                if (closing <= 1) return null
                host = hostPort.substring(1, closing)
                val remainder = hostPort.substring(closing + 1)
                if (remainder.isNotEmpty() && (!remainder.startsWith(":") || remainder.drop(1).any { it !in '0'..'9' })) {
                    return null
                }
            } else {
                val colon = hostPort.indexOf(':')
                if (colon >= 0) {
                    host = hostPort.substring(0, colon)
                    val port = hostPort.substring(colon + 1)
                    if (port.any { it !in '0'..'9' }) return null
                } else {
                    host = hostPort
                }
            }
            if (host.isBlank()) return null

            val rest = afterScheme.substring(authorityEnd)
            val hashIdx = rest.indexOf('#')
            val beforeHash = if (hashIdx >= 0) rest.substring(0, hashIdx) else rest
            val encodedFragment = if (hashIdx >= 0) rest.substring(hashIdx + 1) else ""
            val queryIdx = beforeHash.indexOf('?')
            val encodedPath = if (queryIdx >= 0) beforeHash.substring(0, queryIdx) else beforeHash
            val encodedQuery = if (queryIdx >= 0) beforeHash.substring(queryIdx + 1) else ""

            return ParsedHttpUrl(
                normalizedUrl = normalizedUrl,
                scheme = scheme,
                host = host,
                encodedPath = encodedPath,
                encodedQuery = encodedQuery,
                encodedFragment = encodedFragment,
            )
        }

        internal fun resolveEntryUrl(raw: String?): EntryUrlResolution {
            val parsed = parseHttpUrl(raw) ?: return EntryUrlResolution.InvalidUrl
            if (!isAllowedWaterHost(parsed.host)) return EntryUrlResolution.InvalidUrl
            if (isAuthorizeEntryUrl(parsed)) {
                val unionId = extractQueryParam(parsed.encodedQuery, "unionid")
                if (unionId == null || !UNION_ID_REGEX.matches(unionId)) {
                    return EntryUrlResolution.InvalidAuthorizeUnionId
                }
                return EntryUrlResolution.Primary(
                    url = LONG_TERM_GET_CODE_V2_PREFIX + unionId,
                    convertedFromAuthorize = true,
                )
            }
            val host = parsed.host.lowercase(Locale.ROOT)
            val path = parsed.encodedPath.lowercase(Locale.ROOT)
            if (host == "ykt.tjrac.edu.cn" && (path == "/uwc_webapp" || path.startsWith("/uwc_webapp/"))) {
                return EntryUrlResolution.UwcShortLink(parsed.normalizedUrl)
            }
            return EntryUrlResolution.Primary(parsed.normalizedUrl)
        }

        private fun isAuthorizeEntryUrl(parsed: ParsedHttpUrl): Boolean {
            if (!parsed.host.equals("ykt.tjrac.edu.cn", ignoreCase = true)) return false
            val path = parsed.encodedPath.lowercase(Locale.ROOT)
            return path == "/uias/eschool/authorize/url" || path == "/uias/eschool/authorize/url/"
        }

        fun isAuthorizeEntryUrl(raw: String?): Boolean {
            val parsed = parseHttpUrl(raw) ?: return false
            return isAuthorizeEntryUrl(parsed)
        }

        fun validatedUrl(raw: String?): String? {
            val parsed = parseHttpUrl(raw) ?: return null
            if (!isAllowedWaterHost(parsed.host)) return null
            return parsed.normalizedUrl
        }

        fun isAuthExchangeUrl(raw: String?): Boolean {
            val parsed = parseHttpUrl(raw) ?: return false
            return parsed.host.equals("open.xiaofubao.com", ignoreCase = true)
        }

        fun isStrictAuthExchangeEntryUrl(raw: String?): Boolean {
            val parsed = parseHttpUrl(raw) ?: return false
            if (!parsed.host.equals("open.xiaofubao.com", ignoreCase = true)) return false
            return parsed.encodedPath.lowercase(Locale.ROOT).contains("/getcodev2")
        }

        fun isTjracWaterHost(raw: String?): Boolean {
            val parsed = parseHttpUrl(raw) ?: return false
            return parsed.host.equals("ykt.tjrac.edu.cn", ignoreCase = true)
        }

        fun isUwcWebAppPath(raw: String?): Boolean {
            val parsed = parseHttpUrl(raw) ?: return false
            val path = parsed.encodedPath.lowercase(Locale.ROOT)
            return path == "/uwc_webapp" || path.startsWith("/uwc_webapp/")
        }

        fun isTjracPrimaryWaterEntryUrl(raw: String?): Boolean {
            if (!isTjracWaterHost(raw)) return false
            return isPrimaryWaterEntryUrl(raw)
        }

        fun isPrimaryWaterEntryUrl(raw: String?): Boolean {
            val parsed = parseHttpUrl(raw) ?: return false
            if (parsed.host.equals("open.xiaofubao.com", ignoreCase = true)) return false
            val path = parsed.encodedPath.lowercase(Locale.ROOT).trimEnd('/')
            val isPrimaryPath = path == "/uwc_webapp" ||
                path.endsWith("/uwc_webapp") ||
                path == "/uwc_webapp/index.html" ||
                path.endsWith("/uwc_webapp/index.html")
            if (!isPrimaryPath) return false
            val fragRoute = parsed.encodedFragment
                .substringBefore('?')
                .trim()
                .lowercase(Locale.ROOT)
                .trimEnd('/')
            if (fragRoute !in PRIMARY_HASH_ROUTES) return false
            return extractToken(parsed) != null
        }

        fun extractToken(raw: String?): String? {
            val parsed = parseHttpUrl(raw) ?: return null
            return extractToken(parsed)
        }

        private fun extractToken(parsed: ParsedHttpUrl): String? {
            val fromQuery = extractQueryParam(parsed.encodedQuery, "token")?.trim()
            if (!fromQuery.isNullOrEmpty()) return fromQuery
            val queryPart = parsed.encodedFragment.substringAfter('?', "")
            if (queryPart.isEmpty()) return null
            val fromFragment = extractQueryParam(queryPart, "token")?.trim()
            return fromFragment?.takeIf { it.isNotEmpty() }
        }

        private fun extractQueryParam(encodedQuery: String, name: String): String? {
            if (encodedQuery.isEmpty()) return null
            var caseInsensitiveMatch: String? = null
            for (pair in encodedQuery.split('&')) {
                if (pair.isEmpty()) continue
                val eq = pair.indexOf('=')
                if (eq <= 0) continue
                val key = decodePercent(pair.substring(0, eq)).trim()
                val value = decodePercent(pair.substring(eq + 1))
                if (key == name) return value
                if (caseInsensitiveMatch == null && key.equals(name, ignoreCase = true)) {
                    caseInsensitiveMatch = value
                }
            }
            return caseInsensitiveMatch
        }

        private fun decodePercent(input: String): String {
            if ('%' !in input) return input
            val out = ByteArrayOutputStream(input.length)
            var i = 0
            while (i < input.length) {
                val c = input[i]
                if (c == '%' && i + 2 < input.length) {
                    val hi = Character.digit(input[i + 1], 16)
                    val lo = Character.digit(input[i + 2], 16)
                    if (hi >= 0 && lo >= 0) {
                        out.write((hi shl 4) or lo)
                        i += 3
                        continue
                    }
                }
                val bytes = c.toString().toByteArray(Charsets.UTF_8)
                out.write(bytes)
                i++
            }
            return String(out.toByteArray(), Charsets.UTF_8)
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
                val bytes = Base64.getDecoder().decode(padded)
                val payload = String(bytes, Charsets.UTF_8)
                val match = JWT_EXP_REGEX.find(payload) ?: return@runCatching null
                val raw = match.groupValues[1].toDoubleOrNull()?.toLong() ?: return@runCatching null
                if (raw <= 0L) return@runCatching null
                if (raw < 10_000_000_000L) raw * 1000L else raw
            }.getOrNull()
        }
    }
}

package io.github.yoim1ya2.renaicampus.water

import android.webkit.WebView
import org.json.JSONObject

/** Only sanitized fields are retained. Never keep a URL, token, query, error description or raw DOM text here. */
internal class WaterDiagnostics {
    internal data class SanitizedLocation(
        val scheme: String,
        val host: String,
        val path: String,
    )

    private val fields = JSONObject()
        .put("scheme", "").put("host", "").put("path", "").put("webSize", "0x0")
        .put("urlKind", "").put("cacheHit", false).put("jwtState", "none")
        .put("cooldownActive", false).put("circuitOpen", false)
        .put("exchangeRetries", 0).put("blocked", false).put("errorCode", "")
        .put("lastError", "").put("lastDomStatus", "")
        .put("lastTapResult", "").put("lastTapCoord", "").put("tapSkipReason", "none").put("entryTags", "")
        .put("iframeCount", 0).put("hasEntryBtn", false).put("hasAcquireBtn", false)
        .put("pageSnippet", "")

    fun location(url: String?) {
        val sanitized = sanitizeLocation(url) ?: return
        fields.put("scheme", sanitized.scheme)
            .put("host", sanitized.host)
            .put("path", sanitized.path)
    }

    fun sessionMeta(
        isAuthExchange: Boolean,
        cacheHit: Boolean,
        jwtState: String,
        cooldownActive: Boolean,
        circuitOpen: Boolean,
        exchangeRetries: Int,
        blocked: Boolean,
        errorCode: String = "",
    ) {
        fields.put("urlKind", if (isAuthExchange) "auth_exchange" else "direct")
            .put("cacheHit", cacheHit)
            .put("jwtState", if (jwtState in jwtStates) jwtState else "unknown")
            .put("cooldownActive", cooldownActive)
            .put("circuitOpen", circuitOpen)
            .put("exchangeRetries", exchangeRetries.coerceIn(0, 10))
            .put("blocked", blocked)
        if (errorCode.isNotEmpty() && errorCode in errorCodes) {
            fields.put("errorCode", errorCode)
        }
    }

    fun size(view: WebView) {
        fields.put("webSize", "${view.width}x${view.height}")
    }

    fun error(source: String, code: Int) {
        fields.put("lastError", "$source:$code")
    }

    fun tap(result: String, coord: String) {
        fields.put("lastTapResult", if (result in tapResults) result else "unknown")
        fields.put("lastTapCoord", if (coord.matches(safeCoord)) coord else "")
    }

    fun record(data: JSONObject) {
        val status = data.optString("status")
        fields.put("lastDomStatus", if (status in statuses) status else "unknown")
        fields.put("iframeCount", data.optInt("iframeCount").coerceIn(0, 10000))
        fields.put("hasEntryBtn", data.optBoolean("hasEntryBtn"))
        fields.put("hasAcquireBtn", data.optBoolean("hasAcquireBtn"))
        val skipReason = data.optString("tapSkipReason")
        if (skipReason in skipReasons) {
            fields.put("tapSkipReason", skipReason)
        }
        val tags = data.optString("entryTags").take(80).trimEnd('>', '+')
        if (tags.isNotEmpty() && tags.matches(safeTags)) {
            fields.put("entryTags", tags)
        }
        fields.put("pageSnippet", sanitizePageSnippet(data.optString("pageSnippet")))
    }

    fun snapshot(goal: String, entryAttempts: Int, actionAttempts: Int): String =
        fields.put("goal", goal).put("entryAttempts", entryAttempts)
            .put("actionAttempts", actionAttempts).toString()

    internal companion object {
        fun sanitizeLocation(url: String?): SanitizedLocation? {
            val parsed = WaterCodePrefs.parseHttpUrl(url) ?: return null
            // Only scheme, host, and static route names survive. Query, fragment, and dynamic segments are stripped.
            val host = parsed.host
                .takeIf { it.matches(Regex("[a-zA-Z0-9.-]+")) }
                .orEmpty()
                .replace(Regex("[0-9]{6,}"), "#")
            val path = parsed.encodedPath.take(160).split('/').joinToString("/") {
                if (it.isEmpty() || it.matches(route)) it else "…"
            }
            return SanitizedLocation(
                scheme = parsed.scheme,
                host = host,
                path = path,
            )
        }

        fun sanitizePageSnippet(raw: String): String {
            val snippet = raw.take(160).replace(Regex("\\p{Nd}"), "#")
            return safeText.findAll(snippet).joinToString("") { it.value }
        }
        val statuses = setOf(
            "waiting", "need_tap", "ready", "active", "ended", "need_manual", "missing_auth", "blocked",
        )
        val jwtStates = setOf(
            "none", "direct", "valid", "expiring", "expired", "unparsed_valid", "unparsed_expired",
        )
        val errorCodes = setOf(
            "waf_blocked", "waf_circuit_open", "exchange_cooldown", "exchange_in_flight",
            "auth_expired", "missing_auth", "http_403", "http_429", "web_error", "timeout",
            "render_gone", "acquire_soft_reset",
        )
        val tapResults = setOf(
            "native_ok", "native_not_attached", "native_not_shown", "native_disabled",
            "native_zero_size", "native_oob", "native_down_rejected", "fallback",
        )
        val skipReasons = setOf(
            "none", "disallowed", "cooldown", "zero_rect", "hit_null", "hit_overlay", "hit_other",
        )
        val safeCoord = Regex("^-?\\d+,-?\\d+/-?\\d+,-?\\d+->-?\\d+,-?\\d+$")
        val safeTags = Regex("^[A-Z]+(?:[>+][A-Z]+)*$")
        val route = Regex(
            "(?:index|main|app|home|menu|entry|h5|web|page[s]?|login|auth|water|watercode|code|detail|user|service|api|" +
                "uwc_webapp|uias|authentication|eschool|callback|routeauth|route|ua|authorize|getCodeV2)(?:\\.html?|\\.jsp|\\.php)?",
            RegexOption.IGNORE_CASE,
        )
        // Whitelist visible UI words, not arbitrary names, account text or encoded secrets.
        val safeText = Regex(
            "我的用水码|用水码|预约码|生活用水|扫码用水|浴室拥挤度|账单查询|点击获取|获取用水码|获取水码|立即获取|" +
                "重新获取|立即结束|已结束|已就绪|剩余|可用|有效时间|有效期|分钟|多台设备|设备|次数|秒|确认|确定|" +
                "缺少必要参数|请先登录|登录已过期|重新登录|安全验证|人机验证|加载中|网络错误|系统异常|" +
                "因权限问题或行为非法|您的访问被拒绝|访问被拒绝|禁止访问|用户|为空|校园水控|拒绝访问|防火墙拦截|安全拦截|" +
                "请稍后再试|授权凭证已失效|请求过于频繁|换票冷却中|请稍后重试|重试|[#…\\s]+",
        )
    }
}

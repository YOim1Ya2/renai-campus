package io.github.yoim1ya2.renaicampus.water

import android.net.Uri
import android.webkit.WebView
import org.json.JSONObject

/** Only sanitized fields are retained. Never keep a URL, error description or DOM result here. */
internal class WaterDiagnostics {
    private val fields = JSONObject()
        .put("host", "").put("path", "").put("webSize", "0x0")
        .put("lastError", "").put("lastDomStatus", "")
        .put("lastTapResult", "").put("lastTapCoord", "").put("entryTags", "")
        .put("iframeCount", 0).put("hasEntryBtn", false).put("hasAcquireBtn", false)
        .put("pageSnippet", "")

    fun location(url: String?) {
        val uri = url?.let(Uri::parse) ?: return
        if (uri.scheme !in setOf("http", "https")) return
        // Only static route names survive. Dynamic path segments may carry credentials too.
        val host = uri.host.orEmpty().takeIf { it.matches(Regex("[a-zA-Z0-9.-]+")) }.orEmpty()
        val path = uri.encodedPath.orEmpty().take(160).split('/').joinToString("/") {
            if (it.isEmpty() || it.matches(route)) it else "…"
        }
        fields.put("host", host.replace(Regex("[0-9]{6,}"), "#")).put("path", path)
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
        val tags = data.optString("entryTags").take(80).trimEnd('>', '+')
        if (tags.isNotEmpty() && tags.matches(safeTags)) {
            fields.put("entryTags", tags)
        }
        val snippet = data.optString("pageSnippet").take(160).replace(Regex("\\p{Nd}"), "#")
        fields.put("pageSnippet", safeText.findAll(snippet).joinToString("") { it.value })
    }

    fun snapshot(goal: String, entryAttempts: Int, actionAttempts: Int): String =
        fields.put("goal", goal).put("entryAttempts", entryAttempts)
            .put("actionAttempts", actionAttempts).toString()

    private companion object {
        val statuses = setOf("waiting", "need_tap", "active", "ended", "need_manual", "missing_auth")
        val tapResults = setOf(
            "native_ok", "native_not_attached", "native_not_shown", "native_disabled",
            "native_zero_size", "native_oob", "native_down_rejected", "fallback",
        )
        val safeCoord = Regex("^-?\\d+,-?\\d+/-?\\d+,-?\\d+->-?\\d+,-?\\d+$")
        val safeTags = Regex("^[A-Z]+(?:[>+][A-Z]+)*$")
        val route = Regex(
            "(?:index|main|app|home|menu|entry|h5|web|page[s]?|login|auth|water|watercode|code|detail|user|service|api)(?:\\.html?|\\.jsp|\\.php)?",
            RegexOption.IGNORE_CASE,
        )
        // Whitelist visible UI words, not arbitrary names, account text or encoded secrets.
        val safeText = Regex(
            "我的用水码|用水码|预约码|生活用水|扫码用水|浴室拥挤度|账单查询|点击获取|获取水码|立即获取|" +
                "重新获取|立即结束|已结束|剩余|可用|有效时间|有效期|分钟|多台设备|设备|次数|秒|确认|确定|" +
                "缺少必要参数|请先登录|登录已过期|重新登录|安全验证|人机验证|加载中|网络错误|系统异常|[#…\\s]+",
        )
    }
}

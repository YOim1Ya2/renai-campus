package io.github.yoim1ya2.renaicampus.web

import android.net.Uri
import android.webkit.CookieManager
import java.util.Locale
import java.util.concurrent.atomic.AtomicInteger

/**
 * 域名级 WebView Cookie 清理器。
 *
 * Android 的 [CookieManager] 在同一进程的所有 WebView 之间共享，直接调用
 * `removeAllCookies()` 会把教务、水码与快递的登录态互相清空。这里仅读取并
 * 过期目标 URL 对应的 Cookie，不波及其他业务域。
 */
object WebSessionCleaner {

    private const val EXPIRED_SUFFIX = "Expires=Thu, 01 Jan 1970 00:00:00 GMT; Max-Age=0"

    private val MULTI_PART_PUBLIC_SUFFIXES = setOf(
        "com.cn", "net.cn", "org.cn", "gov.cn", "edu.cn", "ac.cn",
        "co.uk", "org.uk", "ac.uk", "com.hk", "com.tw", "co.jp",
    )

    internal data class ExpireCommand(
        val originUrl: String,
        val header: String,
    )

    /** 从 `CookieManager.getCookie()` 返回的 `a=1; b=2` 字符串中提取去重后的 Cookie 名。 */
    internal fun extractCookieNames(rawCookieHeader: String?): List<String> {
        if (rawCookieHeader.isNullOrBlank()) return emptyList()
        val names = LinkedHashSet<String>()
        for (part in rawCookieHeader.split(';')) {
            val eq = part.indexOf('=')
            val name = (if (eq >= 0) part.substring(0, eq) else part).trim()
            if (name.isNotEmpty()) {
                names.add(name)
            }
        }
        return names.toList()
    }

    /**
     * 计算可安全清理的父域（例如 `login.m.taobao.com` -> `taobao.com`）。
     * 对 IP、localhost、二级以下域或多级公共后缀（如 `*.edu.cn`）返回 `null`，
     * 防止 `.tjrac.edu.cn` 等校园公共父域误伤其他校内系统（如水控 `ykt.tjrac.edu.cn`）。
     */
    internal fun registrableParentDomain(host: String): String? {
        val clean = host.trim().lowercase(Locale.ROOT).trimEnd('.')
        if (clean.isEmpty() || clean == "localhost") return null
        if (clean.all { it.isDigit() || it == '.' } || clean.contains(':')) return null
        val labels = clean.split('.').filter { it.isNotEmpty() }
        if (labels.size < 3) return null
        val lastTwo = "${labels[labels.size - 2]}.${labels[labels.size - 1]}"
        if (lastTwo in MULTI_PART_PUBLIC_SUFFIXES) {
            return null
        }
        return lastTwo
    }

    /** 生成针对单个 host 与路径集合的 Cookie 过期头指令。 */
    internal fun buildExpirationCommands(
        scheme: String,
        host: String,
        rawCookieHeader: String?,
        paths: List<String> = listOf("/"),
        includeParentDomain: Boolean = false,
    ): List<ExpireCommand> {
        val names = extractCookieNames(rawCookieHeader)
        if (names.isEmpty()) return emptyList()
        val normalizedHost = host.trim().lowercase(Locale.ROOT)
        if (normalizedHost.isEmpty()) return emptyList()
        val origin = "${scheme.lowercase(Locale.ROOT)}://$normalizedHost"
        val uniquePaths = LinkedHashSet<String>().apply {
            add("/")
            for (p in paths) {
                val trimmed = p.trim()
                if (trimmed.startsWith("/")) add(trimmed)
            }
        }
        val parentDomain = if (includeParentDomain) registrableParentDomain(normalizedHost) else null
        val commands = ArrayList<ExpireCommand>()
        for (name in names) {
            for (path in uniquePaths) {
                commands.add(ExpireCommand(origin, "$name=; $EXPIRED_SUFFIX; Path=$path"))
                commands.add(ExpireCommand(origin, "$name=; $EXPIRED_SUFFIX; Domain=$normalizedHost; Path=$path"))
                commands.add(ExpireCommand(origin, "$name=; $EXPIRED_SUFFIX; Domain=.$normalizedHost; Path=$path"))
                if (parentDomain != null && parentDomain != normalizedHost) {
                    commands.add(ExpireCommand(origin, "$name=; $EXPIRED_SUFFIX; Domain=$parentDomain; Path=$path"))
                    commands.add(ExpireCommand(origin, "$name=; $EXPIRED_SUFFIX; Domain=.$parentDomain; Path=$path"))
                }
            }
        }
        return commands
    }

    /**
     * 清理指定 URL 集合对应的 Cookie，并在全部异步写入完成后回调 [onComplete]。
     */
    fun clearCookiesForUrls(
        cookieManager: CookieManager,
        urls: List<String>,
        extraPaths: List<String> = emptyList(),
        includeParentDomain: Boolean = false,
        onComplete: (() -> Unit)? = null,
    ) {
        val commands = ArrayList<ExpireCommand>()
        val seenOrigins = LinkedHashSet<String>()
        for (rawUrl in urls) {
            val uri = runCatching { Uri.parse(rawUrl) }.getOrNull() ?: continue
            val scheme = uri.scheme?.lowercase(Locale.ROOT) ?: continue
            if (scheme != "http" && scheme != "https") continue
            val host = uri.host?.lowercase(Locale.ROOT)?.takeIf { it.isNotBlank() } ?: continue
            val rawCookies = runCatching { cookieManager.getCookie(rawUrl) }.getOrNull()
            val origin = "$scheme://$host"
            val rootCookies = if (seenOrigins.add(origin) && rawUrl != origin) {
                runCatching { cookieManager.getCookie(origin) }.getOrNull()
            } else {
                null
            }
            val mergedRaw = listOfNotNull(rawCookies, rootCookies).joinToString("; ")
            val paths = buildList {
                add("/")
                val path = uri.path
                if (!path.isNullOrBlank() && path != "/") {
                    add(path)
                    val trimmed = path.trimEnd('/')
                    if (trimmed.isNotEmpty() && trimmed != path) add(trimmed)
                }
                addAll(extraPaths)
            }
            commands.addAll(
                buildExpirationCommands(
                    scheme = scheme,
                    host = host,
                    rawCookieHeader = mergedRaw,
                    paths = paths,
                    includeParentDomain = includeParentDomain,
                ),
            )
        }

        if (commands.isEmpty()) {
            runCatching { cookieManager.flush() }
            onComplete?.invoke()
            return
        }

        val remaining = AtomicInteger(commands.size)
        val finishOne = {
            if (remaining.decrementAndGet() == 0) {
                runCatching { cookieManager.flush() }
                onComplete?.invoke()
            }
        }
        for (cmd in commands) {
            try {
                cookieManager.setCookie(cmd.originUrl, cmd.header) { finishOne() }
            } catch (_: Exception) {
                finishOne()
            }
        }
    }
}

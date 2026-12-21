package io.github.yoim1ya2.renaicampus

import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.webkit.CookieManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val channelName = "newclass/native"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getCookies" -> result.cookieSnapshot(call.argument<String>("url"))
                    "clearCookies" -> result.clearWebViewCookies()
                    "openXiaofubaoPayCode" -> result.openXiaofubaoPayCode(call.argument<String>("url"))
                    else -> result.notImplemented()
                }
            }
    }

    private fun MethodChannel.Result.cookieSnapshot(rawUrl: String?) {
        val url = allowedAcademicUrl(rawUrl)
        if (url == null) {
            error("bad_args", "Only the official academic portal is allowed", null)
            return
        }
        try {
            val manager = CookieManager.getInstance()
            manager.flush()
            success(manager.getCookie(url) ?: "")
        } catch (_: Exception) {
            error("cookie_read_failed", "Could not read the WebView session", null)
        }
    }

    private fun MethodChannel.Result.clearWebViewCookies() {
        try {
            val manager = CookieManager.getInstance()
            manager.removeAllCookies {
                manager.flush()
                success(true)
            }
        } catch (_: Exception) {
            error("cookie_clear_failed", "Could not clear WebView cookies", null)
        }
    }

    private fun MethodChannel.Result.openXiaofubaoPayCode(rawUrl: String?) {
        val uri = rawUrl?.let(Uri::parse)
        val expected = uri != null && uri.scheme == "pay.xiaofubao.com" &&
            uri.host == "school" && uri.getQueryParameter("pageId") == "payCode"
        if (!expected) {
            error("bad_args", "Unsupported campus deep link", null)
            return
        }
        val intent = Intent(Intent.ACTION_VIEW, uri)
        if (intent.resolveActivity(packageManager) == null) {
            success("not_installed")
            return
        }
        try {
            startActivity(intent)
            success("ok")
        } catch (_: ActivityNotFoundException) {
            success("not_installed")
        } catch (_: Exception) {
            success("failed")
        }
    }

    private fun allowedAcademicUrl(raw: String?): String? {
        val uri = raw?.let(Uri::parse) ?: return null
        if (uri.scheme != "http" || uri.host != "jwgl.tjrac.edu.cn") return null
        return "http://jwgl.tjrac.edu.cn"
    }
}

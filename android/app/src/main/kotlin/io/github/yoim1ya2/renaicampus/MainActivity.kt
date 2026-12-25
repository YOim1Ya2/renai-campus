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
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "renai_campus/external_app_launcher")
            .setMethodCallHandler { call, result ->
                val target = call.argument<String>("packageName")
                when (call.method) {
                    "launchPackage" -> result.success(launchPackage(target))
                    "openAppMarket" -> result.success(openAppMarket(target))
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

    private fun launchPackage(packageName: String?): String {
        if (packageName.isNullOrBlank()) return "error"
        return try {
            val intent = packageManager.getLaunchIntentForPackage(packageName)
                ?: return "not_installed"
            startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            "launched"
        } catch (_: ActivityNotFoundException) {
            "error"
        } catch (_: SecurityException) {
            "error"
        }
    }

    private fun openAppMarket(packageName: String?): Boolean {
        if (packageName.isNullOrBlank()) return false
        return try {
            val uri = Uri.parse("market://details?id=${Uri.encode(packageName)}")
            val intent = Intent(Intent.ACTION_VIEW, uri).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            startActivity(intent)
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun allowedAcademicUrl(raw: String?): String? {
        val uri = raw?.let(Uri::parse) ?: return null
        if (uri.scheme != "http" || uri.host != "jwgl.tjrac.edu.cn") return null
        return "http://jwgl.tjrac.edu.cn"
    }
}

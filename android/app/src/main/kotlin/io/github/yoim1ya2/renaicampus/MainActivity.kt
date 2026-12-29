package io.github.yoim1ya2.renaicampus

import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.webkit.CookieManager
import com.aggapp.app.MsqBootstrap
import com.aggapp.app.express.ExpressLaunchContract
import com.aggapp.app.ui.ExpressHostActivity
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import io.github.yoim1ya2.renaicampus.assist.AssistModuleBridge
import io.github.yoim1ya2.renaicampus.water.WaterCodeModuleBridge

class MainActivity : FlutterActivity() {
    private var water: WaterCodeModuleBridge? = null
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
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "renai_campus/app_info")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getAppVersion" -> result.success(readAppVersion())
                    else -> result.notImplemented()
                }
            }
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            ExpressLaunchContract.CHANNEL,
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                ExpressLaunchContract.OPEN_EXPRESS -> result.openExpress(
                    tab = call.argument<Int>(ExpressLaunchContract.EXTRA_TAB),
                    platform = call.argument<String>(ExpressLaunchContract.EXTRA_PLATFORM),
                    isDark = call.argument<Boolean>(ExpressLaunchContract.EXTRA_IS_DARK),
                )
                else -> result.notImplemented()
            }
        }
        // 用水码/全局开屏跳过助手：独立通道，不接管上面的 Cookie、付款码和快递契约。
        val assistBridge = AssistModuleBridge(applicationContext)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            AssistModuleBridge.CHANNEL,
        ).setMethodCallHandler { call, result -> assistBridge.onMethodCall(call, result) }
        water = WaterCodeModuleBridge(
            this, flutterEngine.dartExecutor.binaryMessenger, flutterEngine.platformViewsController.registry,
        )
    }

    override fun onPause() {
        water?.onPause()
        super.onPause()
    }

    override fun onResume() {
        super.onResume()
        water?.onResume()
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        water?.dispose()
        water = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    /**
     * 只负责校验入口参数并打开独立快递模块；模块不可用或参数不合法时返回 false，
     * 由 Flutter 侧给出温和提示，不影响教务主壳层。
     */
    private fun MethodChannel.Result.openExpress(tab: Int?, platform: String?, isDark: Boolean?) {
        if (tab == null || !ExpressLaunchContract.isValidTab(tab) ||
            !ExpressLaunchContract.isValidPlatform(platform)
        ) {
            success(false)
            return
        }
        try {
            MsqBootstrap.install(applicationContext)
            val intent = Intent(this@MainActivity, ExpressHostActivity::class.java).apply {
                putExtra(ExpressLaunchContract.EXTRA_TAB, tab)
                if (platform != null) {
                    putExtra(ExpressLaunchContract.EXTRA_PLATFORM, platform)
                }
                if (isDark != null) {
                    putExtra(ExpressLaunchContract.EXTRA_IS_DARK, isDark)
                }
            }
            startActivity(intent)
            success(true)
        } catch (_: ActivityNotFoundException) {
            success(false)
        } catch (_: SecurityException) {
            success(false)
        } catch (_: Exception) {
            success(false)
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

    private fun readAppVersion(): Map<String, Any> {
        return try {
            val info = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                packageManager.getPackageInfo(
                    packageName,
                    PackageManager.PackageInfoFlags.of(0),
                )
            } else {
                @Suppress("DEPRECATION")
                packageManager.getPackageInfo(packageName, 0)
            }
            val buildNumber = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                info.longVersionCode
            } else {
                @Suppress("DEPRECATION")
                info.versionCode.toLong()
            }
            mapOf(
                "versionName" to (info.versionName?.takeIf { it.isNotBlank() } ?: "1.0.0"),
                "buildNumber" to buildNumber.toInt(),
            )
        } catch (_: Exception) {
            mapOf(
                "versionName" to "1.0.0",
                "buildNumber" to 1,
            )
        }
    }

    private fun allowedAcademicUrl(raw: String?): String? {
        val uri = raw?.let(Uri::parse) ?: return null
        if (uri.scheme != "http" || uri.host != "jwgl.tjrac.edu.cn") return null
        return "http://jwgl.tjrac.edu.cn"
    }
}

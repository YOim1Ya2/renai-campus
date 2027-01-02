package io.github.yoim1ya2.renaicampus

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.ActivityNotFoundException
import android.content.ComponentName
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.util.Log
import android.webkit.CookieManager
import com.aggapp.app.MsqBootstrap
import com.aggapp.app.di.AppGraph
import com.aggapp.app.express.ExpressLaunchContract
import com.aggapp.app.ui.ExpressHostActivity
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import io.github.yoim1ya2.renaicampus.assist.AssistModuleBridge
import io.github.yoim1ya2.renaicampus.auth.JwxtCredentialBridge
import io.github.yoim1ya2.renaicampus.icon.AppIconBridge
import io.github.yoim1ya2.renaicampus.web.WebSessionCleaner
import io.github.yoim1ya2.renaicampus.reminder.ClassReminderBridge
import io.github.yoim1ya2.renaicampus.timetable.TimetableToolsBridge
import io.github.yoim1ya2.renaicampus.updater.AppUpdaterBridge
import io.github.yoim1ya2.renaicampus.water.WaterCodeModuleBridge
import io.github.yoim1ya2.renaicampus.widget.TodayScheduleWidgetProvider

class MainActivity : FlutterActivity() {
    private var water: WaterCodeModuleBridge? = null
    private var classReminderBridge: ClassReminderBridge? = null
    private var assistBridge: AssistModuleBridge? = null
    private var timetableToolsBridge: TimetableToolsBridge? = null
    private var appIconBridge: AppIconBridge? = null
    private var appUpdaterBridge: AppUpdaterBridge? = null
    private var nativeChannel: MethodChannel? = null
    private var pendingRoute: String? = null
    private val channelName = "newclass/native"

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        extractScheduleRoute(intent)?.let { pendingRoute = it }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        nativeChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName).also { channel ->
            channel.setMethodCallHandler { call, result ->
                when (call.method) {
                    "getCookies" -> result.cookieSnapshot(call.argument<String>("url"))
                    "clearCookies" -> result.clearWebViewCookies(call.argument<String>("url"))
                    "requestPinScheduleWidget" -> result.success(requestPinScheduleWidget())
                    "getScheduleWidgetCount" -> result.success(getScheduleWidgetCount())
                    "openAppDetailsSettings" -> result.success(openAppDetailsSettings())
                    "refreshScheduleWidget" -> {
                        TodayScheduleWidgetProvider.refreshAll(applicationContext)
                        result.success(true)
                    }
                    "consumePendingRoute" -> {
                        val route = pendingRoute
                        pendingRoute = null
                        result.success(route)
                    }
                    else -> result.notImplemented()
                }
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
                ExpressLaunchContract.CLEAR_ALL_DATA -> result.clearExpressData()
                else -> result.notImplemented()
            }
        }
        // 用水码/全局开屏跳过助手：独立通道，不接管上面的 Cookie、付款码和快递契约。
        assistBridge?.dispose()
        val bridge = AssistModuleBridge(applicationContext)
        assistBridge = bridge
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            AssistModuleBridge.CHANNEL,
        ).setMethodCallHandler { call, result -> bridge.onMethodCall(call, result) }
        // 教务凭据本机加密存储：独立通道，严格隔离于 Cookie 抓取与既有通道契约。
        val jwxtCredentialBridge = JwxtCredentialBridge(applicationContext)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            JwxtCredentialBridge.CHANNEL,
        ).setMethodCallHandler { call, result -> jwxtCredentialBridge.onMethodCall(call, result) }
        // 上课提醒：纯原生定时调度与高优先级横幅通知独立通道，不触碰 newclass/native 契约。
        val reminderBridge = ClassReminderBridge(this)
        classReminderBridge = reminderBridge
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            ClassReminderBridge.CHANNEL,
        ).setMethodCallHandler { call, result -> reminderBridge.onMethodCall(call, result) }
        // 课表背景选图与课表导入导出文件通道：零权限系统选择器独立通道。
        timetableToolsBridge?.dispose()
        val toolsBridge = TimetableToolsBridge(this)
        timetableToolsBridge = toolsBridge
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            TimetableToolsBridge.CHANNEL,
        ).setMethodCallHandler { call, result -> toolsBridge.onMethodCall(call, result) }
        // 自定义桌面图标与快捷方式：独立通道，不触碰 newclass/native 契约。
        appIconBridge?.dispose()
        val iconBridge = AppIconBridge(this)
        appIconBridge = iconBridge
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            AppIconBridge.CHANNEL,
        ).setMethodCallHandler { call, result -> iconBridge.onMethodCall(call, result) }
        // 应用内更新下载校验与覆盖安装：独立通道，不触碰 newclass/native 契约。
        appUpdaterBridge?.dispose()
        val updaterBridge = AppUpdaterBridge(applicationContext)
        appUpdaterBridge = updaterBridge
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            AppUpdaterBridge.CHANNEL,
        ).setMethodCallHandler { call, result -> updaterBridge.onMethodCall(call, result) }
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

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val route = extractScheduleRoute(intent) ?: return
        val channel = nativeChannel
        if (channel != null) {
            channel.invokeMethod("openRoute", route)
        } else {
            pendingRoute = route
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        if (classReminderBridge?.onRequestPermissionsResult(requestCode, permissions, grantResults) == true) {
            return
        }
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
    }

    @Suppress("DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (timetableToolsBridge?.onActivityResult(requestCode, resultCode, data) == true) {
            return
        }
        if (appIconBridge?.onActivityResult(requestCode, resultCode, data) == true) {
            return
        }
        super.onActivityResult(requestCode, resultCode, data)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        nativeChannel = null
        classReminderBridge?.dispose()
        classReminderBridge = null
        assistBridge?.dispose()
        assistBridge = null
        timetableToolsBridge?.dispose()
        timetableToolsBridge = null
        appIconBridge?.dispose()
        appIconBridge = null
        appUpdaterBridge?.dispose()
        appUpdaterBridge = null
        water?.dispose()
        water = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    private fun requestPinScheduleWidget(): String {
        return try {
            val manager = AppWidgetManager.getInstance(this)
            val supported = manager.isRequestPinAppWidgetSupported
            if (!supported) {
                Log.d(WIDGET_LOG_TAG, "requestPinScheduleWidget supported=false accepted=false")
                return "unsupported"
            }
            val provider = ComponentName(applicationContext, TodayScheduleWidgetProvider::class.java)
            val callbackIntent = Intent(applicationContext, TodayScheduleWidgetProvider::class.java)
                .setAction(TodayScheduleWidgetProvider.ACTION_REFRESH)
            val successCallback = PendingIntent.getBroadcast(
                applicationContext,
                PIN_WIDGET_CALLBACK_REQUEST_CODE,
                callbackIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            val accepted = manager.requestPinAppWidget(provider, null, successCallback)
            Log.d(WIDGET_LOG_TAG, "requestPinScheduleWidget supported=$supported accepted=$accepted")
            if (accepted) "requested" else "failed"
        } catch (e: Exception) {
            Log.d(WIDGET_LOG_TAG, "requestPinScheduleWidget error=${e.javaClass.simpleName}")
            "failed"
        }
    }

    private fun getScheduleWidgetCount(): Int {
        return try {
            val manager = AppWidgetManager.getInstance(this)
            val provider = ComponentName(applicationContext, TodayScheduleWidgetProvider::class.java)
            manager.getAppWidgetIds(provider).size
        } catch (_: Exception) {
            0
        }
    }

    private fun openAppDetailsSettings(): Boolean {
        return try {
            val intent = Intent(
                Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                Uri.fromParts("package", packageName, null),
            ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            startActivity(intent)
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun extractScheduleRoute(intent: Intent?): String? {
        if (intent?.action != Intent.ACTION_VIEW) return null
        val uri = intent.data ?: return null
        return if (uri.scheme == "newclass" && uri.host == "schedule") "schedule" else null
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

    private fun MethodChannel.Result.clearExpressData() {
        try {
            MsqBootstrap.install(applicationContext)
            AppGraph.sessionRepo.clearAll()
            WebSessionCleaner.clearCookiesForUrls(
                CookieManager.getInstance(),
                listOf(
                    "https://login.m.taobao.com",
                    "https://h5api.m.taobao.com",
                    "https://mobile.yangkeduo.com",
                    "https://sf-express.com",
                    "https://www.cainiao.com",
                ),
            ) {
                success(true)
            }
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

    private fun MethodChannel.Result.clearWebViewCookies(rawUrl: String? = null) {
        val targetBase = if (rawUrl.isNullOrBlank()) {
            "http://jwgl.tjrac.edu.cn"
        } else {
            allowedAcademicUrl(rawUrl)
        }
        if (targetBase == null) {
            error("bad_args", "Only the official academic portal is allowed", null)
            return
        }
        try {
            val manager = CookieManager.getInstance()
            val urls = buildList {
                add("$targetBase/")
                add("$targetBase/jwglxt/")
                if (!rawUrl.isNullOrBlank() && rawUrl != "$targetBase/" && rawUrl != "$targetBase/jwglxt/") {
                    add(rawUrl)
                }
            }
            WebSessionCleaner.clearCookiesForUrls(
                cookieManager = manager,
                urls = urls,
                extraPaths = listOf("/jwglxt", "/jwglxt/"),
                includeParentDomain = false,
            ) {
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

    companion object {
        private const val WIDGET_LOG_TAG = "RenaiWidget"
        private const val PIN_WIDGET_CALLBACK_REQUEST_CODE = 7002
    }
}

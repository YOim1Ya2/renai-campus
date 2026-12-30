package io.github.yoim1ya2.renaicampus.assist

import android.content.ActivityNotFoundException
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ResolveInfo
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.provider.Settings
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.github.yoim1ya2.renaicampus.water.WaterCodePrefs
import java.text.Collator
import java.util.Locale
import java.util.concurrent.Executors

/**
 * `renai_campus/assist_module` 通道实现。
 *
 * 只使用 applicationContext，不持有 Activity；除 getInstalledApps 在后台线程查询外，
 * 所有任务状态变更都在主线程串行执行。不读取、不记录、不回传任何页面文本、节点、坐标或码值。
 */
class AssistModuleBridge(context: Context) {

    companion object {
        const val CHANNEL = "renai_campus/assist_module"
        const val TARGET_PACKAGE = "cn.com.yunma.school.app"
        const val SCHOOL_URI = "pay.xiaofubao.com://school"

        private val PACKAGE_NAME_REGEX =
            Regex("^[A-Za-z][A-Za-z0-9_]*(\\.[A-Za-z][A-Za-z0-9_]*)+$")
    }

    private val appContext: Context = context.applicationContext
    private val prefs: CampusAssistPrefs = CampusAssistPrefs.getInstance(appContext)
    private val waterPrefs: WaterCodePrefs = WaterCodePrefs(appContext)
    private val mainHandler = Handler(Looper.getMainLooper())
    private val worker = Executors.newSingleThreadExecutor { runnable ->
        Thread(runnable, "renai-campus-assist-apps").apply { isDaemon = true }
    }

    fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "getStatus" -> result.success(statusMap())
                "openAccessibilitySettings" -> result.success(openAccessibilitySettings())
                "openAppDetailsSettings" -> result.success(openAppDetailsSettings())
                "requestIgnoreBatteryOptimizations" -> result.success(requestIgnoreBatteryOptimizations())
                "setAdSkipEnabled" -> handleSetAdSkipEnabled(call, result)
                "getInstalledApps" -> handleGetInstalledApps(result)
                "setWhitelistPackages" -> handleSetWhitelistPackages(call, result)
                "launchWaterCode" -> handleLaunchWaterCode(call, result)
                "getWaterCodeTaskStatus" -> handleTaskStatus(call, result)
                "getLastWaterCodeTaskStatus" -> handleLastTaskStatus(result)
                "cancelWaterCode" -> handleCancelWaterCode(call, result)
                "startWaterLinkCapture" -> handleStartWaterLinkCapture(result)
                "consumeCapturedWaterLink" -> handleConsumeCapturedWaterLink(call, result)
                "getWaterLinkCaptureStatus" -> handleGetWaterLinkCaptureStatus(result)
                "cancelWaterLinkCapture" -> handleCancelWaterLinkCapture(result)
                else -> result.notImplemented()
            }
        } catch (_: Exception) {
            // 参数和已知失败分支之外不向 Flutter 抛出 Kotlin 异常；确保调用方仍得到一次错误回执。
            try {
                result.error("internal_error", "assist module failure", null)
            } catch (_: Exception) {
                // Result 已经回复过或通道已销毁。
            }
        }
    }

    // ---- 状态与设置页 ----

    private fun statusMap(): Map<String, Any> {
        val whitelist = prefs.effectiveWhitelist().toList().sorted()
        return linkedMapOf(
            "accessibilityEnabled" to CampusAssistAccessibilityService.isEnabledInSettings(appContext),
            "serviceConnected" to CampusAssistAccessibilityService.isConnected(),
            "adSkipEnabled" to prefs.isAdSkipEnabled(),
            "skipCount" to prefs.skipCount(),
            "whitelistPackages" to whitelist,
            "isIgnoringBatteryOptimizations" to isIgnoringBatteryOptimizations(),
        )
    }

    private fun isIgnoringBatteryOptimizations(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return true
        return try {
            val pm = appContext.getSystemService(Context.POWER_SERVICE) as? PowerManager
            pm?.isIgnoringBatteryOptimizations(appContext.packageName) ?: false
        } catch (_: Exception) {
            false
        }
    }

    private fun requestIgnoreBatteryOptimizations(): Boolean {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            try {
                val intent = Intent(
                    Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS,
                    Uri.parse("package:${appContext.packageName}"),
                ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                appContext.startActivity(intent)
                return true
            } catch (_: ActivityNotFoundException) {
                // 部分 ROM 未提供直接弹窗页，继续走兜底。
            } catch (_: SecurityException) {
                // 权限被拦截，继续走兜底。
            } catch (_: Exception) {
                // 其他异常继续走兜底。
            }
            try {
                val intent = Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                appContext.startActivity(intent)
                return true
            } catch (_: ActivityNotFoundException) {
                // 继续兜底至应用详情页。
            } catch (_: SecurityException) {
                // 继续兜底至应用详情页。
            } catch (_: Exception) {
                // 继续兜底至应用详情页。
            }
        }
        return openAppDetailsSettings()
    }

    private fun openAccessibilitySettings(): Boolean {
        return try {
            val intent = Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            appContext.startActivity(intent)
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun openAppDetailsSettings(): Boolean {
        return try {
            val intent = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS)
                .setData(Uri.fromParts("package", appContext.packageName, null))
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            appContext.startActivity(intent)
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun handleSetAdSkipEnabled(call: MethodCall, result: MethodChannel.Result) {
        val args = call.arguments
        if (args != null && args !is Map<*, *>) {
            badArgs(result)
            return
        }
        val map = args as? Map<*, *>
        if (map == null || !map.containsKey("enabled") || map["enabled"] !is Boolean) {
            badArgs(result)
            return
        }
        val enabled = map["enabled"] as Boolean
        val saved = prefs.setAdSkipEnabled(enabled)
        if (saved && !enabled) {
            CampusAssistAccessibilityService.connectedService()?.onAdSkipDisabled()
        }
        result.success(saved)
    }

    private fun handleGetInstalledApps(result: MethodChannel.Result) {
        worker.execute {
            val apps = try {
                loadInstalledApps()
            } catch (_: Exception) {
                emptyList()
            }
            mainHandler.post {
                try {
                    result.success(apps)
                } catch (_: Exception) {
                    // 通道已销毁。
                }
            }
        }
    }

    private fun loadInstalledApps(): List<Map<String, Any>> {
        val pm = appContext.packageManager
        val launcherIntent = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
        val resolved: List<ResolveInfo> = try {
            pm.queryIntentActivities(launcherIntent, 0)
        } catch (_: Exception) {
            return emptyList()
        }
        val whitelist = prefs.effectiveWhitelist()
        val forced = prefs.forcedProtectedPackages()
        val appsByPackage = LinkedHashMap<String, String>()
        for (info in resolved) {
            val activity = info.activityInfo ?: continue
            val packageName = activity.packageName ?: continue
            if (packageName.isBlank() || packageName == appContext.packageName) continue
            if (appsByPackage.containsKey(packageName)) continue
            val label = try {
                info.loadLabel(pm)?.toString()?.trim().orEmpty()
            } catch (_: Exception) {
                ""
            }
            appsByPackage[packageName] = label.ifEmpty { packageName }
        }
        val entries = appsByPackage.map { (packageName, appName) ->
            AppListEntry(packageName, appName, whitelist.contains(packageName), forced.contains(packageName))
        }
        val collator = Collator.getInstance(Locale.getDefault())
        val sorted = entries.sortedWith(Comparator { a, b ->
            if (a.whitelisted != b.whitelisted) {
                if (a.whitelisted) -1 else 1
            } else {
                val byName = collator.compare(a.appName, b.appName)
                if (byName != 0) byName else a.packageName.compareTo(b.packageName)
            }
        })
        return sorted.map { entry ->
            linkedMapOf<String, Any>(
                "packageName" to entry.packageName,
                "appName" to entry.appName,
                "isWhitelisted" to entry.whitelisted,
                "isForcedProtected" to entry.forcedProtected,
            )
        }
    }

    private data class AppListEntry(
        val packageName: String,
        val appName: String,
        val whitelisted: Boolean,
        val forcedProtected: Boolean,
    )

    private fun handleSetWhitelistPackages(call: MethodCall, result: MethodChannel.Result) {
        val args = call.arguments as? Map<*, *>
        if (args == null) {
            badArgs(result)
            return
        }
        val rawPackages = args["packages"] as? List<*> ?: run {
            badArgs(result)
            return
        }
        val cleaned = LinkedHashSet<String>()
        for (item in rawPackages) {
            val packageName = item as? String ?: run {
                badArgs(result)
                return
            }
            if (!isValidPackageName(packageName)) {
                badArgs(result)
                return
            }
            cleaned.add(packageName)
        }
        // 空集合是合法的用户选择；强制保护项由 CampusAssistPrefs 在有效名单中始终追加，不写入用户集合。
        cleaned.removeAll(prefs.forcedProtectedPackages())
        val saved = prefs.setUserWhitelist(cleaned)
        if (saved) {
            CampusAssistAccessibilityService.connectedService()?.onWhitelistChanged()
        }
        result.success(saved)
    }

    // ---- 启动用水码 ----

    private fun handleLaunchWaterCode(call: MethodCall, result: MethodChannel.Result) {
        val args = call.arguments
        if (args != null && args !is Map<*, *>) {
            badArgs(result)
            return
        }
        val map: Map<*, *> = args as? Map<*, *> ?: emptyMap<Any?, Any?>()
        if (map.containsKey("autoTapAcquire") && map["autoTapAcquire"] !is Boolean) {
            badArgs(result)
            return
        }
        if (map.containsKey("bypassAssist") && map["bypassAssist"] !is Boolean) {
            badArgs(result)
            return
        }
        // 未显式传入 autoTapAcquire 时按 true 处理；显式传入的 false 仍然尊重调用方。
        val autoTapAcquire = (map["autoTapAcquire"] as? Boolean) ?: true
        val bypassAssist = (map["bypassAssist"] as? Boolean) ?: false
        runOnMain { executeLaunch(autoTapAcquire, bypassAssist, result) }
    }

    private fun executeLaunch(
        autoTapAcquire: Boolean,
        bypassAssist: Boolean,
        result: MethodChannel.Result,
    ) {
        // 1. 任何新请求先撤销旧任务及其定时器/回调资格；之后即使启动失败也不恢复旧任务。
        val serviceBefore = CampusAssistAccessibilityService.connectedService()
        if (serviceBefore != null) {
            serviceBefore.invalidateForNewRequest()
        } else {
            CampusAssistRuntime.taskState.reset()
        }

        // 2. 目标识别：已核实的包名 + 可启动入口；未知 URI 处理器无法确认归属时停止。
        when (val resolution = resolveLaunchTarget()) {
            TargetResolution.Unverified -> {
                result.success(statusOnly("target_unverified"))
                return
            }
            TargetResolution.NotInstalled -> {
                result.success(statusOnly("app_not_installed"))
                return
            }
            TargetResolution.LaunchFailed -> {
                result.success(statusOnly("launch_failed"))
                return
            }
            is TargetResolution.Ready -> {
                val launchIntent = resolution.launchIntent
                if (bypassAssist) {
                    // 直接打开优先于自动取码：不创建任务，并保护本次易校园前台会话不全局跳广告。
                    val service = CampusAssistAccessibilityService.connectedService()
                    service?.beginDirectOpen(TARGET_PACKAGE)
                    try {
                        appContext.startActivity(launchIntent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                    } catch (_: Exception) {
                        service?.clearBypassMarker()
                        result.success(statusOnly("launch_failed"))
                        return
                    }
                    result.success(statusOnly("launched_direct"))
                    return
                }

                // 3. 辅助模式必须先满足“系统已启用”且“服务已连接”，两者都满足才在启动前 arm。
                if (!CampusAssistAccessibilityService.isEnabledInSettings(appContext)) {
                    result.success(statusOnly("accessibility_required"))
                    return
                }
                val service = CampusAssistAccessibilityService.connectedService()
                if (service == null) {
                    result.success(statusOnly("service_disconnected"))
                    return
                }
                val taskId = service.armTask(TARGET_PACKAGE, autoTapAcquire)
                try {
                    appContext.startActivity(launchIntent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                } catch (_: Exception) {
                    service.abortLaunchFailure(taskId)
                    result.success(statusOnly("launch_failed"))
                    return
                }
                service.markLaunchSubmitted(taskId)
                result.success(
                    linkedMapOf<String, Any>(
                        "status" to "launched_assisted",
                        "taskId" to taskId,
                    ),
                )
            }
        }
    }

    private sealed class TargetResolution {
        object Unverified : TargetResolution()
        object NotInstalled : TargetResolution()
        object LaunchFailed : TargetResolution()
        data class Ready(val launchIntent: Intent) : TargetResolution()
    }

    /**
     * 包可见性、身份与入口分开检查：
     * - URI 查询出现未知处理器（排除系统选择器和本应用）→ target_unverified；
     * - 已核实包名未安装 → app_not_installed；
     * - 已安装但无指定包的可启动入口 → launch_failed。
     * 只凭已核实的包名获取启动入口，不直接启动 URI 解析结果。
     */
    private fun resolveLaunchTarget(): TargetResolution {
        val pm = appContext.packageManager
        val uriIntent = Intent(Intent.ACTION_VIEW, Uri.parse(SCHOOL_URI))
        val handlers: List<ResolveInfo> = try {
            pm.queryIntentActivities(uriIntent, 0)
        } catch (_: Exception) {
            // 包可见性受限或查询失败时无法确认处理器归属，停止自动操作。
            return TargetResolution.Unverified
        }
        for (info in handlers) {
            val activity = info.activityInfo ?: return TargetResolution.Unverified
            val packageName = activity.packageName ?: return TargetResolution.Unverified
            val className = activity.name.orEmpty()
            if (packageName == appContext.packageName) continue
            if (isSystemSelector(packageName, className)) continue
            if (packageName != TARGET_PACKAGE) return TargetResolution.Unverified
        }

        val installed = try {
            pm.getApplicationInfo(TARGET_PACKAGE, 0)
            true
        } catch (_: PackageManager.NameNotFoundException) {
            false
        } catch (_: SecurityException) {
            // 包可见性受限，无法确认身份/安装状态。
            return TargetResolution.Unverified
        } catch (_: Exception) {
            return TargetResolution.Unverified
        }
        if (!installed) return TargetResolution.NotInstalled

        val launchIntent = try {
            pm.getLaunchIntentForPackage(TARGET_PACKAGE)
        } catch (_: Exception) {
            null
        } ?: return TargetResolution.LaunchFailed
        val component = launchIntent.component ?: return TargetResolution.Unverified
        if (component.packageName != TARGET_PACKAGE) return TargetResolution.Unverified
        return TargetResolution.Ready(launchIntent)
    }

    private fun isSystemSelector(packageName: String, className: String): Boolean {
        if (packageName == "android" || packageName == "com.android.internal.app") return true
        return className.contains("ResolverActivity", ignoreCase = true) ||
            className.contains("ChooserActivity", ignoreCase = true) ||
            className.contains("IntentResolver", ignoreCase = true)
    }

    // ---- 任务查询与取消 ----

    private fun handleTaskStatus(call: MethodCall, result: MethodChannel.Result) {
        val taskId = parseTaskId(call.arguments) ?: run {
            badArgs(result)
            return
        }
        runOnMain { result.success(CampusAssistRuntime.taskState.query(taskId)) }
    }

    /**
     * 只读查询最近一次水码任务状态，参数可省略。
     * 同一次主线程查询内读取一致快照：有效活动任务优先，其次最近终态（含脱敏 reason），均无返回 null。
     * 不创建、不延长、不取消任务，也不触发任何点击。
     */
    private fun handleLastTaskStatus(result: MethodChannel.Result) {
        runOnMain {
            val state = CampusAssistRuntime.taskState
            // 与既有 query 入口一致：截止时间已到但超时回调尚未运行时，先按超时终态收敛。
            state.expireIfDue()
            val running = state.activeSnapshot()
            val payload: Map<String, Any?>? = if (running != null) {
                linkedMapOf<String, Any?>(
                    "status" to WaterCodeTaskState.Status.RUNNING.apiName.uppercase(Locale.ROOT),
                    "reason" to null,
                )
            } else {
                state.latestResult()?.toMap()
            }
            result.success(payload)
        }
    }

    private fun handleCancelWaterCode(call: MethodCall, result: MethodChannel.Result) {
        val taskId = parseTaskId(call.arguments) ?: run {
            badArgs(result)
            return
        }
        runOnMain {
            val service = CampusAssistAccessibilityService.connectedService()
            val cancelled = if (service != null) {
                service.cancelTask(taskId)
            } else {
                val state = CampusAssistRuntime.taskState
                val activeResult = state.cancel(taskId, "user_cancelled")
                if (activeResult != null) {
                    true
                } else {
                    state.expireIfDue()
                    false
                }
            }
            result.success(cancelled)
        }
    }

    // ---- 无障碍一键取链（免抓包轨） ----

    private fun handleStartWaterLinkCapture(result: MethodChannel.Result) {
        runOnMain {
            if (!CampusAssistAccessibilityService.isEnabledInSettings(appContext)) {
                result.success(statusOnly("accessibility_required"))
                return@runOnMain
            }
            val service = CampusAssistAccessibilityService.connectedService()
            if (service == null) {
                result.success(statusOnly("service_disconnected"))
                return@runOnMain
            }
            when (val resolution = resolveLaunchTarget()) {
                TargetResolution.Unverified -> result.success(statusOnly("target_unverified"))
                TargetResolution.NotInstalled -> result.success(statusOnly("app_not_installed"))
                TargetResolution.LaunchFailed -> result.success(statusOnly("launch_failed"))
                is TargetResolution.Ready -> {
                    val captureSessionId = service.startLinkCapture(TARGET_PACKAGE)
                    try {
                        appContext.startActivity(
                            resolution.launchIntent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                        )
                    } catch (_: Exception) {
                        service.abortLinkCaptureLaunchFailure(captureSessionId)
                        result.success(statusOnly("launch_failed"))
                        return@runOnMain
                    }
                    result.success(
                        linkedMapOf<String, Any>(
                            "status" to "started",
                            "phase" to WaterLinkCaptureState.Phase.LAUNCHING_YXY.apiName,
                        ),
                    )
                }
            }
        }
    }

    /**
     * 前台读取剪贴板并严格分流写入：
     * - open.xiaofubao.com/.../getCodeV2 → 主入口（saved_url）
     * - http(s)://ykt.tjrac.edu.cn/uwc_webapp...（含 token=，排除二级用水码页）→ 独立一级缓存（严禁覆盖 saved_url）
     * 任何分支都不返回、不记录完整 URL、query 参数或 JWT token。
     */
    private fun handleConsumeCapturedWaterLink(call: MethodCall, result: MethodChannel.Result) {
        val args = call.arguments
        if (args != null && args !is Map<*, *>) {
            badArgs(result)
            return
        }
        val onlyIfPending = (args as? Map<*, *>)?.get("onlyIfPending") as? Boolean ?: false
        runOnMain {
            val capture = CampusAssistRuntime.linkCaptureState
            capture.expireIfDue()
            val hasPending = capture.hasPendingClipboardRead()
            val failure = if (!hasPending) capture.consumeLastFailure() else null
            if (onlyIfPending && !hasPending) {
                if (failure != null) {
                    val (reason, phase) = failure
                    result.success(
                        linkedMapOf<String, Any?>(
                            "status" to "capture_failed",
                            "saved" to false,
                            "reason" to (WaterLinkCaptureState.sanitizeReason(reason) ?: "UNKNOWN"),
                            "phase" to phase?.apiName,
                        ),
                    )
                } else {
                    result.success(
                        linkedMapOf<String, Any?>(
                            "status" to "no_pending_task",
                            "saved" to false,
                        ),
                    )
                }
                return@runOnMain
            }

            if (hasPending) {
                capture.consumePendingClipboardRead()
                capture.consumeLastFailure()
            }

            val raw = readClipboardText()
            if (raw.isNullOrBlank()) {
                result.success(
                    linkedMapOf<String, Any?>(
                        "status" to "clipboard_empty",
                        "saved" to false,
                    ),
                )
                return@runOnMain
            }

            val outcome = classifyAndStoreClipboardLink(raw)
            if (outcome["saved"] == true) {
                clearClipboardSafe()
            }
            result.success(outcome)
        }
    }

    fun dispose() {
        mainHandler.removeCallbacksAndMessages(null)
        worker.shutdownNow()
    }

    private fun clearClipboardSafe() {
        try {
            val cm = appContext.getSystemService(Context.CLIPBOARD_SERVICE) as? ClipboardManager ?: return
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                cm.clearPrimaryClip()
            } else {
                cm.setPrimaryClip(android.content.ClipData.newPlainText("", ""))
            }
        } catch (_: Exception) {
            // 部分 ROM 后台或权限受限时忽略清理失败。
        }
    }

    private fun readClipboardText(): String? {
        return try {
            val cm = appContext.getSystemService(Context.CLIPBOARD_SERVICE) as? ClipboardManager
            val clip = cm?.primaryClip ?: return null
            if (clip.itemCount <= 0) return null
            clip.getItemAt(0)?.coerceToText(appContext)?.toString()?.trim()
        } catch (_: Exception) {
            null
        }
    }

    private fun classifyAndStoreClipboardLink(raw: String): Map<String, Any?> {
        val nowMs = System.currentTimeMillis()
        val validated = WaterCodePrefs.validatedUrl(raw)
            ?: return linkedMapOf("status" to "invalid_url", "saved" to false)

        if (WaterCodePrefs.isAuthExchangeUrl(validated)) {
            if (!WaterCodePrefs.isStrictAuthExchangeEntryUrl(validated)) {
                return linkedMapOf("status" to "invalid_primary_entry", "saved" to false)
            }
            val saved = waterPrefs.saveUrl(validated)
            return linkedMapOf(
                "status" to if (saved) "saved_primary_entry" else "save_failed",
                "saved" to saved,
                "target" to if (saved) "primary" else null,
            )
        }

        if (WaterCodePrefs.isTjracWaterHost(validated) && WaterCodePrefs.isUwcWebAppPath(validated)) {
            val token = WaterCodePrefs.extractToken(validated)
                ?: return linkedMapOf("status" to "missing_token", "saved" to false)
            if (!WaterCodePrefs.isTjracPrimaryWaterEntryUrl(validated)) {
                return linkedMapOf("status" to "secondary_page_rejected", "saved" to false)
            }
            val jwtExpMs = WaterCodePrefs.parseJwtExpMs(token)
            if (jwtExpMs != null && jwtExpMs <= nowMs + WaterCodePrefs.EXP_SAFETY_MARGIN_MS) {
                return linkedMapOf(
                    "status" to "token_expired",
                    "saved" to false,
                    "jwtExpParsed" to true,
                )
            }
            val existingPrimary = waterPrefs.getUrl()
            // 若已绑定 open.xiaofubao.com 换票主入口，则只写入一级缓存，不覆盖主入口；
            // 若未绑定或已绑的是旧直连链接，则同步覆盖主入口，避免被旧 saved_url 屏蔽。
            val saved = if (existingPrimary != null && WaterCodePrefs.isAuthExchangeUrl(existingPrimary)) {
                waterPrefs.saveCachedUwcEntryUrl(validated, nowMs)
            } else {
                waterPrefs.saveUrl(validated) && waterPrefs.saveCachedUwcEntryUrl(validated, nowMs)
            }
            return linkedMapOf(
                "status" to if (saved) "saved_uwc_cache" else "save_failed",
                "saved" to saved,
                "target" to if (saved) "uwc_cache" else null,
                "jwtExpParsed" to (jwtExpMs != null),
            )
        }

        return linkedMapOf("status" to "not_water_link", "saved" to false)
    }

    private fun handleGetWaterLinkCaptureStatus(result: MethodChannel.Result) {
        runOnMain { result.success(CampusAssistRuntime.linkCaptureState.statusMap()) }
    }

    private fun handleCancelWaterLinkCapture(result: MethodChannel.Result) {
        runOnMain {
            val service = CampusAssistAccessibilityService.connectedService()
            val cancelled = if (service != null) {
                service.cancelLinkCapture()
            } else {
                CampusAssistRuntime.linkCaptureState.cancel()
            }
            result.success(cancelled)
        }
    }

    private fun parseTaskId(args: Any?): String? {
        val map = args as? Map<*, *> ?: return null
        val taskId = map["taskId"] as? String ?: return null
        if (taskId.isBlank() || taskId.length > 128) return null
        return taskId
    }

    // ---- 参数与线程工具 ----

    private fun isValidPackageName(packageName: String): Boolean {
        if (packageName.length < 2 || packageName.length > 255) return false
        return PACKAGE_NAME_REGEX.matches(packageName)
    }

    private fun statusOnly(status: String): Map<String, Any> = linkedMapOf("status" to status)

    private fun badArgs(result: MethodChannel.Result) {
        result.error("bad_args", "invalid arguments", null)
    }

    private fun runOnMain(block: () -> Unit) {
        if (Looper.myLooper() == Looper.getMainLooper()) {
            block()
        } else {
            mainHandler.post { block() }
        }
    }
}

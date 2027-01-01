package io.github.yoim1ya2.renaicampus.assist

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.content.pm.ResolveInfo
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.provider.Settings
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.text.Collator
import java.util.Locale
import java.util.concurrent.Executors

/**
 * `renai_campus/assist_module` 通道实现（仅服务于全局开屏跳过设置与状态查询）。
 *
 * 只使用 applicationContext，不持有 Activity；除 getInstalledApps 在后台线程查询外，
 * 不读取、不记录、不回传任何页面文本、节点或坐标。
 */
class AssistModuleBridge(context: Context) {

    companion object {
        const val CHANNEL = "renai_campus/assist_module"

        private val PACKAGE_NAME_REGEX =
            Regex("^[A-Za-z][A-Za-z0-9_]*(\\.[A-Za-z][A-Za-z0-9_]*)+$")
    }

    private val appContext: Context = context.applicationContext
    private val prefs: CampusAssistPrefs = CampusAssistPrefs.getInstance(appContext)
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

    fun dispose() {
        mainHandler.removeCallbacksAndMessages(null)
        worker.shutdownNow()
    }

    // ---- 参数工具 ----


    private fun isValidPackageName(packageName: String): Boolean {
        if (packageName.length < 2 || packageName.length > 255) return false
        return PACKAGE_NAME_REGEX.matches(packageName)
    }

    private fun badArgs(result: MethodChannel.Result) {
        result.error("bad_args", "invalid arguments", null)
    }
}

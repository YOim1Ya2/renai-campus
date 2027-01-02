package io.github.yoim1ya2.renaicampus.reminder

import android.Manifest
import android.annotation.SuppressLint
import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Standalone `renai_campus/class_reminder` MethodChannel bridge.
 *
 * Strictly isolated from `newclass/native`, water code, assist, and express
 * bridges.
 */
internal class ClassReminderBridge(private val activity: Activity) {
    private val appContext: Context = activity.applicationContext
    private var pendingPermissionResult: MethodChannel.Result? = null

    fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "getStatus" -> result.success(ClassReminderAlarmManager.buildStatusMap(appContext))
                "updateSettings" -> handleUpdateSettings(call, result)
                "reschedule" -> {
                    ClassReminderAlarmManager.reschedule(appContext)
                    result.success(true)
                }
                "sendTestNotification" -> handleSendTestNotification(result)
                "requestNotificationPermission" -> handleRequestNotificationPermission(result)
                "openNotificationSettings" -> result.success(openNotificationSettings())
                "requestIgnoreBatteryOptimizations" -> result.success(requestIgnoreBatteryOptimizations())
                else -> result.notImplemented()
            }
        } catch (_: Exception) {
            try {
                result.error("internal_error", "class reminder operation failed", null)
            } catch (_: Exception) {
                // Result already replied or channel detached.
            }
        }
    }

    fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ): Boolean {
        if (requestCode != REQUEST_CODE_POST_NOTIFICATIONS) return false
        val pending = pendingPermissionResult
        pendingPermissionResult = null
        val granted = grantResults.isNotEmpty() &&
            grantResults[0] == PackageManager.PERMISSION_GRANTED &&
            ClassReminderNotifier.areNotificationsEnabled(appContext)
        try {
            pending?.success(granted)
        } catch (_: Exception) {
            // Channel already detached.
        }
        return true
    }

    fun dispose() {
        val pending = pendingPermissionResult
        pendingPermissionResult = null
        try {
            pending?.success(ClassReminderNotifier.areNotificationsEnabled(appContext))
        } catch (_: Exception) {
            // Ignore during engine teardown.
        }
    }

    private fun handleUpdateSettings(call: MethodCall, result: MethodChannel.Result) {
        val args = call.arguments as? Map<*, *>
        if (args == null) {
            result.error("bad_args", "invalid arguments", null)
            return
        }
        val enabled = args["enabled"] as? Boolean
        val leadMinutes = (args["leadMinutes"] as? Number)?.toInt()
        val alertMode = args["alertMode"] as? String

        ClassReminderPrefs.updateSettings(
            context = appContext,
            enabled = enabled,
            leadMinutes = leadMinutes,
            alertMode = alertMode,
        )
        ClassReminderNotifier.ensureChannels(appContext)
        ClassReminderAlarmManager.reschedule(appContext)
        result.success(ClassReminderAlarmManager.buildStatusMap(appContext))
    }

    private fun handleSendTestNotification(result: MethodChannel.Result) {
        if (!ClassReminderNotifier.areNotificationsEnabled(appContext)) {
            result.error("notifications_disabled", "系统通知权限未开启", null)
            return
        }
        val settings = ClassReminderPrefs.loadSettings(appContext)
        val ok = ClassReminderNotifier.sendTestNotification(
            context = appContext,
            leadMinutes = settings.leadMinutes,
            alertMode = settings.alertMode,
        )
        result.success(ok)
    }

    private fun handleRequestNotificationPermission(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
            result.success(ClassReminderNotifier.areNotificationsEnabled(appContext))
            return
        }
        val alreadyGranted = ContextCompat.checkSelfPermission(
            appContext,
            Manifest.permission.POST_NOTIFICATIONS,
        ) == PackageManager.PERMISSION_GRANTED
        if (alreadyGranted) {
            result.success(ClassReminderNotifier.areNotificationsEnabled(appContext))
            return
        }
        val previous = pendingPermissionResult
        pendingPermissionResult = result
        try {
            previous?.success(false)
        } catch (_: Exception) {
            // Ignore stale result.
        }
        ActivityCompat.requestPermissions(
            activity,
            arrayOf(Manifest.permission.POST_NOTIFICATIONS),
            REQUEST_CODE_POST_NOTIFICATIONS,
        )
    }

    private fun openNotificationSettings(): Boolean {
        val primary = Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).apply {
            putExtra(Settings.EXTRA_APP_PACKAGE, appContext.packageName)
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        if (tryStartActivity(primary)) return true
        val fallback = Intent(
            Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
            Uri.fromParts("package", appContext.packageName, null),
        ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        return tryStartActivity(fallback)
    }

    @SuppressLint("BatteryLife")
    private fun requestIgnoreBatteryOptimizations(): Boolean {
        if (!ClassReminderAlarmManager.isIgnoringBatteryOptimizations(appContext)) {
            val direct = Intent(
                Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS,
                Uri.parse("package:${appContext.packageName}"),
            ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            if (tryStartActivity(direct)) return true
        }
        val listSettings = Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        if (tryStartActivity(listSettings)) return true
        val details = Intent(
            Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
            Uri.fromParts("package", appContext.packageName, null),
        ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        return tryStartActivity(details)
    }

    private fun tryStartActivity(intent: Intent): Boolean {
        return try {
            activity.startActivity(intent)
            true
        } catch (_: Exception) {
            try {
                appContext.startActivity(intent)
                true
            } catch (_: Exception) {
                false
            }
        }
    }

    companion object {
        const val CHANNEL = "renai_campus/class_reminder"
        private const val REQUEST_CODE_POST_NOTIFICATIONS = 8102
    }
}

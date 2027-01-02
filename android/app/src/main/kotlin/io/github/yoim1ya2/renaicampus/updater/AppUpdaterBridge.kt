package io.github.yoim1ya2.renaicampus.updater

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileInputStream
import java.security.MessageDigest
import java.util.concurrent.Executors

/**
 * 独立的应用内更新原生通道，严格隔离于 newclass/native 及其他模块。
 */
class AppUpdaterBridge(context: Context) {
    private val appContext: Context = context.applicationContext
    private val mainHandler = Handler(Looper.getMainLooper())
    private val executor = Executors.newSingleThreadExecutor()
    @Volatile
    private var disposed = false

    fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "getUpdateCacheDir" -> getUpdateCacheDir(result)
            "computeFileSha256" -> computeFileSha256(call.argument<String>("filePath"), result)
            "canRequestPackageInstalls" -> result.success(canRequestPackageInstalls())
            "openUnknownSourcesSettings" -> result.success(openUnknownSourcesSettings())
            "installApk" -> installApk(call.argument<String>("filePath"), result)
            else -> result.notImplemented()
        }
    }

    fun dispose() {
        disposed = true
        executor.shutdownNow()
    }

    private fun ensureUpdatesDir(): File? {
        val dir = File(appContext.cacheDir, UPDATES_DIR_NAME)
        if (!dir.exists() && !dir.mkdirs()) {
            return null
        }
        return if (dir.isDirectory) dir else null
    }

    private fun resolveValidatedUpdateFile(rawPath: String?): File? {
        if (rawPath.isNullOrBlank()) return null
        val updatesDir = ensureUpdatesDir() ?: return null
        return try {
            val updatesCanonical = updatesDir.canonicalPath
            val prefix = if (updatesCanonical.endsWith(File.separator)) {
                updatesCanonical
            } else {
                "$updatesCanonical${File.separator}"
            }
            val candidate = File(rawPath)
            val candidateCanonical = candidate.canonicalPath
            if (!candidateCanonical.startsWith(prefix)) {
                return null
            }
            if (!candidate.exists() || !candidate.isFile) {
                return null
            }
            candidate
        } catch (_: Exception) {
            null
        }
    }

    private fun getUpdateCacheDir(result: MethodChannel.Result) {
        val dir = ensureUpdatesDir()
        if (dir == null) {
            result.error("cache_dir_unavailable", "Unable to create update cache directory", null)
            return
        }
        try {
            result.success(dir.canonicalPath)
        } catch (_: Exception) {
            result.success(dir.absolutePath)
        }
    }

    private fun computeFileSha256(filePath: String?, result: MethodChannel.Result) {
        val file = resolveValidatedUpdateFile(filePath)
        if (file == null) {
            result.error("invalid_file_path", "File must exist inside updates cache directory", null)
            return
        }
        if (disposed) {
            result.error("disposed", "Updater bridge has been disposed", null)
            return
        }
        try {
            executor.execute {
                try {
                    val digest = MessageDigest.getInstance("SHA-256")
                    val buffer = ByteArray(HASH_BUFFER_SIZE)
                    FileInputStream(file).use { input ->
                        while (true) {
                            val read = input.read(buffer)
                            if (read <= 0) break
                            digest.update(buffer, 0, read)
                        }
                    }
                    val hex = digest.digest().joinToString("") { byte ->
                        "%02x".format(byte.toInt() and 0xff)
                    }
                    postResult { result.success(hex) }
                } catch (e: Exception) {
                    postResult {
                        result.error(
                            "sha256_failed",
                            e.message ?: "Failed to compute SHA-256",
                            null,
                        )
                    }
                }
            }
        } catch (_: Exception) {
            result.error("executor_rejected", "Unable to schedule SHA-256 computation", null)
        }
    }

    private fun canRequestPackageInstalls(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            try {
                appContext.packageManager.canRequestPackageInstalls()
            } catch (_: Exception) {
                false
            }
        } else {
            true
        }
    }

    private fun openUnknownSourcesSettings(): Boolean {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            try {
                val intent = Intent(
                    Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                    Uri.parse("package:${appContext.packageName}"),
                ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                appContext.startActivity(intent)
                return true
            } catch (_: Exception) {
                // Fall back to app details settings below.
            }
        }
        return try {
            val fallbackIntent = Intent(
                Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                Uri.fromParts("package", appContext.packageName, null),
            ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            appContext.startActivity(fallbackIntent)
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun installApk(filePath: String?, result: MethodChannel.Result) {
        val file = resolveValidatedUpdateFile(filePath)
        if (file == null || file.length() <= 0L) {
            result.error("invalid_apk_path", "APK file is missing or outside updates directory", null)
            return
        }
        try {
            val authority = "${appContext.packageName}.update_file_provider"
            val uri = FileProvider.getUriForFile(appContext, authority, file)
            val intent = Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(uri, APK_MIME_TYPE)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            appContext.startActivity(intent)
            result.success(true)
        } catch (e: Exception) {
            result.error("install_failed", e.message ?: "Unable to launch package installer", null)
        }
    }

    private fun postResult(action: () -> Unit) {
        if (disposed) return
        mainHandler.post {
            if (!disposed) {
                action()
            }
        }
    }

    companion object {
        const val CHANNEL = "renai_campus/app_updater"
        private const val UPDATES_DIR_NAME = "updates"
        private const val HASH_BUFFER_SIZE = 64 * 1024
        private const val APK_MIME_TYPE = "application/vnd.android.package-archive"
    }
}

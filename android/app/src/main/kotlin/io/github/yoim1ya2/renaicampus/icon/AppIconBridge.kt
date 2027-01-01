package io.github.yoim1ya2.renaicampus.icon

import android.app.Activity
import android.app.PendingIntent
import android.content.ActivityNotFoundException
import android.content.ComponentName
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.ImageDecoder
import android.graphics.Paint
import android.graphics.Rect
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import android.util.Log
import androidx.core.content.pm.ShortcutInfoCompat
import androidx.core.content.pm.ShortcutManagerCompat
import androidx.core.graphics.drawable.IconCompat
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.github.yoim1ya2.renaicampus.MainActivity
import io.github.yoim1ya2.renaicampus.R
import java.io.File
import java.io.FileOutputStream
import java.util.concurrent.Executors
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

/**
 * 原生桌面图标独立通道（renai_campus/app_icon）：
 * - 4 套内置图标通过 activity-alias 真切换；
 * - 自定义相册图标通过零权限系统照片选择器裁方并创建桌面快捷方式；
 * 严格隔离于 newclass/native 既有契约。
 */
class AppIconBridge(private val activity: Activity) {
    private val mainHandler = Handler(Looper.getMainLooper())
    private val executor = Executors.newSingleThreadExecutor()

    private var pendingPickResult: MethodChannel.Result? = null

    fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "getCurrentIcon" -> result.success(getCurrentIcon())
            "setAppIcon" -> result.success(setAppIcon(call.argument<String>("iconKey")))
            "pickImageForShortcut" -> pickImageForShortcut(result)
            "createCustomShortcut" -> createCustomShortcut(
                imagePath = call.argument<String>("imagePath"),
                label = call.argument<String>("label"),
                result = result,
            )
            else -> result.notImplemented()
        }
    }

    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != REQ_PICK_SHORTCUT_ICON) return false
        val pending = pendingPickResult ?: return false
        pendingPickResult = null
        if (resultCode != Activity.RESULT_OK || data?.data == null) {
            Log.d(TAG, "pickImageForShortcut cancelled resultCode=$resultCode")
            pending.success(null)
            return true
        }
        cropAndCacheShortcutPreview(data.data!!, pending)
        return true
    }

    fun dispose() {
        pendingPickResult?.success(null)
        pendingPickResult = null
        executor.shutdownNow()
    }

    private fun getCurrentIcon(): String {
        return try {
            val appContext = activity.applicationContext
            val pm = appContext.packageManager
            for ((key, className) in ALIAS_ENTRIES) {
                val state = pm.getComponentEnabledSetting(
                    ComponentName(appContext.packageName, className),
                )
                if (state == PackageManager.COMPONENT_ENABLED_STATE_ENABLED) {
                    return key
                }
            }
            val defaultState = pm.getComponentEnabledSetting(
                ComponentName(appContext.packageName, ALIAS_DEFAULT),
            )
            if (defaultState == PackageManager.COMPONENT_ENABLED_STATE_DEFAULT) {
                KEY_DEFAULT
            } else {
                KEY_DEFAULT
            }
        } catch (e: Exception) {
            Log.d(TAG, "getCurrentIcon fallback=default error=${e.javaClass.simpleName}")
            KEY_DEFAULT
        }
    }

    private fun setAppIcon(iconKey: String?): Boolean {
        val targetClassName = ALIAS_MAP[iconKey] ?: return false
        return try {
            val appContext = activity.applicationContext
            val pm = appContext.packageManager
            val targetComponent = ComponentName(appContext.packageName, targetClassName)
            // 先启用目标 alias，再禁用其余 3 个 alias，确保任意时刻至少有 1 个入口处于启用状态。
            pm.setComponentEnabledSetting(
                targetComponent,
                PackageManager.COMPONENT_ENABLED_STATE_ENABLED,
                PackageManager.DONT_KILL_APP,
            )
            for ((key, className) in ALIAS_ENTRIES) {
                if (key == iconKey) continue
                pm.setComponentEnabledSetting(
                    ComponentName(appContext.packageName, className),
                    PackageManager.COMPONENT_ENABLED_STATE_DISABLED,
                    PackageManager.DONT_KILL_APP,
                )
            }
            Log.d(TAG, "setAppIcon switched target=$iconKey")
            true
        } catch (e: Exception) {
            Log.d(TAG, "setAppIcon failed target=$iconKey error=${e.javaClass.simpleName}")
            false
        }
    }

    private fun pickImageForShortcut(result: MethodChannel.Result) {
        pendingPickResult?.success(null)
        pendingPickResult = result
        val intent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            val picker = Intent(MediaStore.ACTION_PICK_IMAGES).apply {
                type = "image/*"
            }
            if (picker.resolveActivity(activity.packageManager) != null) {
                picker
            } else {
                openImageDocumentIntent()
            }
        } else {
            openImageDocumentIntent()
        }
        try {
            @Suppress("DEPRECATION")
            activity.startActivityForResult(intent, REQ_PICK_SHORTCUT_ICON)
        } catch (e: ActivityNotFoundException) {
            Log.d(TAG, "pickImageForShortcut failed error=${e.javaClass.simpleName}")
            pendingPickResult = null
            result.success(null)
        } catch (e: SecurityException) {
            Log.d(TAG, "pickImageForShortcut failed error=${e.javaClass.simpleName}")
            pendingPickResult = null
            result.success(null)
        }
    }

    private fun openImageDocumentIntent(): Intent =
        Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "image/*"
        }

    private fun cropAndCacheShortcutPreview(uri: Uri, result: MethodChannel.Result) {
        executor.execute {
            try {
                val decoded = decodeScaledBitmap(uri, MAX_DECODE_EDGE_PX)
                if (decoded == null) {
                    Log.d(TAG, "cropAndCacheShortcutPreview decode=null")
                    mainHandler.post { result.success(null) }
                    return@execute
                }
                val srcW = decoded.width
                val srcH = decoded.height
                val squared = centerCropSquare(decoded, PREVIEW_SIZE_PX)
                if (squared != decoded) {
                    decoded.recycle()
                }
                val cacheSubdir = File(activity.cacheDir, SHORTCUT_CACHE_DIR).apply { mkdirs() }
                val outFile = File(cacheSubdir, "shortcut_${System.currentTimeMillis()}.png")
                try {
                    FileOutputStream(outFile).use { stream ->
                        squared.compress(Bitmap.CompressFormat.PNG, 100, stream)
                    }
                } finally {
                    squared.recycle()
                }
                cacheSubdir.listFiles()?.forEach { existing ->
                    if (existing.isFile && existing.absolutePath != outFile.absolutePath) {
                        existing.delete()
                    }
                }
                Log.d(
                    TAG,
                    "cropAndCacheShortcutPreview ok src=${srcW}x${srcH} preview=${PREVIEW_SIZE_PX}x${PREVIEW_SIZE_PX}",
                )
                mainHandler.post { result.success(outFile.absolutePath) }
            } catch (e: Exception) {
                Log.d(TAG, "cropAndCacheShortcutPreview error=${e.javaClass.simpleName}")
                mainHandler.post { result.success(null) }
            }
        }
    }

    private fun createCustomShortcut(
        imagePath: String?,
        label: String?,
        result: MethodChannel.Result,
    ) {
        val appContext = activity.applicationContext
        if (imagePath.isNullOrBlank()) {
            Log.d(TAG, "createCustomShortcut rejected reason=decode_failed emptyPath=true")
            result.success(shortcutError("decode_failed", "未选择图片，请先从相册选择一张图片"))
            return
        }
        val supported = try {
            ShortcutManagerCompat.isRequestPinShortcutSupported(appContext)
        } catch (e: Exception) {
            Log.d(TAG, "isRequestPinShortcutSupported error=${e.javaClass.simpleName}")
            false
        }
        val baseLabel = label?.trim()?.takeIf { it.isNotEmpty() }?.take(MAX_LABEL_LENGTH)
            ?: DEFAULT_SHORTCUT_LABEL
        val resolvedLabel = resolveUniqueShortcutLabel(appContext, baseLabel)
        val labelDeduplicated = resolvedLabel != baseLabel
        Log.d(
            TAG,
            "createCustomShortcut start supported=$supported labelLen=${baseLabel.length} deduplicated=$labelDeduplicated",
        )
        if (!supported) {
            result.success(
                shortcutError("unsupported", "当前系统桌面不支持直接创建快捷方式，请检查系统桌面设置"),
            )
            return
        }

        executor.execute {
            try {
                val allowedDir = File(activity.cacheDir, SHORTCUT_CACHE_DIR).canonicalFile
                val targetFile = File(imagePath).canonicalFile
                val allowedPrefix = allowedDir.path + File.separator
                val inAllowedCache = targetFile.path.startsWith(allowedPrefix) && targetFile.isFile
                if (!inAllowedCache) {
                    Log.d(TAG, "createCustomShortcut cacheCheck=false exists=${targetFile.isFile}")
                    mainHandler.post {
                        result.success(
                            shortcutError("decode_failed", "所选图片缓存已失效，请重新从相册选图"),
                        )
                    }
                    return@execute
                }

                val source = BitmapFactory.decodeFile(targetFile.path)
                if (source == null) {
                    Log.d(TAG, "createCustomShortcut decodeFile=null")
                    mainHandler.post {
                        result.success(
                            shortcutError("decode_failed", "无法解码所选图片，请更换其他图片重试"),
                        )
                    }
                    return@execute
                }

                val srcW = source.width
                val srcH = source.height
                // 严格收敛到 192x192 位图并用 createWithBitmap，避免国产桌面 Binder IPC 丢弃或自适应图标拒收。
                val scaledBitmap = centerCropSquare(source, SHORTCUT_ICON_SIZE_PX)
                if (scaledBitmap != source) {
                    source.recycle()
                }
                Log.d(
                    TAG,
                    "createCustomShortcut bitmap ready src=${srcW}x${srcH} " +
                        "scaled=${scaledBitmap.width}x${scaledBitmap.height} " +
                        "bytes=${scaledBitmap.allocationByteCount}",
                )

                val shortcutId = "renai_custom_${System.currentTimeMillis()}"
                val launchIntent = Intent(appContext, MainActivity::class.java).apply {
                    action = Intent.ACTION_MAIN
                    putExtra(EXTRA_SHORTCUT_ID, shortcutId)
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
                }
                // 不调用 setActivity(...)，避免绑定非 MAIN/LAUNCHER Activity 被系统拒建。
                val shortcutInfo = ShortcutInfoCompat.Builder(appContext, shortcutId)
                    .setShortLabel(resolvedLabel)
                    .setLongLabel(resolvedLabel)
                    .setIcon(IconCompat.createWithBitmap(scaledBitmap))
                    .setIntent(launchIntent)
                    .build()

                val callbackIntent = Intent(appContext, CustomShortcutPinnedReceiver::class.java).apply {
                    action = CustomShortcutPinnedReceiver.ACTION_PINNED
                    putExtra(CustomShortcutPinnedReceiver.EXTRA_SHORTCUT_ID, shortcutId)
                }
                val pinnedCallback = PendingIntent.getBroadcast(
                    appContext,
                    PIN_SHORTCUT_CALLBACK_REQUEST_CODE,
                    callbackIntent,
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
                )

                mainHandler.post {
                    try {
                        val accepted = ShortcutManagerCompat.requestPinShortcut(
                            appContext,
                            shortcutInfo,
                            pinnedCallback.intentSender,
                        )
                        Log.d(TAG, "createCustomShortcut requestPinShortcut accepted=$accepted")
                        if (accepted) {
                            result.success(
                                mapOf(
                                    "ok" to true,
                                    "reason" to "requested",
                                    "message" to "",
                                ),
                            )
                        } else {
                            result.success(
                                shortcutError(
                                    "rejected",
                                    "系统桌面拒绝了快捷方式添加请求，请确认未开启「锁定桌面布局」且「桌面快捷方式」权限已设为允许",
                                ),
                            )
                        }
                    } catch (e: Exception) {
                        Log.d(
                            TAG,
                            "createCustomShortcut requestPinShortcut error=${e.javaClass.simpleName}",
                        )
                        result.success(
                            shortcutError(
                                "exception",
                                "发起桌面快捷方式失败（${e.javaClass.simpleName}）：${e.message?.take(80) ?: "请检查桌面快捷方式权限"}",
                            ),
                        )
                    }
                }
            } catch (e: Exception) {
                Log.d(TAG, "createCustomShortcut worker error=${e.javaClass.simpleName}")
                mainHandler.post {
                    result.success(
                        shortcutError(
                            "exception",
                            "处理快捷方式图标时出错（${e.javaClass.simpleName}），请重新选图后重试",
                        ),
                    )
                }
            }
        }
    }

    private fun resolveUniqueShortcutLabel(
        appContext: android.content.Context,
        baseLabel: String,
    ): String {
        val occupied = mutableSetOf<String>()
        try {
            occupied.add(appContext.getString(R.string.app_name))
        } catch (_: Exception) {
            occupied.add(DEFAULT_SHORTCUT_LABEL)
        }
        try {
            val pinned = ShortcutManagerCompat.getShortcuts(
                appContext,
                ShortcutManagerCompat.FLAG_MATCH_PINNED,
            )
            for (item in pinned) {
                item.shortLabel?.toString()?.let(occupied::add)
            }
        } catch (e: Exception) {
            Log.d(TAG, "getPinnedShortcuts error=${e.javaClass.simpleName}")
        }
        if (baseLabel !in occupied) return baseLabel
        // vivo OriginOS 等桌面会拦截与主应用图标或已有快捷方式完全同名的固定请求；
        // 追加不可见零宽空格（U+200B）以保持桌面视觉仍为「仁爱校园」且绕过同名去重拦截。
        var candidate = baseLabel
        repeat(MAX_DEDUP_SUFFIX_COUNT) {
            candidate += ZERO_WIDTH_SPACE
            if (candidate !in occupied) return candidate
        }
        return candidate
    }

    private fun shortcutError(reason: String, message: String): Map<String, Any> = mapOf(
        "ok" to false,
        "reason" to reason,
        "message" to message,
    )

    private fun decodeScaledBitmap(uri: Uri, maxEdge: Int): Bitmap? {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            val source = ImageDecoder.createSource(activity.contentResolver, uri)
            return ImageDecoder.decodeBitmap(source) { decoder, info, _ ->
                decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
                val width = info.size.width
                val height = info.size.height
                val longest = max(width, height)
                if (longest > maxEdge && longest > 0) {
                    val scale = maxEdge.toFloat() / longest.toFloat()
                    decoder.setTargetSize(
                        max(1, (width * scale).roundToInt()),
                        max(1, (height * scale).roundToInt()),
                    )
                }
            }
        }
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        activity.contentResolver.openInputStream(uri)?.use { input ->
            BitmapFactory.decodeStream(input, null, bounds)
        } ?: return null
        val longest = max(bounds.outWidth, bounds.outHeight)
        if (longest <= 0) return null
        var sampleSize = 1
        while (longest / sampleSize > maxEdge * 2) {
            sampleSize *= 2
        }
        val opts = BitmapFactory.Options().apply { inSampleSize = sampleSize }
        return activity.contentResolver.openInputStream(uri)?.use { input ->
            BitmapFactory.decodeStream(input, null, opts)
        }
    }

    private fun centerCropSquare(source: Bitmap, targetSize: Int): Bitmap {
        val side = min(source.width, source.height)
        val left = (source.width - side) / 2
        val top = (source.height - side) / 2
        val output = Bitmap.createBitmap(targetSize, targetSize, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(output)
        val paint = Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG)
        canvas.drawBitmap(
            source,
            Rect(left, top, left + side, top + side),
            Rect(0, 0, targetSize, targetSize),
            paint,
        )
        return output
    }

    companion object {
        const val CHANNEL = "renai_campus/app_icon"
        const val KEY_DEFAULT = "default"
        const val KEY_CLASSIC = "classic"
        const val KEY_PRESET_2 = "preset_2"
        const val KEY_PRESET_3 = "preset_3"

        private const val TAG = "RenaiAppIcon"
        private const val ALIAS_PREFIX = "io.github.yoim1ya2.renaicampus"
        private const val ALIAS_DEFAULT = "$ALIAS_PREFIX.LauncherAliasDefault"
        private const val ALIAS_CLASSIC = "$ALIAS_PREFIX.LauncherAliasClassic"
        private const val ALIAS_PRESET_2 = "$ALIAS_PREFIX.LauncherAliasPreset2"
        private const val ALIAS_PRESET_3 = "$ALIAS_PREFIX.LauncherAliasPreset3"

        private val ALIAS_ENTRIES = listOf(
            KEY_DEFAULT to ALIAS_DEFAULT,
            KEY_CLASSIC to ALIAS_CLASSIC,
            KEY_PRESET_2 to ALIAS_PRESET_2,
            KEY_PRESET_3 to ALIAS_PRESET_3,
        )
        private val ALIAS_MAP = ALIAS_ENTRIES.toMap()

        private const val SHORTCUT_CACHE_DIR = "custom_app_icons"
        private const val DEFAULT_SHORTCUT_LABEL = "仁爱校园"
        private const val EXTRA_SHORTCUT_ID = "renai_shortcut_id"
        private const val ZERO_WIDTH_SPACE = "\u200B"
        private const val MAX_DEDUP_SUFFIX_COUNT = 8
        private const val MAX_LABEL_LENGTH = 24
        private const val MAX_DECODE_EDGE_PX = 1440
        private const val PREVIEW_SIZE_PX = 512
        private const val SHORTCUT_ICON_SIZE_PX = 192
        private const val REQ_PICK_SHORTCUT_ICON = 7401
        private const val PIN_SHORTCUT_CALLBACK_REQUEST_CODE = 7402
    }
}

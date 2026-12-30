package io.github.yoim1ya2.renaicampus.timetable

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.ContentValues
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.ImageDecoder
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import androidx.core.content.FileProvider
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.FileOutputStream
import java.nio.charset.StandardCharsets
import java.util.concurrent.Executors
import kotlin.math.max
import kotlin.math.roundToInt

/**
 * 原生课表工具通道：负责零权限系统相册选图（并拷贝缩放至应用私有目录）、
 * 课表 JSON 文件导出/分享/导入，严格隔离于 newclass/native 通道契约。
 */
class TimetableToolsBridge(private val activity: Activity) {
    private val mainHandler = Handler(Looper.getMainLooper())
    private val executor = Executors.newSingleThreadExecutor()

    private var pendingImageResult: MethodChannel.Result? = null
    private var pendingExportResult: MethodChannel.Result? = null
    private var pendingExportContent: String? = null
    private var pendingExportBytes: ByteArray? = null
    private var pendingImportResult: MethodChannel.Result? = null

    fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "pickBackgroundImage" -> pickBackgroundImage(result)
            "deleteBackgroundImage" -> deleteBackgroundImage(call.argument<String>("path"), result)
            "exportScheduleFile" -> exportScheduleFile(
                filename = call.argument<String>("filename"),
                content = call.argument<String>("content"),
                mimeType = call.argument<String>("mimeType"),
                result = result,
            )
            "shareScheduleFile" -> shareScheduleFile(
                filename = call.argument<String>("filename"),
                content = call.argument<String>("content"),
                subject = call.argument<String>("subject"),
                result = result,
            )
            "shareScheduleText" -> shareScheduleText(
                text = call.argument<String>("text"),
                subject = call.argument<String>("subject"),
                result = result,
            )
            "saveScheduleImage" -> saveScheduleImage(
                filename = call.argument<String>("filename"),
                bytes = call.argument<ByteArray>("bytes"),
                result = result,
            )
            "shareScheduleImage" -> shareScheduleImage(
                filename = call.argument<String>("filename"),
                bytes = call.argument<ByteArray>("bytes"),
                subject = call.argument<String>("subject"),
                result = result,
            )
            "pickScheduleFile" -> pickScheduleFile(result)
            else -> result.notImplemented()
        }
    }

    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        return when (requestCode) {
            REQ_PICK_BACKGROUND -> {
                val pending = pendingImageResult ?: return false
                pendingImageResult = null
                if (resultCode != Activity.RESULT_OK || data?.data == null) {
                    pending.success(null)
                    return true
                }
                copyAndOptimizeBackground(data.data!!, pending)
                true
            }
            REQ_EXPORT_SCHEDULE -> {
                val pending = pendingExportResult ?: return false
                val content = pendingExportContent
                val bytes = pendingExportBytes
                pendingExportResult = null
                pendingExportContent = null
                pendingExportBytes = null
                if (resultCode != Activity.RESULT_OK || data?.data == null) {
                    pending.success(false)
                    return true
                }
                when {
                    bytes != null -> writeBytesToUri(data.data!!, bytes, pending)
                    content != null -> writeTextToUri(data.data!!, content, pending)
                    else -> pending.success(false)
                }
                true
            }
            REQ_PICK_SCHEDULE -> {
                val pending = pendingImportResult ?: return false
                pendingImportResult = null
                if (resultCode != Activity.RESULT_OK || data?.data == null) {
                    pending.success(null)
                    return true
                }
                readTextFromUri(data.data!!, pending)
                true
            }
            else -> false
        }
    }

    fun dispose() {
        pendingImageResult?.success(null)
        pendingImageResult = null
        pendingExportResult?.success(false)
        pendingExportResult = null
        pendingExportContent = null
        pendingExportBytes = null
        pendingImportResult?.success(null)
        pendingImportResult = null
        executor.shutdownNow()
    }

    private fun pickBackgroundImage(result: MethodChannel.Result) {
        pendingImageResult?.success(null)
        pendingImageResult = result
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
            activity.startActivityForResult(intent, REQ_PICK_BACKGROUND)
        } catch (_: ActivityNotFoundException) {
            pendingImageResult = null
            result.success(null)
        } catch (_: SecurityException) {
            pendingImageResult = null
            result.success(null)
        }
    }

    private fun openImageDocumentIntent(): Intent =
        Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "image/*"
        }

    private fun copyAndOptimizeBackground(uri: Uri, result: MethodChannel.Result) {
        executor.execute {
            try {
                val bitmap = decodeScaledBitmap(uri, MAX_BACKGROUND_EDGE_PX)
                if (bitmap == null) {
                    mainHandler.post { result.success(null) }
                    return@execute
                }
                val bgDir = File(activity.filesDir, BACKGROUND_DIR_NAME).apply { mkdirs() }
                val outFile = File(bgDir, "bg_${System.currentTimeMillis()}.jpg")
                try {
                    FileOutputStream(outFile).use { stream ->
                        bitmap.compress(Bitmap.CompressFormat.JPEG, JPEG_QUALITY, stream)
                    }
                } finally {
                    bitmap.recycle()
                }
                // Clean up older background copies after the new image is persisted safely.
                bgDir.listFiles()?.forEach { existing ->
                    if (existing.isFile && existing.absolutePath != outFile.absolutePath) {
                        existing.delete()
                    }
                }
                mainHandler.post { result.success(outFile.absolutePath) }
            } catch (_: Exception) {
                mainHandler.post { result.success(null) }
            }
        }
    }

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
        val decoded = activity.contentResolver.openInputStream(uri)?.use { input ->
            BitmapFactory.decodeStream(input, null, opts)
        } ?: return null
        val decodedLongest = max(decoded.width, decoded.height)
        if (decodedLongest <= maxEdge) return decoded
        val scale = maxEdge.toFloat() / decodedLongest.toFloat()
        val scaled = Bitmap.createScaledBitmap(
            decoded,
            max(1, (decoded.width * scale).roundToInt()),
            max(1, (decoded.height * scale).roundToInt()),
            true,
        )
        if (scaled != decoded) decoded.recycle()
        return scaled
    }

    private fun deleteBackgroundImage(rawPath: String?, result: MethodChannel.Result) {
        if (rawPath.isNullOrBlank()) {
            result.success(false)
            return
        }
        executor.execute {
            val deleted = try {
                val bgDir = File(activity.filesDir, BACKGROUND_DIR_NAME).canonicalFile
                val target = File(rawPath).canonicalFile
                val allowedPrefix = bgDir.path + File.separator
                if (target.path.startsWith(allowedPrefix) && target.isFile) {
                    target.delete()
                } else {
                    false
                }
            } catch (_: Exception) {
                false
            }
            mainHandler.post { result.success(deleted) }
        }
    }

    private fun exportScheduleFile(
        filename: String?,
        content: String?,
        mimeType: String?,
        result: MethodChannel.Result,
    ) {
        if (content.isNullOrEmpty()) {
            result.success(false)
            return
        }
        pendingExportResult?.success(false)
        pendingExportResult = result
        pendingExportContent = content
        pendingExportBytes = null
        val safeName = sanitizeFilename(filename)
        val resolvedMime = mimeType?.takeIf { it.isNotBlank() } ?: "application/json"
        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = resolvedMime
            putExtra(Intent.EXTRA_TITLE, safeName)
        }
        try {
            @Suppress("DEPRECATION")
            activity.startActivityForResult(intent, REQ_EXPORT_SCHEDULE)
        } catch (_: ActivityNotFoundException) {
            pendingExportResult = null
            pendingExportContent = null
            result.success(false)
        } catch (_: SecurityException) {
            pendingExportResult = null
            pendingExportContent = null
            result.success(false)
        }
    }

    private fun writeTextToUri(uri: Uri, content: String, result: MethodChannel.Result) {
        writeBytesToUri(uri, content.toByteArray(StandardCharsets.UTF_8), result)
    }

    private fun writeBytesToUri(uri: Uri, bytes: ByteArray, result: MethodChannel.Result) {
        executor.execute {
            val ok = try {
                activity.contentResolver.openOutputStream(uri, "wt")?.use { output ->
                    output.write(bytes)
                    output.flush()
                    true
                } ?: false
            } catch (_: Exception) {
                false
            }
            mainHandler.post { result.success(ok) }
        }
    }

    private fun saveScheduleImage(
        filename: String?,
        bytes: ByteArray?,
        result: MethodChannel.Result,
    ) {
        if (bytes == null || bytes.isEmpty()) {
            result.success(false)
            return
        }
        val safeName = sanitizeFilename(filename, defaultName = "renai_schedule.png")
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            executor.execute {
                val ok = try {
                    val values = ContentValues().apply {
                        put(MediaStore.Images.Media.DISPLAY_NAME, safeName)
                        put(MediaStore.Images.Media.MIME_TYPE, "image/png")
                        put(
                            MediaStore.Images.Media.RELATIVE_PATH,
                            "${Environment.DIRECTORY_PICTURES}/仁爱校园",
                        )
                        put(MediaStore.Images.Media.IS_PENDING, 1)
                    }
                    val resolver = activity.contentResolver
                    val uri = resolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values)
                    if (uri == null) {
                        false
                    } else {
                        val written = try {
                            resolver.openOutputStream(uri)?.use { output ->
                                output.write(bytes)
                                output.flush()
                                true
                            } ?: false
                        } catch (_: Exception) {
                            resolver.delete(uri, null, null)
                            false
                        }
                        if (written) {
                            val done = ContentValues().apply {
                                put(MediaStore.Images.Media.IS_PENDING, 0)
                            }
                            resolver.update(uri, done, null, null)
                        }
                        written
                    }
                } catch (_: Exception) {
                    false
                }
                mainHandler.post { result.success(ok) }
            }
            return
        }
        // API 26-28 fallback: zero-permission document saver.
        pendingExportResult?.success(false)
        pendingExportResult = result
        pendingExportContent = null
        pendingExportBytes = bytes
        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "image/png"
            putExtra(Intent.EXTRA_TITLE, safeName)
        }
        try {
            @Suppress("DEPRECATION")
            activity.startActivityForResult(intent, REQ_EXPORT_SCHEDULE)
        } catch (_: Exception) {
            pendingExportResult = null
            pendingExportBytes = null
            result.success(false)
        }
    }

    private fun shareScheduleImage(
        filename: String?,
        bytes: ByteArray?,
        subject: String?,
        result: MethodChannel.Result,
    ) {
        if (bytes == null || bytes.isEmpty()) {
            result.success(false)
            return
        }
        val safeName = sanitizeFilename(filename, defaultName = "renai_schedule.png")
        executor.execute {
            try {
                val shareDir = File(activity.cacheDir, SHARED_SCHEDULE_DIR_NAME).apply { mkdirs() }
                shareDir.listFiles()?.forEach { it.delete() }
                val file = File(shareDir, safeName)
                file.writeBytes(bytes)
                val uri = FileProvider.getUriForFile(
                    activity,
                    "${activity.packageName}.fileprovider",
                    file,
                )
                val sendIntent = Intent(Intent.ACTION_SEND).apply {
                    type = "image/png"
                    putExtra(Intent.EXTRA_STREAM, uri)
                    if (!subject.isNullOrBlank()) {
                        putExtra(Intent.EXTRA_SUBJECT, subject)
                    }
                    addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                }
                val chooser = Intent.createChooser(sendIntent, subject ?: "分享高清课表图")
                mainHandler.post {
                    try {
                        activity.startActivity(chooser)
                        result.success(true)
                    } catch (_: Exception) {
                        result.success(false)
                    }
                }
            } catch (_: Exception) {
                mainHandler.post { result.success(false) }
            }
        }
    }

    private fun shareScheduleFile(
        filename: String?,
        content: String?,
        subject: String?,
        result: MethodChannel.Result,
    ) {
        if (content.isNullOrEmpty()) {
            result.success(false)
            return
        }
        val safeName = sanitizeFilename(filename)
        executor.execute {
            try {
                val shareDir = File(activity.cacheDir, SHARED_SCHEDULE_DIR_NAME).apply { mkdirs() }
                shareDir.listFiles()?.forEach { it.delete() }
                val file = File(shareDir, safeName)
                file.writeText(content, StandardCharsets.UTF_8)
                val uri = FileProvider.getUriForFile(
                    activity,
                    "${activity.packageName}.fileprovider",
                    file,
                )
                val sendIntent = Intent(Intent.ACTION_SEND).apply {
                    type = "application/json"
                    putExtra(Intent.EXTRA_STREAM, uri)
                    if (!subject.isNullOrBlank()) {
                        putExtra(Intent.EXTRA_SUBJECT, subject)
                    }
                    addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                }
                val chooser = Intent.createChooser(sendIntent, subject ?: "分享课表文件")
                mainHandler.post {
                    try {
                        activity.startActivity(chooser)
                        result.success(true)
                    } catch (_: Exception) {
                        result.success(false)
                    }
                }
            } catch (_: Exception) {
                mainHandler.post { result.success(false) }
            }
        }
    }

    private fun shareScheduleText(
        text: String?,
        subject: String?,
        result: MethodChannel.Result,
    ) {
        if (text.isNullOrBlank()) {
            result.success(false)
            return
        }
        try {
            val sendIntent = Intent(Intent.ACTION_SEND).apply {
                type = "text/plain"
                putExtra(Intent.EXTRA_TEXT, text)
                if (!subject.isNullOrBlank()) {
                    putExtra(Intent.EXTRA_SUBJECT, subject)
                }
            }
            activity.startActivity(Intent.createChooser(sendIntent, subject ?: "分享课表"))
            result.success(true)
        } catch (_: Exception) {
            result.success(false)
        }
    }

    private fun pickScheduleFile(result: MethodChannel.Result) {
        pendingImportResult?.success(null)
        pendingImportResult = result
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "*/*"
            putExtra(
                Intent.EXTRA_MIME_TYPES,
                arrayOf("application/json", "text/plain", "application/octet-stream"),
            )
        }
        try {
            @Suppress("DEPRECATION")
            activity.startActivityForResult(intent, REQ_PICK_SCHEDULE)
        } catch (_: ActivityNotFoundException) {
            pendingImportResult = null
            result.success(null)
        } catch (_: SecurityException) {
            pendingImportResult = null
            result.success(null)
        }
    }

    private fun readTextFromUri(uri: Uri, result: MethodChannel.Result) {
        executor.execute {
            try {
                val input = activity.contentResolver.openInputStream(uri)
                if (input == null) {
                    mainHandler.post { result.success(null) }
                    return@execute
                }
                val buffer = ByteArray(8192)
                val out = ByteArrayOutputStream()
                var total = 0
                input.use { stream ->
                    while (true) {
                        val read = stream.read(buffer)
                        if (read <= 0) break
                        total += read
                        if (total > MAX_IMPORT_BYTES) {
                            mainHandler.post {
                                result.error("file_too_large", "课表文件超过大小限制", null)
                            }
                            return@execute
                        }
                        out.write(buffer, 0, read)
                    }
                }
                val text = out.toString(StandardCharsets.UTF_8.name())
                mainHandler.post { result.success(text) }
            } catch (_: Exception) {
                mainHandler.post { result.success(null) }
            }
        }
    }

    private fun sanitizeFilename(
        raw: String?,
        defaultName: String = "renai_schedule.renai.json",
    ): String {
        val cleaned = (raw ?: "")
            .replace(Regex("[\\\\/:*?\"<>|\\p{Cntrl}]"), "_")
            .trim()
        return if (cleaned.isEmpty()) defaultName else cleaned
    }

    companion object {
        const val CHANNEL = "renai_campus/timetable_tools"
        private const val BACKGROUND_DIR_NAME = "timetable_backgrounds"
        private const val SHARED_SCHEDULE_DIR_NAME = "shared_schedules"
        private const val MAX_BACKGROUND_EDGE_PX = 2160
        private const val JPEG_QUALITY = 90
        private const val MAX_IMPORT_BYTES = 2 * 1024 * 1024
        private const val REQ_PICK_BACKGROUND = 7301
        private const val REQ_EXPORT_SCHEDULE = 7302
        private const val REQ_PICK_SCHEDULE = 7303
    }
}

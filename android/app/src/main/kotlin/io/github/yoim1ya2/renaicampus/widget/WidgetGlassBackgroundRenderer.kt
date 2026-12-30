package io.github.yoim1ya2.renaicampus.widget

import android.graphics.Bitmap
import android.graphics.BitmapShader
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RadialGradient
import android.graphics.RectF
import android.graphics.Shader
import android.util.LruCache
import java.util.Random
import kotlin.math.min
import kotlin.math.roundToInt

/**
 * Pure Canvas offscreen renderer for the "minimal frosted glass + warm stone paper watery glow"
 * schedule widget background.
 *
 * Renders at capped resolution (<= 680x340 for 4x2, <= 680x176 for 4x1) to stay safely under
 * RemoteViews Binder IPC limits, and caches bitmaps in memory by (sizeType, isDark, fluidHueIndex).
 */
internal object WidgetGlassBackgroundRenderer {

    enum class SizeType(
        val nominalWidthDp: Float,
        val nominalHeightDp: Float,
        val maxWidthPx: Int,
        val maxHeightPx: Int,
        val cornerRadiusDp: Float,
    ) {
        STANDARD_4X2(
            nominalWidthDp = 340f,
            nominalHeightDp = 170f,
            maxWidthPx = 680,
            maxHeightPx = 340,
            cornerRadiusDp = 24f,
        ),
        COMPACT_4X1(
            nominalWidthDp = 340f,
            nominalHeightDp = 88f,
            maxWidthPx = 680,
            maxHeightPx = 176,
            cornerRadiusDp = 22f,
        ),
    }

    internal data class SubjectGlassPalette(
        val barLight: Int,
        val barDark: Int,
        val fluidLightA: Int,
        val fluidLightB: Int,
        val fluidLightC: Int,
        val fluidDarkA: Int,
        val fluidDarkB: Int,
        val fluidDarkC: Int,
    )

    const val EMPTY_HUE_INDEX = 5

    // 6-group restrained subject fluid palette (colorIndex % 6; empty/no-class forces 5).
    val SUBJECT_PALETTE: List<SubjectGlassPalette> = listOf(
        // 0: 翡翠松绿
        SubjectGlassPalette(
            barLight = 0xFF1D8A5E.toInt(),
            barDark = 0xFF44C490.toInt(),
            fluidLightA = 0xFF52C9B0.toInt(),
            fluidLightB = 0xFF8CE0CC.toInt(),
            fluidLightC = 0xFF2E8F80.toInt(),
            fluidDarkA = 0xFF2FA88E.toInt(),
            fluidDarkB = 0xFF1B6E68.toInt(),
            fluidDarkC = 0xFF104447.toInt(),
        ),
        // 1: 晴空琉璃
        SubjectGlassPalette(
            barLight = 0xFF2F7AD1.toInt(),
            barDark = 0xFF5EA4F2.toInt(),
            fluidLightA = 0xFF69B0F5.toInt(),
            fluidLightB = 0xFFA6D1FA.toInt(),
            fluidLightC = 0xFF3B7CC2.toInt(),
            fluidDarkA = 0xFF3578BD.toInt(),
            fluidDarkB = 0xFF204D85.toInt(),
            fluidDarkC = 0xFF143154.toInt(),
        ),
        // 2: 暖阳琥珀
        SubjectGlassPalette(
            barLight = 0xFFC97A16.toInt(),
            barDark = 0xFFEBAA4B.toInt(),
            fluidLightA = 0xFFF0B565.toInt(),
            fluidLightB = 0xFFF7D6A1.toInt(),
            fluidLightC = 0xFFBD7A28.toInt(),
            fluidDarkA = 0xFFBA7B2C.toInt(),
            fluidDarkB = 0xFF784A1A.toInt(),
            fluidDarkC = 0xFF4A2D10.toInt(),
        ),
        // 3: 绯陶暖红
        SubjectGlassPalette(
            barLight = 0xFFC24B36.toInt(),
            barDark = 0xFFE87A66.toInt(),
            fluidLightA = 0xFFEB8C7A.toInt(),
            fluidLightB = 0xFFF5BEB3.toInt(),
            fluidLightC = 0xFFB85140.toInt(),
            fluidDarkA = 0xFFB54F40.toInt(),
            fluidDarkB = 0xFF752E28.toInt(),
            fluidDarkC = 0xFF471B1A.toInt(),
        ),
        // 4: 藕荷雅紫
        SubjectGlassPalette(
            barLight = 0xFF7D5CC6.toInt(),
            barDark = 0xFFA78CE8.toInt(),
            fluidLightA = 0xFFA991E6.toInt(),
            fluidLightB = 0xFFCFC0F5.toInt(),
            fluidLightC = 0xFF6E52B0.toInt(),
            fluidDarkA = 0xFF6D52AD.toInt(),
            fluidDarkB = 0xFF463278.toInt(),
            fluidDarkC = 0xFF291D4A.toInt(),
        ),
        // 5: 雾青石纸 (empty/no-class forced default)
        SubjectGlassPalette(
            barLight = 0xFF7A8580.toInt(),
            barDark = 0xFF8E9994.toInt(),
            fluidLightA = 0xFF9BB5AC.toInt(),
            fluidLightB = 0xFFC4D6D0.toInt(),
            fluidLightC = 0xFF6C857D.toInt(),
            fluidDarkA = 0xFF4E6963.toInt(),
            fluidDarkB = 0xFF2E423F.toInt(),
            fluidDarkC = 0xFF1D2B2A.toInt(),
        ),
    )

    // L1 asymmetric base colors (left-solid -> right-translucent)
    private const val LIGHT_LEFT_BASE = 0xDBF7F5F0.toInt() // 86%
    private const val LIGHT_RIGHT_BASE = 0xADF4F1EA.toInt() // 68%
    private const val DARK_LEFT_BASE = 0xD6191B1B.toInt() // 84%
    private const val DARK_RIGHT_BASE = 0xA816191A.toInt() // 66%

    private const val LIGHT_LEFT_RGB = 0x00F7F5F0
    private const val DARK_LEFT_RGB = 0x00191B1B

    private const val LIGHT_SKY_START = 0x24FFFFFF
    private const val DARK_SKY_START = 0x0DFFFFFF

    private const val LIGHT_FROST_CENTER = 0x30FFFFFF
    private const val DARK_FROST_CENTER = 0x18FFFFFF

    private const val LIGHT_BORDER_START = 0x8CFFFFFF.toInt()
    private const val LIGHT_BORDER_END = 0x24FFFFFF
    private const val DARK_BORDER_START = 0x3DFFFFFF
    private const val DARK_BORDER_END = 0x12FFFFFF

    private const val LIGHT_TOP_RIM = 0x73FFFFFF
    private const val DARK_TOP_RIM = 0x2EFFFFFF

    private const val LIGHT_OUTER_HAIRLINE = 0x16181816

    private const val NOISE_TILE_SIZE = 64
    private const val NOISE_SEED = 0x52454E4149L

    private data class CacheKey(
        val sizeType: SizeType,
        val isDark: Boolean,
        val fluidHueIndex: Int,
        val widthPx: Int,
        val heightPx: Int,
    )

    private val bitmapCache = object : LruCache<CacheKey, Bitmap>(12) {}

    @Volatile
    private var noiseShaderCached: BitmapShader? = null
    private val noiseLock = Any()

    fun hueIndexForCourse(name: String, colorValue: Int?): Int {
        if (colorValue != null) {
            val matchedIndex = TodayScheduleWidgetHelper.COURSE_PALETTE.indexOfFirst {
                it.stripe == colorValue || it.darkStripe == colorValue
            }
            if (matchedIndex >= 0) {
                return matchedIndex % SUBJECT_PALETTE.size
            }
        }
        return TodayScheduleWidgetHelper.courseColorIndex(name) % SUBJECT_PALETTE.size
    }

    fun accentBarColor(hueIndex: Int, isDark: Boolean): Int {
        val entry = SUBJECT_PALETTE[hueIndex.coerceIn(0, SUBJECT_PALETTE.lastIndex)]
        return if (isDark) entry.barDark else entry.barLight
    }

    fun render(
        density: Float,
        sizeType: SizeType,
        isDark: Boolean,
        fluidHueIndex: Int,
    ): Bitmap {
        val renderScale = min(density.coerceAtLeast(1.0f), 2.0f)
        val widthPx = (sizeType.nominalWidthDp * renderScale)
            .roundToInt()
            .coerceIn(160, sizeType.maxWidthPx)
        val heightPx = (sizeType.nominalHeightDp * renderScale)
            .roundToInt()
            .coerceIn(64, sizeType.maxHeightPx)
        val normalizedHue = fluidHueIndex.coerceIn(0, SUBJECT_PALETTE.lastIndex)

        val key = CacheKey(
            sizeType = sizeType,
            isDark = isDark,
            fluidHueIndex = normalizedHue,
            widthPx = widthPx,
            heightPx = heightPx,
        )
        synchronized(bitmapCache) {
            val cached = bitmapCache.get(key)
            if (cached != null && !cached.isRecycled) {
                return cached
            }
        }

        val bitmap = drawGlassBitmap(
            widthPx = widthPx,
            heightPx = heightPx,
            renderScale = renderScale,
            cornerRadiusPx = sizeType.cornerRadiusDp * renderScale,
            isDark = isDark,
            palette = SUBJECT_PALETTE[normalizedHue],
        )

        synchronized(bitmapCache) {
            bitmapCache.put(key, bitmap)
        }
        return bitmap
    }

    private fun drawGlassBitmap(
        widthPx: Int,
        heightPx: Int,
        renderScale: Float,
        cornerRadiusPx: Float,
        isDark: Boolean,
        palette: SubjectGlassPalette,
    ): Bitmap {
        val bitmap = Bitmap.createBitmap(widthPx, heightPx, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        val w = widthPx.toFloat()
        val h = heightPx.toFloat()
        val fullRect = RectF(0f, 0f, w, h)

        val clipPath = Path().apply {
            addRoundRect(fullRect, cornerRadiusPx, cornerRadiusPx, Path.Direction.CW)
        }

        val fillPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.FILL
            isDither = true
        }

        canvas.save()
        canvas.clipPath(clipPath)

        // L1: Asymmetric left-solid right-translucent base + top sky diffuse (0% -> 42%)
        val leftBase = if (isDark) DARK_LEFT_BASE else LIGHT_LEFT_BASE
        val rightBase = if (isDark) DARK_RIGHT_BASE else LIGHT_RIGHT_BASE
        fillPaint.shader = LinearGradient(
            0f,
            0f,
            w,
            0f,
            intArrayOf(leftBase, leftBase, rightBase),
            floatArrayOf(0.0f, 0.52f, 1.0f),
            Shader.TileMode.CLAMP,
        )
        canvas.drawRect(fullRect, fillPaint)

        val topSkyStart = if (isDark) DARK_SKY_START else LIGHT_SKY_START
        fillPaint.shader = LinearGradient(
            0f,
            0f,
            0f,
            h * 0.42f,
            intArrayOf(topSkyStart, 0x00FFFFFF),
            floatArrayOf(0.0f, 1.0f),
            Shader.TileMode.CLAMP,
        )
        canvas.drawRect(0f, 0f, w, h * 0.42f, fillPaint)

        // L2: Right-side diffuse watery fluid blobs (3 vertically stretched offset ellipses + frost spot)
        val colorA = if (isDark) palette.fluidDarkA else palette.fluidLightA
        val colorB = if (isDark) palette.fluidDarkB else palette.fluidLightB
        val colorC = if (isDark) palette.fluidDarkC else palette.fluidLightC

        drawFluidBlob(
            canvas = canvas,
            paint = fillPaint,
            cx = w * 0.76f,
            cy = h * 0.22f,
            radius = w * 0.48f,
            rgbColor = colorA,
            centerAlpha = if (isDark) 0.34f else 0.28f,
            scaleY = 1.35f,
        )
        drawFluidBlob(
            canvas = canvas,
            paint = fillPaint,
            cx = w * 0.86f,
            cy = h * 0.80f,
            radius = w * 0.42f,
            rgbColor = colorB,
            centerAlpha = if (isDark) 0.28f else 0.24f,
            scaleY = 1.35f,
        )
        drawFluidBlob(
            canvas = canvas,
            paint = fillPaint,
            cx = w * 0.64f,
            cy = h * 0.50f,
            radius = w * 0.30f,
            rgbColor = colorC,
            centerAlpha = if (isDark) 0.24f else 0.16f,
            scaleY = 1.35f,
        )

        // Light frost refraction highlight spot at (0.78W, 0.50H), radius 0.24W
        val frostCenter = if (isDark) DARK_FROST_CENTER else LIGHT_FROST_CENTER
        val frostRadius = (w * 0.24f).coerceAtLeast(1f)
        fillPaint.shader = RadialGradient(
            w * 0.78f,
            h * 0.50f,
            frostRadius,
            intArrayOf(frostCenter, 0x00FFFFFF),
            floatArrayOf(0.0f, 1.0f),
            Shader.TileMode.CLAMP,
        )
        canvas.drawCircle(w * 0.78f, h * 0.50f, frostRadius, fillPaint)

        // L3: Left reading shield (0 -> 0.58W, left base alpha 0.55 -> 0.00)
        val shieldRgb = if (isDark) DARK_LEFT_RGB else LIGHT_LEFT_RGB
        fillPaint.shader = LinearGradient(
            0f,
            0f,
            w * 0.58f,
            0f,
            intArrayOf(withAlpha(shieldRgb, 0.55f), withAlpha(shieldRgb, 0.0f)),
            floatArrayOf(0.0f, 1.0f),
            Shader.TileMode.CLAMP,
        )
        canvas.drawRect(0f, 0f, w * 0.58f, h, fillPaint)

        // L4: Frosted micro-noise (cached 64x64 fixed-seed BitmapShader REPEAT)
        val noisePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            shader = getOrCreateNoiseShader()
            alpha = ((if (isDark) 0.045f else 0.035f) * 255f).roundToInt().coerceIn(1, 255)
        }
        canvas.drawRect(fullRect, noisePaint)

        // L5: 45-degree glass specular border + top 1.2dp rim highlight arc + light outer 0.5dp hairline
        val strokePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE
        }

        // 5a: 45-degree diagonal glass rim (inset 0.5dp, stroke 1.0dp)
        val borderInset = 0.5f * renderScale
        val borderRect = RectF(
            borderInset,
            borderInset,
            w - borderInset,
            h - borderInset,
        )
        val borderRadius = (cornerRadiusPx - borderInset).coerceAtLeast(0f)
        strokePaint.strokeWidth = 1.0f * renderScale
        strokePaint.shader = LinearGradient(
            0f,
            0f,
            w,
            h,
            if (isDark) DARK_BORDER_START else LIGHT_BORDER_START,
            if (isDark) DARK_BORDER_END else LIGHT_BORDER_END,
            Shader.TileMode.CLAMP,
        )
        canvas.drawRoundRect(borderRect, borderRadius, borderRadius, strokePaint)

        // 5b: Top 1.2dp highlight arc (bright center, softly fading ends)
        val topArcPeak = if (isDark) DARK_TOP_RIM else LIGHT_TOP_RIM
        val topInset = 0.6f * renderScale
        val topRect = RectF(topInset, topInset, w - topInset, h - topInset)
        val topRadius = (cornerRadiusPx - topInset).coerceAtLeast(0f)
        canvas.save()
        canvas.clipRect(0f, 0f, w, cornerRadiusPx * 0.70f)
        strokePaint.strokeWidth = 1.2f * renderScale
        strokePaint.shader = LinearGradient(
            0f,
            0f,
            w,
            0f,
            intArrayOf(0x00FFFFFF, topArcPeak, topArcPeak, 0x00FFFFFF),
            floatArrayOf(0.05f, 0.30f, 0.70f, 0.95f),
            Shader.TileMode.CLAMP,
        )
        canvas.drawRoundRect(topRect, topRadius, topRadius, strokePaint)
        canvas.restore()

        // 5c: Light mode outermost 0.5dp hairline to prevent melting into white wallpaper
        if (!isDark) {
            val outerInset = 0.25f * renderScale
            val outerRect = RectF(outerInset, outerInset, w - outerInset, h - outerInset)
            val outerRadius = (cornerRadiusPx - outerInset).coerceAtLeast(0f)
            strokePaint.shader = null
            strokePaint.color = LIGHT_OUTER_HAIRLINE
            strokePaint.strokeWidth = 0.5f * renderScale
            canvas.drawRoundRect(outerRect, outerRadius, outerRadius, strokePaint)
        }

        canvas.restore()
        return bitmap
    }

    private fun drawFluidBlob(
        canvas: Canvas,
        paint: Paint,
        cx: Float,
        cy: Float,
        radius: Float,
        rgbColor: Int,
        centerAlpha: Float,
        scaleY: Float,
    ) {
        val safeRadius = radius.coerceAtLeast(1f)
        canvas.save()
        canvas.translate(cx, cy)
        canvas.scale(1.0f, scaleY)
        paint.shader = RadialGradient(
            0f,
            0f,
            safeRadius,
            intArrayOf(
                withAlpha(rgbColor, centerAlpha),
                withAlpha(rgbColor, centerAlpha * 0.48f),
                withAlpha(rgbColor, 0f),
            ),
            floatArrayOf(0.0f, 0.52f, 1.0f),
            Shader.TileMode.CLAMP,
        )
        canvas.drawCircle(0f, 0f, safeRadius, paint)
        canvas.restore()
    }

    private fun getOrCreateNoiseShader(): BitmapShader {
        noiseShaderCached?.let { return it }
        synchronized(noiseLock) {
            noiseShaderCached?.let { return it }
            val tile = Bitmap.createBitmap(
                NOISE_TILE_SIZE,
                NOISE_TILE_SIZE,
                Bitmap.Config.ARGB_8888,
            )
            val rng = Random(NOISE_SEED)
            val pixels = IntArray(NOISE_TILE_SIZE * NOISE_TILE_SIZE)
            for (i in pixels.indices) {
                val v = rng.nextInt(256)
                pixels[i] = Color.argb(255, v, v, v)
            }
            tile.setPixels(pixels, 0, NOISE_TILE_SIZE, 0, 0, NOISE_TILE_SIZE, NOISE_TILE_SIZE)
            val shader = BitmapShader(tile, Shader.TileMode.REPEAT, Shader.TileMode.REPEAT)
            noiseShaderCached = shader
            return shader
        }
    }

    private fun withAlpha(rgbOrArgb: Int, alphaFraction: Float): Int {
        val alpha = (alphaFraction.coerceIn(0f, 1f) * 255f).roundToInt()
        return (alpha shl 24) or (rgbOrArgb and 0x00FFFFFF)
    }
}

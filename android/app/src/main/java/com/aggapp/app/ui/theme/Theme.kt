package com.aggapp.app.ui.theme

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.dp
import com.schedule.rachelding.ui.theme.cds.CdsBrand
import com.schedule.rachelding.ui.theme.cds.CdsFill
import com.schedule.rachelding.ui.theme.cds.CdsOn
import com.schedule.rachelding.ui.theme.cds.CdsRadius
import com.schedule.rachelding.ui.theme.cds.CdsRole
import com.schedule.rachelding.ui.theme.cds.CdsSurface
import com.schedule.rachelding.ui.theme.cds.CdsText
import com.schedule.rachelding.ui.theme.themeDark

/**
 * 动态构建与当前深浅模式实时同步的暖纸 ColorScheme。
 *
 * 之前顶层 `private val CdsScheme = lightColorScheme(...)` 只在类加载时求值一次，
 * 导致深色模式下 MaterialTheme 的 onSurface / surface / surfaceVariant 永久冻结为浅色黑字白底。
 */
@Composable
private fun rememberCdsScheme(dark: Boolean) = if (dark) {
    darkColorScheme(
        primary = CdsBrand.fill,
        onPrimary = CdsBrand.onFill,
        primaryContainer = CdsBrand.soft,
        onPrimaryContainer = CdsBrand.onSoft,
        secondary = CdsFill.accent,
        onSecondary = CdsBrand.onFill,
        secondaryContainer = CdsBrand.soft,
        onSecondaryContainer = CdsBrand.onSoft,
        tertiary = CdsRole.warning,
        onTertiary = CdsOn.warning,
        tertiaryContainer = CdsRole.warningSoft,
        error = CdsRole.danger,
        onError = CdsOn.danger,
        errorContainer = CdsRole.dangerSoft,
        background = CdsSurface.s0,
        onBackground = CdsText.primary,
        surface = CdsSurface.s2,
        onSurface = CdsText.primary,
        surfaceVariant = CdsSurface.groove,
        onSurfaceVariant = CdsText.secondary,
        outline = CdsText.muted,
        outlineVariant = Color(0x1AFFFFFF),
        surfaceContainerLowest = CdsSurface.s0,
        surfaceContainerLow = CdsSurface.groove,
        surfaceContainer = CdsSurface.s1,
        surfaceContainerHigh = CdsSurface.s2,
        surfaceContainerHighest = CdsSurface.s3,
        surfaceDim = CdsSurface.s0,
        surfaceBright = CdsSurface.s3,
        inverseSurface = CdsText.primary,
        inverseOnSurface = CdsSurface.s0,
    )
} else {
    lightColorScheme(
        primary = CdsBrand.fill,
        onPrimary = CdsBrand.onFill,
        primaryContainer = CdsBrand.soft,
        onPrimaryContainer = CdsBrand.onSoft,
        secondary = CdsFill.accent,
        onSecondary = CdsBrand.onFill,
        secondaryContainer = CdsBrand.soft,
        onSecondaryContainer = CdsBrand.onSoft,
        tertiary = CdsRole.warning,
        onTertiary = CdsOn.warning,
        tertiaryContainer = CdsRole.warningSoft,
        error = CdsRole.danger,
        onError = CdsOn.danger,
        errorContainer = CdsRole.dangerSoft,
        background = CdsSurface.s0,
        onBackground = CdsText.primary,
        surface = CdsSurface.s2,
        onSurface = CdsText.primary,
        surfaceVariant = CdsSurface.groove,
        onSurfaceVariant = CdsText.secondary,
        outline = CdsText.muted,
        outlineVariant = Color(0xFFE6E2D8),
        surfaceContainerLowest = CdsSurface.s0,
        surfaceContainerLow = CdsSurface.softBg,
        surfaceContainer = CdsSurface.s1,
        surfaceContainerHigh = CdsSurface.s2,
        surfaceContainerHighest = CdsSurface.s3,
        surfaceDim = CdsSurface.groove,
        surfaceBright = CdsSurface.s2,
        inverseSurface = CdsText.primary,
        inverseOnSurface = CdsSurface.s0,
    )
}

/** 重构后圆角体系：大卡 24dp，中卡 16dp，胶囊 full */
val CardShapeLarge = RoundedCornerShape(24.dp)
val CardShapeMedium = RoundedCornerShape(16.dp)

@Composable
fun AggTheme(
    darkTheme: Boolean = isSystemInDarkTheme(),
    content: @Composable () -> Unit,
) {
    if (themeDark != darkTheme) {
        themeDark = darkTheme
    }
    MaterialTheme(
        colorScheme = rememberCdsScheme(darkTheme),
        shapes = MaterialTheme.shapes.copy(
            large = RoundedCornerShape(CdsRadius.xl),
            medium = RoundedCornerShape(CdsRadius.md),
        ),
    ) {
        CompositionLocalProvider(LocalContentColor provides CdsText.primary) {
            content()
        }
    }
}

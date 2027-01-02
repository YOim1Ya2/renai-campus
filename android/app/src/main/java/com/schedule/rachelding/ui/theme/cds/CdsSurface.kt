package com.schedule.rachelding.ui.theme.cds

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.schedule.rachelding.ui.theme.IsDark

/** Surface 层级 */
enum class CdsElevation { S0, S1, S2, S3 }

/**
 * CDS 暖纸表面容器。
 *
 * 浅色：纯实面 + 0.5dp #E0DDD4 细边；S0/S1/S2 无阴影，仅 S3 浮起面按需保留投影；
 * 深色：#1F1F1D 暖炭面，去掉厚重阴影，统一使用 0.8dp 0x1AFFFFFF 微光细边。
 */
@Composable
fun CdsSurface(
    modifier: Modifier = Modifier,
    elevation: CdsElevation = CdsElevation.S2,
    radius: Dp = CdsRadius.panel,
    shadow: Boolean = false,
    hairline: Boolean = true,
    contentPadding: PaddingValues = PaddingValues(0.dp),
    content: @Composable BoxScope.() -> Unit,
) {
    val bg = when (elevation) {
        CdsElevation.S0 -> CdsSurface.s0
        CdsElevation.S1 -> CdsSurface.s1
        CdsElevation.S2 -> CdsSurface.s2
        CdsElevation.S3 -> CdsSurface.s3
    }
    val shape = RoundedCornerShape(radius)
    val shadowModifier = if (shadow && !IsDark && elevation == CdsElevation.S3) {
        CdsShadow.md(shape)
    } else {
        Modifier
    }
    var m = modifier.then(shadowModifier).clip(shape).background(bg)
    if (hairline) {
        val borderWidth = if (IsDark) 0.8.dp else 0.5.dp
        m = m.border(borderWidth, CdsBorder.hairline, shape)
    }
    Box(m.padding(contentPadding), content = content)
}

package com.schedule.rachelding.ui.theme.cds

import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.schedule.rachelding.ui.theme.IsDark

/** CDS 暖纸骨架屏 */
@Composable
fun CdsSkeleton(
    height: Dp,
    modifier: Modifier = Modifier,
    width: Dp? = null,
    radius: Dp = CdsRadius.lg,
) {
    val transition = rememberInfiniteTransition(label = "cds-skeleton")
    val phase by transition.animateFloat(
        initialValue = -1f,
        targetValue = 2f,
        animationSpec = infiniteRepeatable(
            animation = tween(1600, easing = LinearEasing),
        ),
        label = "cds-skeleton-phase",
    )
    val p = if (CdsReduceMotion.enabled) 0.5f else phase

    val base = if (IsDark) Color(0xFF242320) else Color(0xFFECEAE3)
    val shine = if (IsDark) {
        Color(0xFFF2F0EB).copy(alpha = 0.08f)
    } else {
        Color(0xFFFCFBF8).copy(alpha = 0.85f)
    }
    val brush = Brush.linearGradient(
        colors = listOf(base, shine, base),
        start = Offset(p * 600f - 300f, 0f),
        end = Offset(p * 600f + 60f, 200f),
    )
    Box(
        modifier
            .then(if (width != null) Modifier.width(width) else Modifier)
            .height(height)
            .clip(RoundedCornerShape(radius))
            .background(brush),
    )
}

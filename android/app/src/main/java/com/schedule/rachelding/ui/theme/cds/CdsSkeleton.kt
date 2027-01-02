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

/** CDS 暖纸柔光骨架屏（浅 #ECE9E1 → #F7F5EE / 深 #242320 → #302F2B，1300ms 克制周期） */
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
            animation = tween(1300, easing = LinearEasing),
        ),
        label = "cds-skeleton-phase",
    )

    val dark = IsDark
    val base = if (dark) Color(0xFF242320) else Color(0xFFECE9E1)
    val highlight = if (dark) Color(0xFF302F2B) else Color(0xFFF7F5EE)
    val bgModifier = if (CdsReduceMotion.enabled) {
        Modifier.background(base)
    } else {
        val brush = Brush.linearGradient(
            colors = listOf(base, highlight, base),
            start = Offset(phase * 520f - 260f, 0f),
            end = Offset(phase * 520f + 60f, 160f),
        )
        Modifier.background(brush)
    }
    Box(
        modifier
            .then(if (width != null) Modifier.width(width) else Modifier)
            .height(height)
            .clip(RoundedCornerShape(radius))
            .then(bgModifier),
    )
}

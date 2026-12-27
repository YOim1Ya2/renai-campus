package com.schedule.rachelding.ui.theme.cds

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.sizeIn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.schedule.rachelding.ui.theme.IsDark
import com.schedule.rachelding.ui.theme.StylePreference

/** 触控目标下限（WCAG 2.5.8 ≥ 48dp） */
fun Modifier.cdsTouchTarget(): Modifier = this.sizeIn(
    minWidth = CdsLayout.touchMin,
    minHeight = CdsLayout.touchMin,
)

/**
 * 标准卡片容器（暖纸白 × 深暖炭双态）。
 *
 * 浅色：#FCFBF8 卡片面 + 柔和阴影 + 0.5dp #E6E2D8 细边；
 * 深色：#1F1F1D 暖炭面 + 去阴影 + 0.8dp 0x1AFFFFFF 微光细边；
 * 同时向下提供 LocalContentColor = CdsText.primary，彻底杜绝深色默认黑字。
 */
@Composable
fun CdsCard(
    modifier: Modifier = Modifier,
    onClick: (() -> Unit)? = null,
    padding: Dp = CdsLayout.cardPadding,
    radius: Dp = CdsRadius.xxl,
    elevation: CdsElevation = CdsElevation.S2,
    backgroundColor: Color? = null,
    borderColor: Color? = null,
    borderWidth: Dp? = null,
    content: @Composable ColumnScope.() -> Unit,
) {
    val shape = RoundedCornerShape(radius)
    val interaction = remember { MutableInteractionSource() }
    val pressed by interaction.collectIsPressedAsState()
    val scale by animateFloatAsState(
        targetValue = if (pressed && onClick != null) 0.985f else 1f,
        animationSpec = CdsMotion.fast(),
        label = "cds-card-scale",
    )
    val bg = backgroundColor ?: when (elevation) {
        CdsElevation.S0 -> CdsSurface.s0
        CdsElevation.S1 -> CdsSurface.s1
        CdsElevation.S2 -> CdsSurface.s2
        CdsElevation.S3 -> CdsSurface.s3
    }
    val shadowModifier = if (IsDark) {
        Modifier
    } else if (elevation == CdsElevation.S3) {
        CdsShadow.md(shape)
    } else {
        CdsShadow.sm(shape)
    }
    val resolvedBorderWidth = borderWidth ?: if (IsDark) 0.8.dp else 0.6.dp
    val resolvedBorderColor = borderColor ?: if (IsDark) Color(0x1AFFFFFF) else Color(0xFFE8E4DA)

    CompositionLocalProvider(LocalContentColor provides CdsText.primary) {
        Column(
            modifier
                .graphicsLayer {
                    scaleX = scale
                    scaleY = scale
                }
                .then(shadowModifier)
                .clip(shape)
                .background(bg)
                .border(resolvedBorderWidth, resolvedBorderColor, shape)
                .then(
                    if (onClick != null) {
                        Modifier.clickable(
                            interactionSource = interaction,
                            indication = null,
                            role = Role.Button,
                            onClick = onClick,
                        )
                    } else {
                        Modifier
                    },
                )
                .padding(padding),
            content = content,
        )
    }
}

/** 区块标题行 */
@Composable
fun CdsSectionHeader(
    title: String,
    modifier: Modifier = Modifier,
    action: (@Composable () -> Unit)? = null,
) {
    Row(
        modifier.fillMaxWidth(),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(
            title,
            fontSize = CdsType.titleLg,
            fontWeight = FontWeight.SemiBold,
            color = CdsText.primary,
            modifier = Modifier.weight(1f),
        )
        action?.invoke()
    }
}

/** 标签语气 */
enum class CdsTagTone { Neutral, Brand, Danger, Success, Warning, Info }

/** 纯展示小标签（不可点） */
@Composable
fun CdsTag(
    text: String,
    modifier: Modifier = Modifier,
    tone: CdsTagTone = CdsTagTone.Neutral,
) {
    val bg: Color
    val fg: Color
    when (tone) {
        CdsTagTone.Neutral -> { bg = CdsSurface.softBg; fg = CdsText.secondary }
        CdsTagTone.Brand -> { bg = CdsBrand.soft; fg = CdsBrand.onSoft }
        CdsTagTone.Danger -> { bg = CdsRole.dangerSoft; fg = CdsRole.danger }
        CdsTagTone.Success -> { bg = CdsRole.successSoft; fg = CdsRole.success }
        CdsTagTone.Warning -> { bg = CdsRole.warningSoft; fg = CdsRole.warning }
        CdsTagTone.Info -> { bg = CdsRole.infoSoft; fg = CdsRole.info }
    }
    Box(
        modifier
            .heightIn(min = CdsLayout.tagHeight)
            .clip(RoundedCornerShape(CdsRadius.pill))
            .background(bg)
            .padding(horizontal = CdsSpace.sm),
        contentAlignment = Alignment.Center,
    ) {
        Text(text, fontSize = CdsType.caption, color = fg, maxLines = 1)
    }
}

/** 可点胶囊 */
@Composable
fun CdsChip(
    text: String,
    selected: Boolean,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
) {
    val interaction = remember { MutableInteractionSource() }
    val pressed by interaction.collectIsPressedAsState()
    val scale by animateFloatAsState(
        targetValue = if (pressed && enabled) 0.97f else 1f,
        animationSpec = CdsMotion.fast(),
        label = "cds-chip-scale",
    )
    Box(
        modifier
            .cdsTouchTarget()
            .clickable(
                interactionSource = interaction,
                indication = null,
                enabled = enabled,
                role = Role.Button,
                onClick = onClick,
            ),
        contentAlignment = Alignment.Center,
    ) {
        Box(
            Modifier
                .graphicsLayer {
                    scaleX = scale
                    scaleY = scale
                }
                .heightIn(min = CdsSize.btnMd)
                .clip(RoundedCornerShape(CdsRadius.pill))
                .background(if (selected) CdsBrand.fill else CdsSurface.softBg)
                .padding(horizontal = CdsSpace.md),
            contentAlignment = Alignment.Center,
        ) {
            Text(
                text,
                fontSize = CdsType.label,
                color = when {
                    !enabled -> CdsText.disabled
                    selected -> CdsBrand.onFill
                    else -> CdsText.primary
                },
                maxLines = 1,
            )
        }
    }
}

/** 质感强化：卡片顶缘一条高光 */
fun Modifier.cdsTopHighlight(): Modifier = this.drawWithContent {
    drawContent()
    if (StylePreference.texture) {
        val y = 0.5.dp.toPx()
        drawLine(
            color = if (IsDark) Color(0x14FFFFFF) else Color.White,
            start = Offset(0f, y),
            end = Offset(size.width, y),
            strokeWidth = 1.dp.toPx(),
        )
    }
}

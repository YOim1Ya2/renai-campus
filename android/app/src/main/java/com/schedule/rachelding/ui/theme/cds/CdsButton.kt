package com.schedule.rachelding.ui.theme.cds

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.scale
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.schedule.rachelding.ui.theme.IsDark

/** 按钮四级尺寸 */
enum class CdsButtonSize(val minHeight: Dp, val hPad: Dp, val fontSize: Int) {
    XS(26.dp, 8.dp, 11),
    SM(30.dp, 10.dp, 12),
    MD(34.dp, 12.dp, 13),
    LG(40.dp, 16.dp, 14),
}

/** 按钮五种变体 */
enum class CdsButtonVariant { Primary, Secondary, Ghost, Outline, Danger }

/**
 * CDS 暖纸标准按钮（浅色墨黑 #1B1A18 + 暖白字 / 深色柔暖白 #F2F0EB + 墨黑字）。
 */
@Composable
fun CdsButton(
    text: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    size: CdsButtonSize = CdsButtonSize.MD,
    variant: CdsButtonVariant = CdsButtonVariant.Primary,
    enabled: Boolean = true,
    loading: Boolean = false,
    icon: ImageVector? = null,
) {
    val interaction = remember { MutableInteractionSource() }
    val pressed by interaction.collectIsPressedAsState()
    val scale by animateFloatAsState(
        targetValue = if (pressed && enabled) 0.98f else 1f,
        animationSpec = CdsMotion.fast(),
        label = "cds-btn-scale",
    )

    val disabledBg = if (IsDark) Color(0xFF242320) else Color(0xFFECEAE3)
    val (bg, fg, bd) = when (variant) {
        CdsButtonVariant.Primary -> Triple(CdsBrand.fill, CdsBrand.onFill, Color.Transparent)
        CdsButtonVariant.Secondary -> Triple(
            CdsSurface.softBg,
            CdsText.primary,
            if (IsDark) Color(0x1AFFFFFF) else Color(0xFFE6E2D8),
        )
        CdsButtonVariant.Ghost -> Triple(Color.Transparent, CdsText.secondary, Color.Transparent)
        CdsButtonVariant.Outline -> Triple(Color.Transparent, CdsText.primary, CdsBorder.strong)
        CdsButtonVariant.Danger -> Triple(CdsFill.danger, CdsOn.danger, Color.Transparent)
    }
    val radius = if (size == CdsButtonSize.XS) CdsRadius.md else CdsRadius.lg

    Box(
        modifier
            .scale(if (CdsReduceMotion.enabled) scale else 1f)
            .defaultMinSize(minHeight = size.minHeight)
            .clip(RoundedCornerShape(radius))
            .background(if (enabled) bg else disabledBg)
            .then(
                if (bd != Color.Transparent) {
                    Modifier.border(if (IsDark) 0.8.dp else 0.6.dp, bd, RoundedCornerShape(radius))
                } else {
                    Modifier
                },
            )
            .androidxClickable(interaction, enabled && !loading, onClick),
        contentAlignment = Alignment.Center,
    ) {
        Row(
            Modifier.padding(horizontal = size.hPad, vertical = 6.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            if (loading) {
                CircularProgressIndicator(
                    color = fg,
                    strokeWidth = 1.6.dp,
                    modifier = Modifier.size(size.minHeight * 0.45f),
                )
            } else {
                if (icon != null) {
                    Icon(
                        icon,
                        null,
                        tint = if (enabled) fg else CdsText.disabled,
                        modifier = Modifier.size(CdsSize.iconSm),
                    )
                    Spacer(Modifier.size(6.dp))
                }
                Text(
                    text,
                    fontSize = size.fontSize.sp,
                    fontWeight = FontWeight.Medium,
                    color = if (enabled) fg else CdsText.disabled,
                )
            }
        }
    }
}

private fun Modifier.androidxClickable(
    interaction: MutableInteractionSource,
    enabled: Boolean,
    onClick: () -> Unit,
): Modifier = this.then(
    Modifier.clickable(
        interactionSource = interaction,
        indication = null,
        enabled = enabled,
        onClick = onClick,
    ),
)

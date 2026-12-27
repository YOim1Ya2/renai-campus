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
    XS(28.dp, 10.dp, 11),
    SM(32.dp, 12.dp, 12),
    MD(40.dp, 14.dp, 13),
    LG(46.dp, 16.dp, 14),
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

    val dark = IsDark
    val disabledBg = if (variant == CdsButtonVariant.Ghost) {
        Color.Transparent
    } else if (dark) {
        Color(0xFF262522)
    } else {
        Color(0xFFECEAE3)
    }
    val disabledFg = if (dark) Color(0xFF6E6A63) else Color(0xFF9E9A92)
    val secondaryBg = if (dark) Color(0xFF262522) else Color(0xFFF7F5EF)
    val secondaryBorder = if (dark) Color(0x1FFFFFFF) else Color(0xFFDED9CE)
    val (bg, fg, bd) = when (variant) {
        CdsButtonVariant.Primary -> Triple(CdsBrand.fill, CdsBrand.onFill, Color.Transparent)
        CdsButtonVariant.Secondary -> Triple(secondaryBg, CdsText.primary, secondaryBorder)
        CdsButtonVariant.Ghost -> Triple(Color.Transparent, CdsText.secondary, Color.Transparent)
        CdsButtonVariant.Outline -> Triple(secondaryBg, CdsText.primary, secondaryBorder)
        CdsButtonVariant.Danger -> Triple(CdsFill.danger, CdsOn.danger, Color.Transparent)
    }
    val radius = when (size) {
        CdsButtonSize.XS -> 10.dp
        CdsButtonSize.SM -> 12.dp
        CdsButtonSize.MD -> 13.dp
        CdsButtonSize.LG -> 14.dp
    }
    val shape = RoundedCornerShape(radius)

    Box(
        modifier
            .scale(if (CdsReduceMotion.enabled) 1f else scale)
            .defaultMinSize(minHeight = size.minHeight)
            .clip(shape)
            .background(if (enabled) bg else disabledBg)
            .then(
                if (enabled && bd != Color.Transparent) {
                    Modifier.border(0.8.dp, bd, shape)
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
                    modifier = Modifier.size(size.minHeight * 0.42f),
                )
            } else {
                if (icon != null) {
                    Icon(
                        icon,
                        null,
                        tint = if (enabled) fg else disabledFg,
                        modifier = Modifier.size(CdsSize.iconSm),
                    )
                    Spacer(Modifier.size(6.dp))
                }
                Text(
                    text,
                    fontSize = size.fontSize.sp,
                    fontWeight = FontWeight.Medium,
                    color = if (enabled) fg else disabledFg,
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

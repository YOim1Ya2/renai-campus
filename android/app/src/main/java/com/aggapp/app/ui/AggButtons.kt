package com.aggapp.app.ui

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.ButtonColors
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.LocalTextStyle
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.schedule.rachelding.ui.theme.IsDark
import com.schedule.rachelding.ui.theme.cds.CdsBrand
import com.schedule.rachelding.ui.theme.cds.CdsFill
import com.schedule.rachelding.ui.theme.cds.CdsMotion
import com.schedule.rachelding.ui.theme.cds.CdsReduceMotion
import com.schedule.rachelding.ui.theme.cds.CdsText

/** 全宽按钮默认圆角 15dp，同行配对输入框按钮传 RoundedCornerShape(14.dp) + height(46.dp)。 */
private val AggFullButtonShape = RoundedCornerShape(15.dp)

/**
 * 快递模块主按钮（默认高度 48dp / 圆角 15dp；浅色墨黑 #1B1A18 / 深色柔暖白 #F2F0EB；禁用态统一暖灰层次）。
 */
@Composable
fun Button(
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    shape: Shape = AggFullButtonShape,
    colors: ButtonColors = ButtonDefaults.buttonColors(),
    elevation: androidx.compose.material3.ButtonElevation? = null,
    border: BorderStroke? = null,
    contentPadding: PaddingValues = PaddingValues(horizontal = 16.dp),
    interactionSource: MutableInteractionSource? = null,
    content: @Composable RowScope.() -> Unit,
) {
    val dark = IsDark
    val interaction = interactionSource ?: remember { MutableInteractionSource() }
    val pressed by interaction.collectIsPressedAsState()
    val scale by animateFloatAsState(
        targetValue = if (pressed && enabled) 0.98f else 1f,
        animationSpec = CdsMotion.fast(),
        label = "aggBtnPress",
    )
    val disabledBg = if (dark) Color(0xFF262522) else Color(0xFFECEAE3)
    val disabledFg = if (dark) Color(0xFF6E6A63) else Color(0xFF9E9A92)
    val activeBg = if (pressed && enabled) CdsFill.brandHover else CdsBrand.fill
    Box(
        modifier
            .graphicsLayer {
                val s = if (CdsReduceMotion.enabled) 1f else scale
                scaleX = s
                scaleY = s
            }
            .heightIn(min = 48.dp)
            .clip(shape)
            .background(if (enabled) activeBg else disabledBg)
            .clickable(
                enabled = enabled,
                interactionSource = interaction,
                indication = null,
                onClick = onClick,
            )
            .padding(contentPadding),
        contentAlignment = Alignment.Center,
    ) {
        CompositionLocalProvider(
            LocalContentColor provides if (enabled) CdsBrand.onFill else disabledFg,
            LocalTextStyle provides LocalTextStyle.current.copy(
                fontSize = 14.sp,
                fontWeight = FontWeight.Medium,
            ),
        ) {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.Center,
            ) { content() }
        }
    }
}

/**
 * 快递模块次级描边按钮（浅 #F7F5EF 微底 + 0.8dp #DED9CE 暖边 / 深 #262522 微底 + 0.8dp 0x1FFFFFFF 边）。
 */
@Composable
fun OutlinedButton(
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    shape: Shape = AggFullButtonShape,
    colors: ButtonColors = ButtonDefaults.outlinedButtonColors(),
    elevation: androidx.compose.material3.ButtonElevation? = null,
    border: BorderStroke? = null,
    contentPadding: PaddingValues = PaddingValues(horizontal = 16.dp),
    interactionSource: MutableInteractionSource? = null,
    content: @Composable RowScope.() -> Unit,
) {
    val dark = IsDark
    val interaction = interactionSource ?: remember { MutableInteractionSource() }
    val pressed by interaction.collectIsPressedAsState()
    val scale by animateFloatAsState(
        targetValue = if (pressed && enabled) 0.98f else 1f,
        animationSpec = CdsMotion.fast(),
        label = "aggOutlinePress",
    )
    val activeBg = when {
        pressed && enabled -> if (dark) Color(0xFF302F2B) else Color(0xFFEDE9DF)
        else -> if (dark) Color(0xFF262522) else Color(0xFFF7F5EF)
    }
    val disabledBg = if (dark) Color(0xFF262522) else Color(0xFFECEAE3)
    val disabledFg = if (dark) Color(0xFF6E6A63) else Color(0xFF9E9A92)
    val strokeColor = if (dark) Color(0x1FFFFFFF) else Color(0xFFDED9CE)
    Box(
        modifier
            .graphicsLayer {
                val s = if (CdsReduceMotion.enabled) 1f else scale
                scaleX = s
                scaleY = s
            }
            .heightIn(min = 48.dp)
            .clip(shape)
            .background(if (enabled) activeBg else disabledBg)
            .then(
                if (enabled) {
                    Modifier.border(width = 0.8.dp, color = strokeColor, shape = shape)
                } else {
                    Modifier
                },
            )
            .clickable(
                enabled = enabled,
                interactionSource = interaction,
                indication = null,
                onClick = onClick,
            )
            .padding(contentPadding),
        contentAlignment = Alignment.Center,
    ) {
        CompositionLocalProvider(
            LocalContentColor provides if (enabled) CdsText.primary else disabledFg,
            LocalTextStyle provides LocalTextStyle.current.copy(
                fontSize = 14.sp,
                fontWeight = FontWeight.Medium,
            ),
        ) {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.Center,
            ) { content() }
        }
    }
}

@Composable
fun TextButton(
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    shape: Shape = RoundedCornerShape(10.dp),
    colors: ButtonColors = ButtonDefaults.textButtonColors(),
    elevation: androidx.compose.material3.ButtonElevation? = null,
    border: BorderStroke? = null,
    contentPadding: PaddingValues = PaddingValues(horizontal = 12.dp, vertical = 8.dp),
    interactionSource: MutableInteractionSource? = null,
    content: @Composable RowScope.() -> Unit,
) {
    val dark = IsDark
    val interaction = interactionSource ?: remember { MutableInteractionSource() }
    val disabledFg = if (dark) Color(0xFF6E6A63) else Color(0xFF9E9A92)
    Box(
        modifier
            .clip(shape)
            .clickable(
                enabled = enabled,
                interactionSource = interaction,
                indication = null,
                onClick = onClick,
            )
            .padding(contentPadding),
        contentAlignment = Alignment.Center,
    ) {
        CompositionLocalProvider(
            LocalContentColor provides if (enabled) CdsText.secondary else disabledFg,
            LocalTextStyle provides LocalTextStyle.current.copy(fontSize = 13.sp),
        ) {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.Center,
            ) { content() }
        }
    }
}

val buttonTextOnBrand: Color get() = CdsFill.onBrand

val buttonTextSecondary: Color get() = CdsText.secondary

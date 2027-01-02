package com.schedule.rachelding.ui.theme.cds

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.schedule.rachelding.ui.theme.IsDark
import com.schedule.rachelding.ui.theme.StylePreference

/**
 * 空态组件（暖灰中性底圈，去除冷蓝灰偏色）。
 *
 * 浅色底圈 #ECEAE3 / 深色底圈 #242320，融入暖纸/深暖炭画布。
 */
@Composable
fun CdsEmptyState(
    title: String,
    modifier: Modifier = Modifier,
    subtitle: String? = null,
    accent: Color = CdsText.muted,
    action: (@Composable () -> Unit)? = null,
) {
    if (!StylePreference.lively && !StylePreference.minimal) {
        Column(
            modifier.fillMaxWidth().padding(vertical = CdsSpace.xl),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Text(title, fontSize = CdsType.body, color = CdsText.secondary, textAlign = TextAlign.Center)
            if (subtitle != null) {
                Spacer(Modifier.height(CdsSpace.xs))
                Text(subtitle, fontSize = CdsType.bodySm, color = CdsText.muted, textAlign = TextAlign.Center)
            }
            if (action != null) {
                Spacer(Modifier.height(CdsSpace.lg))
                action()
            }
        }
        return
    }

    val dark = IsDark
    val outerCircle = if (dark) Color(0xFF242320) else Color(0xFFECEAE3)
    val innerCircle = if (dark) Color(0xFF2C2B27) else Color(0xFFE3E0D6)
    val cardFill = CdsSurface.s2
    val cardStroke = CdsBorder.hairline
    val barPrimary = if (dark) Color(0xFF78746D) else Color(0xFF96928A)
    val barSecondary = if (dark) Color(0xFF4A4843) else Color(0xFFC8C3B8)

    Column(
        modifier.fillMaxWidth().padding(vertical = CdsSpace.xl),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Canvas(Modifier.size(112.dp)) {
            val w = size.width
            val h = size.height
            if (StylePreference.minimal) {
                drawCircle(
                    color = barPrimary.copy(alpha = 0.55f),
                    radius = w * 0.34f,
                    center = Offset(w / 2f, h / 2f),
                    style = Stroke(width = 2.dp.toPx()),
                )
                drawCircle(barPrimary, radius = w * 0.06f, center = Offset(w / 2f, h / 2f))
                return@Canvas
            }
            // 暖灰中性圆底（浅 #ECEAE3 / 深 #242320）
            drawCircle(outerCircle, radius = w * 0.44f, center = Offset(w / 2f, h / 2f))
            drawCircle(innerCircle, radius = w * 0.29f, center = Offset(w / 2f, h / 2f))
            drawRoundRect(
                color = cardFill,
                topLeft = Offset(w * 0.26f, h * 0.34f),
                size = Size(w * 0.48f, h * 0.32f),
                cornerRadius = CornerRadius(w * 0.06f, w * 0.06f),
            )
            drawRoundRect(
                color = cardStroke,
                topLeft = Offset(w * 0.26f, h * 0.34f),
                size = Size(w * 0.48f, h * 0.32f),
                cornerRadius = CornerRadius(w * 0.06f, w * 0.06f),
                style = Stroke(width = 1.dp.toPx()),
            )
            drawRoundRect(
                color = barPrimary.copy(alpha = 0.7f),
                topLeft = Offset(w * 0.32f, h * 0.43f),
                size = Size(w * 0.24f, h * 0.048f),
                cornerRadius = CornerRadius(w * 0.024f, w * 0.024f),
            )
            drawRoundRect(
                color = barSecondary,
                topLeft = Offset(w * 0.32f, h * 0.525f),
                size = Size(w * 0.34f, h * 0.048f),
                cornerRadius = CornerRadius(w * 0.024f, w * 0.024f),
            )
            drawCircle(barSecondary, radius = w * 0.032f, center = Offset(w * 0.30f, h * 0.29f))
            drawCircle(barPrimary.copy(alpha = 0.55f), radius = w * 0.026f, center = Offset(w * 0.71f, h * 0.29f))
            drawCircle(barSecondary, radius = w * 0.024f, center = Offset(w * 0.75f, h * 0.67f))
        }
        Spacer(Modifier.height(CdsSpace.md))
        Text(
            title,
            fontSize = CdsType.title,
            fontWeight = FontWeight.SemiBold,
            color = CdsText.primary,
            textAlign = TextAlign.Center,
        )
        if (subtitle != null) {
            Spacer(Modifier.height(CdsSpace.xs))
            Text(
                subtitle,
                fontSize = CdsType.bodySm,
                color = CdsText.secondary,
                textAlign = TextAlign.Center,
                modifier = Modifier.padding(horizontal = CdsSpace.xl),
            )
        }
        if (action != null) {
            Spacer(Modifier.height(CdsSpace.lg))
            action()
        }
    }
}

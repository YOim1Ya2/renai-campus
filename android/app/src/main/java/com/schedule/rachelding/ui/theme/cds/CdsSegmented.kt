package com.schedule.rachelding.ui.theme.cds

import androidx.compose.animation.core.animateDpAsState
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.schedule.rachelding.ui.theme.IsDark

/**
 * CDS 暖纸分段滑动选择器（双态统一规范）。
 *
 * 浅色：凹槽 #ECEAE3，选中浮起 #FCFBF8 + #1B1A18 字，未选中 #6E6B64。
 * 深色：凹槽 #171715（深于卡片与画布对比清晰），选中浮起 #2C2C2A + 0.8dp 0x1FFFFFFF 细边 + #F2F0EB 字，
 * 未选中 #8E8A82（彻底杜绝深色亮灰槽与纯白刺眼滑块）。
 */
@Composable
fun CdsSegmented(
    items: List<String>,
    selectedIndex: Int,
    onSelect: (Int) -> Unit,
    modifier: Modifier = Modifier,
) {
    if (items.isEmpty()) return
    val trackH = 38.dp
    val inset = 3.dp
    val dark = IsDark
    val trackBg = if (dark) Color(0xFF171715) else Color(0xFFECEAE3)
    val thumbBg = if (dark) Color(0xFF2C2C2A) else Color(0xFFFCFBF8)
    val activeText = if (dark) Color(0xFFF2F0EB) else Color(0xFF1B1A18)
    val inactiveText = if (dark) Color(0xFF8E8A82) else Color(0xFF6E6B64)
    val pillShape = RoundedCornerShape(CdsRadius.pill)

    BoxWithConstraints(
        modifier
            .fillMaxWidth()
            .height(trackH)
            .clip(pillShape)
            .background(trackBg)
            .then(
                if (dark) {
                    Modifier.border(0.6.dp, Color(0x14FFFFFF), pillShape)
                } else {
                    Modifier
                },
            ),
    ) {
        val n = items.size
        val safeSelected = selectedIndex.coerceIn(0, n - 1)
        val itemW = (maxWidth - inset * 2) / n
        val targetOffset = itemW * safeSelected
        val offset by animateDpAsState(
            targetValue = targetOffset,
            animationSpec = CdsMotion.indicator(),
            label = "cds-seg-indicator",
        )

        // 浮起滑块
        Box(
            Modifier
                .padding(inset)
                .offset(x = offset)
                .width(itemW)
                .height(trackH - inset * 2)
                .then(if (dark) Modifier else CdsShadow.sm(pillShape))
                .clip(pillShape)
                .background(thumbBg)
                .then(
                    if (dark) {
                        Modifier.border(0.8.dp, Color(0x1FFFFFFF), pillShape)
                    } else {
                        Modifier
                    },
                ),
        )

        // 文字层
        Row(
            Modifier
                .fillMaxWidth()
                .height(trackH)
                .padding(horizontal = inset),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            items.forEachIndexed { i, label ->
                val on = i == safeSelected
                Box(
                    Modifier
                        .width(itemW)
                        .height(trackH)
                        .clickable(
                            interactionSource = null,
                            indication = null,
                        ) { onSelect(i) },
                    contentAlignment = Alignment.Center,
                ) {
                    Text(
                        label,
                        fontSize = CdsType.bodySm,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        fontWeight = if (on) FontWeight.SemiBold else FontWeight.Normal,
                        color = if (on) activeText else inactiveText,
                    )
                }
            }
        }
    }
}

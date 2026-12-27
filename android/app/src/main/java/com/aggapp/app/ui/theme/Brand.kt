package com.aggapp.app.ui.theme

import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import com.schedule.rachelding.ui.theme.cds.CdsBrand
import com.schedule.rachelding.ui.theme.cds.CdsFill
import com.schedule.rachelding.ui.theme.cds.CdsRole

/**
 * 品牌令牌 —— 对齐暖纸白 × 深暖炭双态 CDS 体系。
 *
 * 保留既有成员名，主操作与强调色全部收敛到暖墨/柔暖白中性色；
 * 各平台品牌色（拼多多红 / 淘宝橙 / 京东红 / 顺丰蓝）仅保留用于小圆点与头像点缀。
 */
object Brand {
    /** 主操作色（浅墨黑 / 深柔暖白） */
    val Indigo: Color get() = CdsBrand.fill

    /** 次级强调（文字操作链中性色） */
    val Violet: Color get() = CdsFill.accent

    /** 提示 / 警示 */
    val Amber: Color get() = CdsRole.warning

    /** 深一档的文字色 */
    val IndigoDeep: Color get() = CdsBrand.ink

    /** 辅助文字色 */
    val Blue: Color get() = CdsFill.accent

    /** 选中高亮淡底 */
    val Cyan: Color get() = CdsBrand.soft

    /** 兼容旧渐变成员 */
    val Gradient: Brush get() = Brush.horizontalGradient(listOf(CdsBrand.fill, CdsFill.accent))
    val GradientVertical: Brush get() = Brush.verticalGradient(listOf(CdsBrand.fill, CdsFill.accent))

    /** 各平台语义圆点色（保持品牌识别，仅作点缀） */
    val PlatformColor = mapOf(
        com.aggapp.core.model.Platform.PDD to Color(0xFFE02E24),
        com.aggapp.core.model.Platform.TAOBAO to Color(0xFFFF6A00),
        com.aggapp.core.model.Platform.JD to Color(0xFFE1251B),
        com.aggapp.core.model.Platform.SF to Color(0xFF00396F),
        com.aggapp.core.model.Platform.RYLL to Color(0xFF00A0E9),
    )
}

package com.schedule.rachelding.ui.theme

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.graphics.Color

/**
 * 快递原生模块主题令牌（暖纸白 × 深暖炭双态，跟随系统深浅）。
 *
 * 只服务快递模块里的共享 Compose 组件，不接入教务主题或认证逻辑。
 */
var themeDark by mutableStateOf(false)

val IsDark: Boolean get() = themeDark

enum class StyleMode(val stored: String, val label: String) {
    Classic("classic", "经典"),
    Minimal("minimal", "克制极简"),
    Texture("texture", "质感强化"),
    Lively("lively", "活泼校园风"),
}

object StylePreference {
    var mode by mutableStateOf(StyleMode.Lively)

    val lively: Boolean get() = mode == StyleMode.Lively
    val minimal: Boolean get() = mode == StyleMode.Minimal
    val texture: Boolean get() = mode == StyleMode.Texture

    fun <T> pick(classic: T, minimal: T, texture: T, lively: T): T = when (mode) {
        StyleMode.Classic -> classic
        StyleMode.Minimal -> minimal
        StyleMode.Texture -> texture
        StyleMode.Lively -> lively
    }
}

val SageBg: Color get() = if (themeDark) Color(0xFF141413) else Color(0xFFF6F5F0)
val CardWhite: Color get() = if (themeDark) Color(0xFF1F1F1D) else Color(0xFFFCFBF8)
val Hairline: Color get() = if (themeDark) Color(0x1AFFFFFF) else Color(0xFFE6E2D8)
val InkDark: Color get() = if (themeDark) Color(0xFFF2F0EB) else Color(0xFF1B1A18)
val InkMid: Color get() = if (themeDark) Color(0xFFA6A299) else Color(0xFF6E6B64)
val InkGray: Color get() = if (themeDark) Color(0xFF78746D) else Color(0xFF96928A)
val BrandGreen: Color get() = if (themeDark) Color(0xFFF2F0EB) else Color(0xFF1B1A18)

// 无色系水晶液态玻璃令牌（对齐主 App PrismLiquidDock，绝不泛冷蓝）
val GlassSurfaceColor: Color get() = if (themeDark) Color(0xCC1F1F1D) else Color(0xC8FCFBF8)
val GlassControlColor: Color get() = if (themeDark) Color(0x1FF2F0EB) else Color(0x99FCFBF8)
val GlassElevatedColor: Color get() = if (themeDark) Color(0xF0242320) else Color(0xE8FCFBF8)
val GlassSelectedColor: Color get() = if (themeDark) Color(0x2AF2F0EB) else Color(0xD9FCFBF8)
val GlassEdge: Color get() = if (themeDark) Color(0x1FFFFFFF) else Color(0xCCFFFFFF)
val BarScrim: Color get() = if (themeDark) Color(0xB81C1C1A) else Color(0xB3FAF8F3)
val BarCenterVeil: Color get() = if (themeDark) Color(0x12F2F0EB) else Color(0x2EFCFBF8)
val BarTopGlint: Color get() = if (themeDark) Color(0x22FFFFFF) else Color(0x66FFFFFF)
val appBackground: Color get() = SageBg

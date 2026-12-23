package com.schedule.rachelding.ui.theme

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.graphics.Color

/**
 * 从 SchedR 迁移快递原生模块时保留的最小主题令牌。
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

val SageBg: Color get() = if (themeDark) Color(0xFF0B0B0B) else Color(0xFFEDEDF1)
val CardWhite: Color get() = if (themeDark) Color(0xFF1A1A19) else Color.White
val Hairline: Color get() = if (themeDark) Color.White.copy(alpha = 0.10f) else Color.Black.copy(alpha = 0.08f)
val InkDark: Color get() = if (themeDark) Color(0xFFEFEFF2) else Color(0xFF0B0B0B)
val InkMid: Color get() = if (themeDark) Color(0xFFC2C2C8) else Color(0xFF525259)
val InkGray: Color get() = Color(0xFF8A8A92)
val BrandGreen: Color get() = Color(0xFF174B8E)
val GlassSurfaceColor: Color get() = if (themeDark) Color(0xC21A1A19) else Color.White.copy(alpha = 0.72f)
val GlassControlColor: Color get() = if (themeDark) Color.White.copy(alpha = 0.12f) else Color.White.copy(alpha = 0.44f)
val GlassElevatedColor: Color get() = if (themeDark) Color(0xF020201F) else Color.White.copy(alpha = 0.88f)
val GlassSelectedColor: Color get() = if (themeDark) Color.White.copy(alpha = 0.22f) else Color.White.copy(alpha = 0.84f)
val GlassEdge: Color get() = if (themeDark) Color.White.copy(alpha = 0.18f) else Color.White.copy(alpha = 0.55f)
val BarScrim: Color get() = if (themeDark) Color.Black.copy(alpha = 0.30f) else Color.White.copy(alpha = 0.42f)
val BarCenterVeil: Color get() = if (themeDark) Color.White.copy(alpha = 0.10f) else Color.White.copy(alpha = 0.14f)
val BarTopGlint: Color get() = if (themeDark) Color.White.copy(alpha = 0.20f) else Color.White.copy(alpha = 0.15f)
val appBackground: Color get() = SageBg

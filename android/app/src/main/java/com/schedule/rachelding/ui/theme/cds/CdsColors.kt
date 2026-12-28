package com.schedule.rachelding.ui.theme.cds

import androidx.compose.ui.graphics.Color
import com.schedule.rachelding.ui.theme.IsDark

/**
 * CDS 暖纸白 × 深暖炭双态颜色令牌（对齐主 App WarmPaper 体系）。
 *
 * 浅色：画布 #F2F0EA、卡片 #FFFEFC、凹槽 #E9E6DE、墨黑主操作 #1B1A18。
 * 深色：画布 #141413、卡片 #1F1F1D、凹槽 #171715、浮起面 #2C2C2A、柔暖白主操作 #F2F0EB。
 * 彻底移除历史冷灰（#F7F7F9/#EDEDF1）与冷蓝（#174B8E/#2A78D6/#4E6EF2）。
 */

// ── 1. 暖中性灰原始阶 ──
object Gray {
    val G0 = Color(0xFFFFFEFC)    // 暖纸白卡片面
    val G10 = Color(0xFFF2F0EA)   // 暖纸白画布
    val G20 = Color(0xFFECE9E1)   // 次级轻底
    val G30 = Color(0xFFE9E6DE)   // 凹槽 / 未激活胶囊底
    val G40 = Color(0xFFE0DDD4)   // 浅色细描边 / 分割线
    val G50 = Color(0xFFF2F0EB)   // 深色主文字
    val G100 = Color(0xFFD8D4CC)  // 深色文字操作链
    val G200 = Color(0xFFA6A299)  // 深色次文字
    val G300 = Color(0xFF78746D)  // 浅色弱文字 / 占位符
    val G400 = Color(0xFF78746D)  // 深色弱文字 / 占位符
    val G500 = Color(0xFF64615A)  // 浅色次文字
    val G600 = Color(0xFF3D3A35)  // 浅色文字操作链
    val G750 = Color(0xFF2C2C2A)  // 深色浮起滑块 / 激活次级面
    val G780 = Color(0xFF242320)  // 深色中性轻底 / 空态图标圈
    val G800 = Color(0xFF1F1F1D)  // 深色卡片 / 主表面
    val G830 = Color(0xFF171715)  // 深色凹槽底（深于卡片）
    val G850 = Color(0xFF141413)  // 深色画布
    val G900 = Color(0xFF1B1A18)  // 浅色墨黑主文字 / 主操作底
}

/** 保留对象名以兼容既有引用，取值统一收敛至暖墨中性体系 */
object Blue {
    val B250 = Color(0xFFA6A299)
    val B400 = Color(0xFF1B1A18)
    val B450 = Color(0xFF3D3A35)
    val B500 = Color(0xFF3D3A35)
    val B600 = Color(0xFF2B2A27)
}

/** 语义角色色 */
object Role {
    val Red450 = Color(0xFFC53030)
    val Green450 = Color(0xFF007A00)
    val Yellow200 = Color(0xFFD99A1E)
    val Violet450 = Color(0xFF7A6A9A)
}

// ── 2. 反相别名 ──
val Neutral900: Color get() = if (IsDark) Gray.G50 else Gray.G900
val Neutral800: Color get() = if (IsDark) Gray.G100 else Gray.G600
val Neutral600: Color get() = if (IsDark) Gray.G200 else Gray.G500
val Neutral400: Color get() = if (IsDark) Gray.G400 else Gray.G300

// ── 3. Surface 四层阶梯 + 凹槽/轻底 ──
object CdsSurface {
    /** 页面画布：浅 #F2F0EA / 深 #141413 */
    val s0: Color get() = if (IsDark) Gray.G850 else Gray.G10

    /** 卡片/次级主表面：浅 #FFFEFC / 深 #1F1F1D */
    val s1: Color get() = if (IsDark) Gray.G800 else Gray.G0

    /** 卡片/弹窗主表面：浅 #FFFEFC / 深 #1F1F1D */
    val s2: Color get() = if (IsDark) Gray.G800 else Gray.G0

    /** 浮起滑块/激活态次级面：浅 #FFFEFC / 深 #2C2C2A */
    val s3: Color get() = if (IsDark) Gray.G750 else Gray.G0

    /** 凹槽底（分段槽、输入框底）：浅 #E9E6DE / 深 #171715（深色严格深于卡片） */
    val groove: Color get() = if (IsDark) Gray.G830 else Gray.G30

    /** 次级轻底（空态图标圈、未激活胶囊、次级块）：浅 #ECE9E1 / 深 #242320 */
    val softBg: Color get() = if (IsDark) Gray.G780 else Gray.G20

    val panel: Color get() = s2
    val popover: Color get() = s3
}

// ── 4. 文字三档 ──
object CdsText {
    /** 主文字：浅 #1B1A18 / 深 #F2F0EB */
    val primary: Color get() = if (IsDark) Gray.G50 else Gray.G900

    /** 次文字：浅 #64615A / 深 #A6A299 */
    val secondary: Color get() = if (IsDark) Gray.G200 else Gray.G500

    /** 弱文字 / 占位符：浅 #78746D / 深 #78746D */
    val muted: Color get() = if (IsDark) Gray.G400 else Gray.G300

    /** 禁用态文字 */
    val disabled: Color get() = if (IsDark) Gray.G400 else Gray.G300
}

// ── 5. 暖中性透明度阶 ──
val alpha1: Color get() =
    if (IsDark) Color(0x0FF2F0EB) else Color(0x0D1B1A18)
val alpha2: Color get() =
    if (IsDark) Color(0xFF242320) else Color(0xFFECEAE3)
val alpha3: Color get() =
    if (IsDark) Color(0x2EF2F0EB) else Color(0x261B1A18)
val alpha4: Color get() =
    if (IsDark) Color(0x47F2F0EB) else Color(0x421B1A18)

// ── 6. Fill / Border ──
object CdsFill {
    /** 主按钮实心底：浅 #1B1A18 / 深 #F2F0EB */
    val brand: Color get() = CdsBrand.fill
    val brandHover: Color get() = if (IsDark) Color(0xFFE5E1D8) else Color(0xFF2F2D29)

    /** 主按钮前景色：浅 #FFFEFC / 深 #141413 */
    val onBrand: Color get() = CdsBrand.onFill

    /** 文字操作链色：浅 #3D3A35 / 深 #D8D4CC（去刺眼蓝） */
    val accent: Color get() = if (IsDark) Gray.G100 else Gray.G600

    val primary: Color get() = CdsText.primary
    val danger: Color get() = CdsRole.danger
    val success: Color get() = CdsRole.success
    val warning: Color get() = CdsRole.warning
    val pro: Color get() = Role.Violet450
}

object CdsBorder {
    /** 常规细描边：浅 #E0DDD4 / 深 0x1AFFFFFF */
    val normal: Color get() = if (IsDark) Color(0x1AFFFFFF) else Gray.G40

    /** 强调描边：浅 #D5D0C5 / 深 0x33FFFFFF */
    val strong: Color get() = if (IsDark) Color(0x33FFFFFF) else Color(0xFFD5D0C5)

    /** 卡片细边与分割线：浅 #E0DDD4 / 深 0x1AFFFFFF */
    val hairline: Color get() = if (IsDark) Color(0x1AFFFFFF) else Gray.G40

    /** 极淡内部分割线：浅 #E0DDD4 / 深 0x14FFFFFF */
    val divider: Color get() = if (IsDark) Color(0x14FFFFFF) else Gray.G40
}

// ── 7. on-* 角色前景 ──
object CdsOn {
    val brand: Color get() = CdsBrand.onFill
    val accent: Color get() = CdsBrand.onFill
    val success: Color get() = Gray.G900
    val warning: Color get() = Gray.G900
    val danger: Color get() = Color(0xFFFCFBF8)
}

// ══════════════════════════════════════════════════════════════════
// 主操作色（暖纸墨黑 × 深色柔暖白，完全去冷蓝）
// ══════════════════════════════════════════════════════════════════
object CdsBrand {
    /** 文字/图标强调色：浅 #3D3A35 / 深 #D8D4CC */
    val ink: Color get() = if (IsDark) Gray.G100 else Gray.G600

    /** 主操作实心底（按钮底、选中胶囊底）：浅 #1B1A18 / 深 #F2F0EB */
    val fill: Color get() = if (IsDark) Gray.G50 else Gray.G900

    /** 主操作实心前景：浅 #FFFEFC / 深 #141413 */
    val onFill: Color get() = if (IsDark) Gray.G850 else Gray.G0

    /** 选中高亮淡底（如平台卡选中态、中性徽章底）：浅 #EFECE4 / 深 #2B2A27 */
    val soft: Color get() = if (IsDark) Color(0xFF2B2A27) else Color(0xFFEFECE4)

    /** 选中高亮淡底上的前景：浅 #1B1A18 / 深 #F2F0EB */
    val onSoft: Color get() = if (IsDark) Gray.G50 else Gray.G900

    /** 选中态边框：浅 #1B1A18 / 深 0x3DFFFFFF */
    val border: Color get() = if (IsDark) Color(0x3DFFFFFF) else Gray.G900
}

// ══════════════════════════════════════════════════════════════════
// 语义状态色（保留高可读度，柔和融入暖纸/暖炭背景）
// ══════════════════════════════════════════════════════════════════
object CdsRole {
    val danger: Color get() = if (IsDark) Color(0xFFF28B82) else Color(0xFFC53030)
    val dangerSoft: Color get() = if (IsDark) Color(0xFF331E1D) else Color(0xFFFBECEB)

    val success: Color get() = if (IsDark) Color(0xFF6BCB8E) else Color(0xFF217A4A)
    val successSoft: Color get() = if (IsDark) Color(0xFF1A2B21) else Color(0xFFE7F3EC)

    val warning: Color get() = if (IsDark) Color(0xFFEBB65B) else Color(0xFF9A6700)
    val warningSoft: Color get() = if (IsDark) Color(0xFF332919) else Color(0xFFFAF0DE)

    val info: Color get() = if (IsDark) Color(0xFFC4BFB4) else Color(0xFF57534B)
    val infoSoft: Color get() = if (IsDark) Color(0xFF262522) else Color(0xFFEEECE5)
}

// ══════════════════════════════════════════════════════════════════
// 兼容扩展调色板（底栏等历史引用已收口至暖中性色，彻底去冷蓝）
// ══════════════════════════════════════════════════════════════════
object CdsPalette {
    /** 底栏未选中图标与文字：浅 #7A766E / 深 #8E8A82 */
    val rootToneBlue: Color get() = if (IsDark) Color(0xFF8E8A82) else Color(0xFF7A766E)

    /** 底栏选中态折射文字/图标：浅 #1B1A18 / 深 #F2F0EB */
    val sharedGlassBottomBarToneBlue: Color get() = if (IsDark) Color(0xFFF2F0EB) else Color(0xFF1B1A18)
}

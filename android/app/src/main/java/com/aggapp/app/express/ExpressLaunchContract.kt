package com.aggapp.app.express

import com.aggapp.core.model.Platform

/**
 * Flutter 与原生快递模块之间的启动契约。
 *
 * tab：0 身份码 / 1 待取快递 / 2 账号设置。
 * platform：pdd / taobao / sf / null（全部平台）。
 */
object ExpressLaunchContract {
    const val CHANNEL = "renai_campus/express_module"
    const val OPEN_EXPRESS = "openExpress"
    const val CLEAR_ALL_DATA = "clearAllData"
    const val EXTRA_TAB = "tab"
    const val EXTRA_PLATFORM = "platform"
    const val EXTRA_IS_DARK = "isDark"

    val allowedPlatforms = setOf("pdd", "taobao", "sf")

    fun isValidTab(tab: Int?): Boolean = tab != null && tab in 0..2

    /** 缺少 platform 参数视为 null（全部平台），未知字符串则拒绝。 */
    fun isValidPlatform(platform: String?): Boolean =
        platform == null || platform in allowedPlatforms

    fun platformOf(platform: String?): Platform? = when (platform) {
        "pdd" -> Platform.PDD
        "taobao" -> Platform.TAOBAO
        "sf" -> Platform.SF
        else -> null
    }
}

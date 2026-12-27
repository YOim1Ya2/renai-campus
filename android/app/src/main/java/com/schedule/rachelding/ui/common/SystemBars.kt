package com.schedule.rachelding.ui.common

import android.app.Activity
import android.content.Context
import android.content.ContextWrapper
import android.os.Build
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.SideEffect
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.DialogProperties
import androidx.core.view.ViewCompat
import com.schedule.rachelding.ui.theme.cds.CdsRadius
import com.schedule.rachelding.ui.theme.cds.CdsSurface
import com.schedule.rachelding.ui.theme.cds.CdsText

private fun Context.findActivityWindow() = generateSequence(this) {
    (it as? ContextWrapper)?.baseContext
}.filterIsInstance<Activity>().firstOrNull()?.window

/**
 * 同步主窗口与弹层窗口的状态栏/导航栏图标亮暗与边缘通透度。
 *
 * 浅色暖纸（#F6F5F0）下使用深色系统栏图标，深色暖炭（#141413）下使用浅色系统栏图标；
 * API 29+ 关闭系统强加导航栏/状态栏对比度遮罩，保证边缘无色差。
 */
@Composable
fun SyncSystemBarIcons() {
    val view = LocalView.current
    val dark = isSystemInDarkTheme()
    SideEffect {
        val controller = ViewCompat.getWindowInsetsController(view)
        if (controller != null) {
            controller.isAppearanceLightStatusBars = !dark
            controller.isAppearanceLightNavigationBars = !dark
        }
        val window = view.context.findActivityWindow()
        if (window != null && Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            window.isNavigationBarContrastEnforced = false
            window.isStatusBarContrastEnforced = false
        }
    }
}

/**
 * 与 Material3 `AlertDialog` 参数一致的包装，默认值走暖纸双态 CDS 令牌。
 */
@Composable
fun AppAlertDialog(
    onDismissRequest: () -> Unit,
    confirmButton: @Composable () -> Unit,
    modifier: Modifier = Modifier,
    dismissButton: @Composable (() -> Unit)? = null,
    icon: @Composable (() -> Unit)? = null,
    title: @Composable (() -> Unit)? = null,
    text: @Composable (() -> Unit)? = null,
    shape: Shape = CdsRadius.shapeComposer,
    containerColor: Color = CdsSurface.s2,
    iconContentColor: Color = CdsText.secondary,
    titleContentColor: Color = CdsText.primary,
    textContentColor: Color = CdsText.secondary,
    tonalElevation: Dp = 0.dp,
    properties: DialogProperties = DialogProperties(),
    dismissEnabled: Boolean = true,
) {
    CdsDialog(
        onDismissRequest = onDismissRequest,
        confirmButton = confirmButton,
        modifier = modifier,
        dismissButton = dismissButton,
        icon = icon,
        title = title,
        text = text,
        shape = shape,
        containerColor = containerColor,
        iconContentColor = iconContentColor,
        titleContentColor = titleContentColor,
        textContentColor = textContentColor,
        tonalElevation = tonalElevation,
        properties = properties,
        dismissEnabled = dismissEnabled,
    )
}

package com.aggapp.app.ui

import android.content.res.Configuration
import android.graphics.Color
import android.graphics.drawable.ColorDrawable
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.SystemBarStyle
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.background
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.LocalShipping
import androidx.compose.material.icons.filled.Person
import androidx.compose.material.icons.filled.QrCode2
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import androidx.lifecycle.viewmodel.compose.viewModel
import com.aggapp.app.MsqBootstrap
import com.aggapp.app.di.AppGraph
import com.aggapp.app.express.ExpressLaunchContract
import com.aggapp.app.ui.theme.AggTheme
import com.aggapp.core.model.Platform
import com.kyant.backdrop.backdrops.layerBackdrop
import com.kyant.backdrop.backdrops.rememberLayerBackdrop
import com.schedule.rachelding.ui.common.GlassTabBar
import com.schedule.rachelding.ui.common.SyncSystemBarIcons
import com.schedule.rachelding.ui.theme.cds.CdsSpace
import com.schedule.rachelding.ui.theme.cds.CdsSurface
import com.schedule.rachelding.ui.theme.themeDark

/**
 * Flutter 宿主通过 renai_campus/express_module 启动的原生快递入口。
 *
 * 仅承载独立快递模块；退出后回到 Flutter 页面，不接触教务状态。
 */
class ExpressHostActivity : ComponentActivity() {
    private val requestedTab = mutableStateOf(1)
    private val requestedPlatform = mutableStateOf<Platform?>(null)
    private val intentSeq = mutableStateOf(0)

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        MsqBootstrap.install(applicationContext)
        applyLaunchIntent(intent)

        // 仅在显式进入拼多多或已登录拼多多时才按需预热隐藏 WebView，避免未用拼多多时平白占用内存。
        val hasPddCred = AppGraph.sessionRepo.credentials.value[Platform.PDD]?.token?.isNotBlank() == true
        if (requestedPlatform.value == Platform.PDD || hasPddCred) {
            AppGraph.pddAntiContent.prepare()
        }

        val explicitDark: Boolean? = if (intent.hasExtra(ExpressLaunchContract.EXTRA_IS_DARK)) {
            intent.getBooleanExtra(ExpressLaunchContract.EXTRA_IS_DARK, false)
        } else {
            null
        }
        val systemDark = (resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK) ==
            Configuration.UI_MODE_NIGHT_YES
        val initialDark = explicitDark ?: systemDark
        val windowBg = if (initialDark) Color.rgb(20, 20, 19) else Color.rgb(242, 240, 234)
        window.setBackgroundDrawable(ColorDrawable(windowBg))
        val barStyle = if (initialDark) {
            SystemBarStyle.dark(Color.TRANSPARENT)
        } else {
            SystemBarStyle.light(Color.TRANSPARENT, Color.TRANSPARENT)
        }
        enableEdgeToEdge(statusBarStyle = barStyle, navigationBarStyle = barStyle)
        setContent {
            val dark = explicitDark ?: isSystemInDarkTheme()
            SideEffect { themeDark = dark }
            AggTheme(darkTheme = dark) {
                SyncSystemBarIcons(dark)
                AggScaffold(
                    onExit = { finish() },
                    initialTab = requestedTab.value,
                    initialPlatform = requestedPlatform.value,
                    intentSeq = intentSeq.value,
                )
            }
        }
    }

    override fun onNewIntent(intent: android.content.Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        applyLaunchIntent(intent)
    }

    private fun applyLaunchIntent(launchIntent: android.content.Intent?) {
        val nextTab = launchIntent?.getIntExtra(ExpressLaunchContract.EXTRA_TAB, 1)
            ?.takeIf { ExpressLaunchContract.isValidTab(it) } ?: 1
        val rawPlatform = launchIntent?.getStringExtra(ExpressLaunchContract.EXTRA_PLATFORM)
        val nextPlatform = if (ExpressLaunchContract.isValidPlatform(rawPlatform)) {
            ExpressLaunchContract.platformOf(rawPlatform)
        } else {
            null
        }
        requestedTab.value = nextTab
        requestedPlatform.value = nextPlatform
        intentSeq.value = intentSeq.value + 1
    }
}

/** 三个 tab：身份码 / 快递 / 我的。id 与 ExpressLaunchContract 的 tab 一致。 */
private val AggTabs = listOf(
    Triple(0, Icons.Filled.QrCode2, "身份码"),
    Triple(1, Icons.Filled.LocalShipping, "快递"),
    Triple(2, Icons.Filled.Person, "我的"),
)

@Composable
fun AggScaffold(
    onExit: () -> Unit = {},
    initialTab: Int = 1,
    initialPlatform: Platform? = null,
    intentSeq: Int = 0,
) {
    var tab by remember { mutableStateOf(initialTab.coerceIn(0, 2)) }
    val backdrop = rememberLayerBackdrop()
    val mainVm: MainViewModel = viewModel(factory = AppGraph.mainFactory())

    LaunchedEffect(intentSeq) {
        tab = initialTab.coerceIn(0, 2)
        if (initialPlatform != null) mainVm.select(initialPlatform)
    }

    BackHandler(enabled = true) { onExit() }

    Box(Modifier.fillMaxSize().background(CdsSurface.s0)) {
        Box(Modifier.fillMaxSize().layerBackdrop(backdrop)) {
            when (tab) {
                0 -> IdCodeScreen(mainVm)
                2 -> MineScreen()
                else -> ExpressScreen(
                    onOpenPlatformCode = { platform ->
                        mainVm.select(platform)
                        tab = 0
                    },
                    platformFilter = initialPlatform,
                )
            }
        }

        GlassTabBar(
            tabs = AggTabs,
            selectedId = tab,
            onTabSelected = { tab = it },
            backdrop = backdrop,
            modifier = Modifier
                .align(Alignment.BottomCenter)
                .padding(horizontal = 20.dp)
                .navigationBarsPadding()
                .padding(bottom = CdsSpace.sm),
        )
    }
}

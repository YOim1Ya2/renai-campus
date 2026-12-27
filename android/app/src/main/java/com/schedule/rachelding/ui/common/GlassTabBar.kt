package com.schedule.rachelding.ui.common

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.EaseOut
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.waitForUpOrCancellation
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.util.fastCoerceIn
import androidx.compose.ui.util.fastRoundToInt
import androidx.compose.ui.util.lerp
import com.kyant.backdrop.Backdrop
import com.kyant.backdrop.backdrops.layerBackdrop
import com.kyant.backdrop.backdrops.rememberCombinedBackdrop
import com.kyant.backdrop.backdrops.rememberLayerBackdrop
import com.kyant.backdrop.drawBackdrop
import com.kyant.backdrop.effects.lens
import com.kyant.backdrop.highlight.Highlight
import com.kyant.backdrop.shadow.InnerShadow
import com.kyant.backdrop.shadow.Shadow
import com.kyant.shapes.Capsule
import com.schedule.rachelding.ui.glass.DampedDragAnimation
import com.schedule.rachelding.ui.glass.GlassElevation
import com.schedule.rachelding.ui.glass.InteractiveHighlight
import com.schedule.rachelding.ui.glass.liquidGlassSurface
import com.schedule.rachelding.ui.theme.BarCenterVeil
import com.schedule.rachelding.ui.theme.BarScrim
import com.schedule.rachelding.ui.theme.BarTopGlint
import com.schedule.rachelding.ui.theme.IsDark
import com.schedule.rachelding.ui.theme.cds.CdsMotion
import com.schedule.rachelding.ui.theme.cds.CdsSpace
import kotlinx.coroutines.launch
import kotlin.math.abs
import kotlin.math.sign

/** 未选中态：浅 #7A766E / 深 #8E8A82（无冷蓝偏色） */
private val TabInk: Color
    get() = if (IsDark) Color(0xFF8E8A82) else Color(0xFF7A766E)

/** 选中态：浅墨黑 #1B1A18 / 深柔暖白 #F2F0EB（与 PrismLiquidDock 同源无色系水晶质感） */
private val SelectedTabInk: Color
    get() = if (IsDark) Color(0xFFF2F0EB) else Color(0xFF1B1A18)

/** 滚动联动：滚动时底栏遮罩加深 */
object GlassBarState {
    var scrimBoost by mutableStateOf(0f)
}

private val BarHeight = 64.dp
private val PillHeight = 56.dp

val LocalTabPressScale = staticCompositionLocalOf<() -> Float> { { 1f } }

@Composable
fun GlassTabBar(
    /** 按用户配置排好序的 tab 列表；长度即档位数 */
    tabs: List<Triple<Int, ImageVector, String>>,
    /** 当前选中的 tab id（不是位置） */
    selectedId: Int,
    onTabSelected: (Int) -> Unit,
    backdrop: Backdrop,
    modifier: Modifier = Modifier,
) {
    val tabsBackdrop = rememberLayerBackdrop()
    val barBackdrop = rememberLayerBackdrop()
    val dark = IsDark

    val tabCount = tabs.size.coerceAtLeast(1)
    val selected = tabs.indexOfFirst { it.first == selectedId }.coerceAtLeast(0)

    BoxWithConstraints(modifier, contentAlignment = Alignment.CenterStart) {
        val density = LocalDensity.current
        val tabWidth = with(density) {
            (constraints.maxWidth.toFloat() - 8f.dp.toPx()) / tabCount
        }
        val crowdScale = when (tabCount) {
            1 -> 1.35f
            2 -> 1.25f
            3 -> 1.12f
            4 -> 1.04f
            else -> 1f
        }

        val offsetAnimation = remember { Animatable(0f) }
        val panelOffset by remember(density) {
            derivedStateOf {
                val fraction = (offsetAnimation.value / constraints.maxWidth).fastCoerceIn(-1f, 1f)
                with(density) {
                    4f.dp.toPx() * fraction.sign * EaseOut.transform(abs(fraction))
                }
            }
        }
        val isLtr = LocalLayoutDirection.current == LayoutDirection.Ltr
        val animationScope = rememberCoroutineScope()
        val dampedDragAnimation = remember(animationScope) {
            DampedDragAnimation(
                animationScope = animationScope,
                initialValue = selected.toFloat(),
                valueRange = 0f..(tabCount - 1).toFloat(),
                visibilityThreshold = 0.001f,
                initialScale = 1f,
                pressedScale = 61.5f / 56f,
                onDragStarted = {},
                onDragStopped = {
                    val targetIndex = targetValue.fastRoundToInt().fastCoerceIn(0, tabCount - 1)
                    animateToValue(targetIndex.toFloat())
                    animationScope.launch {
                        offsetAnimation.animateTo(0f, CdsMotion.formSlide())
                    }
                    onTabSelected(tabs[targetIndex].first)
                },
                onDrag = { _, dragAmount ->
                    updateValue(
                        (targetValue + dragAmount.x / tabWidth * if (isLtr) 1f else -1f)
                            .fastCoerceIn(0f, (tabCount - 1).toFloat()),
                    )
                    animationScope.launch {
                        offsetAnimation.snapTo(offsetAnimation.value + dragAmount.x)
                    }
                },
            )
        }
        var firstSync by remember { mutableStateOf(true) }
        LaunchedEffect(selected) {
            if (firstSync) {
                firstSync = false
                dampedDragAnimation.updateValue(selected.toFloat())
            } else {
                dampedDragAnimation.animateToValue(selected.toFloat())
            }
        }
        val interactiveHighlight = remember(animationScope) {
            InteractiveHighlight(animationScope = animationScope, position = { size, _ ->
                Offset(
                    if (isLtr) (dampedDragAnimation.value + 0.5f) * tabWidth + panelOffset
                    else size.width - (dampedDragAnimation.value + 0.5f) * tabWidth + panelOffset,
                    size.height / 2f,
                )
            })
        }
        val tabPressScale = { lerp(1f, 1.1f, dampedDragAnimation.pressProgress) }
        val barPress = remember { Animatable(0f) }
        val pillShape = RoundedCornerShape(50)

        CompositionLocalProvider(LocalTabPressScale provides tabPressScale) {
            Box(
                Modifier
                    .fillMaxWidth()
                    .height(BarHeight)
                    .graphicsLayer {
                        val s = 1f + 0.015f * barPress.value
                        scaleX = s
                        scaleY = s
                    }
                    .pointerInput(animationScope) {
                        awaitEachGesture {
                            awaitFirstDown(requireUnconsumed = false, pass = PointerEventPass.Initial)
                            animationScope.launch { barPress.animateTo(1f, CdsMotion.dragRelease()) }
                            waitForUpOrCancellation(PointerEventPass.Initial)
                            animationScope.launch { barPress.animateTo(0f, CdsMotion.dragRelease()) }
                        }
                    },
                contentAlignment = Alignment.CenterStart,
            ) {
                // 1) 隐藏的选中色内容层：被无色系水晶胶囊折射后呈现墨黑 / 柔暖白，彻底去冷蓝
                Row(
                    Modifier
                        .clearAndSetSemantics {}
                        .alpha(0f)
                        .layerBackdrop(tabsBackdrop)
                        .graphicsLayer {
                            translationX = panelOffset
                            colorFilter = ColorFilter.tint(SelectedTabInk)
                        }
                        .padding(horizontal = CdsSpace.xs)
                        .fillMaxWidth()
                        .height(PillHeight),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    tabs.forEachIndexed { i, (_, icon, label) ->
                        TabContent(
                            index = i,
                            icon = icon,
                            label = label,
                            selected = true,
                            modifier = Modifier.weight(1f),
                            crowdScale = crowdScale,
                        )
                    }
                }

                // 2) 无色系水晶玻璃底托（关闭 chromatic 色散，避免边缘泛蓝/紫）
                Row(
                    Modifier
                        .graphicsLayer { translationX = panelOffset }
                        .layerBackdrop(barBackdrop)
                        .liquidGlassSurface(
                            backdrop = backdrop,
                            elevation = GlassElevation.Chrome,
                            lensDp = 24.dp,
                            chromatic = false,
                            shadowAlpha = if (dark) 0f else 0.08f,
                            highlightAlpha = if (dark) 0.20f else 0.70f,
                            edgeColor = Color.Transparent,
                            pressProgress = { dampedDragAnimation.pressProgress },
                            onSurface = {
                                drawRect(
                                    BarScrim.copy(
                                        alpha = (BarScrim.alpha + 0.14f * GlassBarState.scrimBoost)
                                            .coerceAtMost(0.92f),
                                    ),
                                )
                                drawRect(
                                    Brush.horizontalGradient(
                                        listOf(
                                            BarCenterVeil.copy(alpha = 0f),
                                            BarCenterVeil,
                                            BarCenterVeil,
                                            BarCenterVeil.copy(alpha = 0f),
                                        ),
                                        startX = 0f,
                                        endX = size.width,
                                    ),
                                )
                                drawRect(
                                    Brush.verticalGradient(
                                        listOf(BarTopGlint, Color.Transparent),
                                        startY = 0f,
                                        endY = 2f.dp.toPx(),
                                    ),
                                )
                            },
                        )
                        .border(
                            width = 0.8.dp,
                            color = if (dark) Color(0x1FFFFFFF) else Color(0xCCFFFFFF),
                            shape = pillShape,
                        )
                        .then(interactiveHighlight.modifier)
                        .height(BarHeight)
                        .fillMaxWidth(),
                ) {}

                // 3) 可见 tab 文字与图标
                Row(
                    Modifier
                        .graphicsLayer { translationX = panelOffset }
                        .height(BarHeight)
                        .fillMaxWidth()
                        .padding(4f.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    tabs.forEachIndexed { i, (tabId, icon, label) ->
                        SelectableTab(
                            index = i,
                            tabId = tabId,
                            icon = icon,
                            label = label,
                            selected = tabId == selectedId,
                            onSelected = onTabSelected,
                            crowdScale = crowdScale,
                            modifier = Modifier.weight(1f),
                        )
                    }
                }

                // 4) 无色系水晶折射胶囊（浅：极淡暖白透 + 柔暖白高光边；深：通透柔白微光，彻底去蓝晕）
                Box(
                    Modifier
                        .padding(horizontal = 4f.dp)
                        .graphicsLayer {
                            translationX =
                                if (isLtr) dampedDragAnimation.value * tabWidth + panelOffset
                                else size.width - (dampedDragAnimation.value + 1f) * tabWidth + panelOffset
                        }
                        .then(interactiveHighlight.gestureModifier)
                        .then(dampedDragAnimation.modifier)
                        .drawBackdrop(
                            backdrop = rememberCombinedBackdrop(backdrop, barBackdrop, tabsBackdrop),
                            shape = { Capsule() },
                            effects = {
                                val progress = dampedDragAnimation.pressProgress
                                lens(
                                    10f.dp.toPx() * progress,
                                    14f.dp.toPx() * progress,
                                    chromaticAberration = false,
                                )
                            },
                            highlight = {
                                val progress = dampedDragAnimation.pressProgress
                                Highlight.Default.copy(
                                    alpha = if (dark) 0.22f * progress else 0.72f * progress,
                                )
                            },
                            shadow = {
                                val progress = dampedDragAnimation.pressProgress
                                Shadow(alpha = if (dark) 0f else 0.14f * progress)
                            },
                            innerShadow = {
                                val progress = dampedDragAnimation.pressProgress
                                InnerShadow(
                                    radius = 8f.dp * progress,
                                    alpha = if (dark) 0.16f * progress else 0.30f * progress,
                                )
                            },
                            layerBlock = {
                                scaleX = dampedDragAnimation.scaleX
                                scaleY = dampedDragAnimation.scaleY
                                val velocity = dampedDragAnimation.velocity / 10f
                                scaleX /= 1f - (velocity * 0.75f).fastCoerceIn(-0.2f, 0.2f)
                                scaleY *= 1f - (velocity * 0.25f).fastCoerceIn(-0.2f, 0.2f)
                            },
                            onDrawSurface = {
                                val progress = dampedDragAnimation.pressProgress
                                if (dark) {
                                    drawRect(
                                        Color(0xFFF2F0EB).copy(
                                            alpha = 0.14f * (1f - progress) + 0.08f * progress,
                                        ),
                                    )
                                } else {
                                    drawRect(
                                        Color(0xFFFCFBF8).copy(
                                            alpha = 0.62f * (1f - progress) + 0.14f * progress,
                                        ),
                                    )
                                }
                            },
                        )
                        .border(
                            width = 0.8.dp,
                            color = if (dark) Color(0x28FFFFFF) else Color(0xD9FFFFFF),
                            shape = pillShape,
                        )
                        .height(PillHeight)
                        .fillMaxWidth(1f / tabCount),
                )
            }
        }
    }
}

@Composable
private fun TabContent(
    index: Int,
    icon: ImageVector,
    label: String,
    selected: Boolean,
    modifier: Modifier = Modifier,
    crowdScale: Float = 1f,
) {
    val pressScale = LocalTabPressScale.current
    val ink = if (selected) SelectedTabInk else TabInk
    Row(
        modifier.fillMaxSize(),
        horizontalArrangement = Arrangement.Center,
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Row(
            Modifier.graphicsLayer {
                val s = pressScale()
                scaleX = s
                scaleY = s
            },
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Icon(
                icon,
                contentDescription = label,
                tint = ink,
                modifier = Modifier.size(21.dp * crowdScale),
            )
            Spacer(Modifier.size(4.dp))
            Text(
                label,
                fontSize = (12 * crowdScale).sp,
                color = ink,
                fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Medium,
            )
        }
    }
}

@Composable
private fun SelectableTab(
    index: Int,
    tabId: Int,
    icon: ImageVector,
    label: String,
    selected: Boolean,
    onSelected: (Int) -> Unit,
    crowdScale: Float = 1f,
    modifier: Modifier = Modifier,
) {
    val interaction = remember { MutableInteractionSource() }
    val view = androidx.compose.ui.platform.LocalView.current
    TabContent(
        index = index,
        icon = icon,
        label = label,
        selected = selected,
        modifier = modifier.clickable(interactionSource = interaction, indication = null) {
            view.performHapticFeedback(
                android.view.HapticFeedbackConstants.KEYBOARD_TAP,
                android.view.HapticFeedbackConstants.FLAG_IGNORE_GLOBAL_SETTING,
            )
            onSelected(tabId)
        },
        crowdScale = crowdScale,
    )
}

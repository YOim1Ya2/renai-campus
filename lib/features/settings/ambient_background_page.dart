import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';

import '../../core/ambient_background.dart';
import '../../core/app_state.dart';
import '../../core/ui/actions.dart';
import '../../core/ui/ambient_koi_background.dart';
import '../../core/ui/paper_haptics.dart';
import '../../core/ui/portal_widgets.dart';
import '../../core/ui/reduced_glass.dart';
import '../../core/ui/taut_bouncing_scroll_physics.dart';
import '../../core/ui/warm_grouped_card.dart';
import '../../core/ui/warm_ios_switch.dart';
import '../../core/ui/warm_scroll_edge_fade.dart';
import '../../core/ui/warm_segmented_control.dart';
import '../../theme/palette.dart';

/// Minimalist secondary settings screen for the opt-in ink-wash koi ambient
/// background: live interactive preview + master switch + texture style toggle.
class AmbientBackgroundPage extends StatefulWidget {
  const AmbientBackgroundPage({super.key, required this.state});

  final AppState state;

  @override
  State<AmbientBackgroundPage> createState() => _AmbientBackgroundPageState();
}

class _AmbientBackgroundPageState extends State<AmbientBackgroundPage> {
  final AmbientKoiController _previewController = AmbientKoiController();

  @override
  void dispose() {
    _previewController.dispose();
    super.dispose();
  }

  Future<void> _apply(AmbientBackgroundConfig next) async {
    final ok = await widget.state.setAmbientBackground(next);
    if (!ok && mounted) {
      showMessage(context, '动态背景设置未保存，请重试');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final warm = isWarmToday(context);
    final ink = warm ? WarmPaper.ink : colors.onSurface;
    final muted = warm ? WarmPaper.inkMuted : colors.onSurfaceVariant;
    final mediaPadding = MediaQuery.paddingOf(context);
    final reducedMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;

    final rowTitleStyle = theme.textTheme.titleMedium?.copyWith(
      fontSize: 15.5,
      fontWeight: FontWeight.w600,
      height: 1.25,
      color: ink,
    );

    return Scaffold(
      appBar: AppBar(title: const Text('动态背景')),
      body: SafeArea(
        top: false,
        child: ListenableBuilder(
          listenable: widget.state,
          builder: (context, _) {
            final config = widget.state.ambientBackground;
            return WarmScrollEdgeFade(
              top: false,
              child: SingleChildScrollView(
                physics: const TautBouncingScrollPhysics(
                  parent: AlwaysScrollableScrollPhysics(),
                ),
                padding: EdgeInsets.fromLTRB(
                  20,
                  12,
                  20,
                  mediaPadding.bottom + 28,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 720),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _AmbientPreviewCard(
                          key: const ValueKey('ambient-bg-preview'),
                          config: config,
                          controller: _previewController,
                          reducedMotion: reducedMotion,
                        ),
                        const SizedBox(height: 18),
                        WarmGroupedCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              WarmGroupRow(
                                key: const ValueKey('ambient-bg-toggle-row'),
                                minHeight: 64,
                                haptic: false,
                                title: Text('水墨游鱼背景', style: rowTitleStyle),
                                subtitle: Text(
                                  config.enabled ? '已在主界面 4 个标签页生效' : '已关闭',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    fontSize: 12.5,
                                    color: muted,
                                  ),
                                ),
                                trailing: WarmIosSwitch(
                                  key: const ValueKey('ambient-bg-toggle'),
                                  value: config.enabled,
                                  onChanged: (value) {
                                    PaperHaptics.tick();
                                    _apply(config.copyWith(enabled: value));
                                  },
                                ),
                                onTap: () {
                                  PaperHaptics.tick();
                                  _apply(
                                    config.copyWith(enabled: !config.enabled),
                                  );
                                },
                              ),
                              const WarmCardDivider(indent: 16, endIndent: 16),
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  13,
                                  16,
                                  16,
                                ),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Text(
                                      '呈现风格',
                                      style: theme.textTheme.titleSmall
                                          ?.copyWith(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w600,
                                            color: ink,
                                          ),
                                    ),
                                    const SizedBox(height: 10),
                                    WarmSegmentedControl<
                                      AmbientBackgroundStyle
                                    >(
                                      value: config.style,
                                      options: [
                                        for (final style
                                            in AmbientBackgroundStyle.values)
                                          WarmSegmentOption(
                                            key: ValueKey(
                                              'ambient-style-${style.name}',
                                            ),
                                            value: style,
                                            label: style.label,
                                          ),
                                      ],
                                      onChanged: (style) {
                                        PaperHaptics.tick();
                                        _apply(config.copyWith(style: style));
                                      },
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          child: Text(
                            '仅在今日、课表、校园与设置页轻盈呈现，自动避开底部导航栏区域；课表已设自定义图片时优先显示图片，系统开启「减弱动态效果」时自动静止省电。',
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontSize: 12.5,
                              height: 1.55,
                              color: dark
                                  ? colors.onSurfaceVariant
                                  : muted,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _AmbientPreviewCard extends StatelessWidget {
  const _AmbientPreviewCard({
    super.key,
    required this.config,
    required this.controller,
    required this.reducedMotion,
  });

  static const double _previewHeight = 240.0;
  static const double _dockZoneHeight = 46.0;
  static const BorderRadius _radius = BorderRadius.all(Radius.circular(22));
  static const RoundedSuperellipseBorder _shape = RoundedSuperellipseBorder(
    borderRadius: _radius,
  );

  final AmbientBackgroundConfig config;
  final AmbientKoiController controller;
  final bool reducedMotion;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final warm = isWarmToday(context);
    final reducedGlass = ReducedGlassScope.of(context);
    final ink = warm ? WarmPaper.ink : colors.onSurface;
    final muted = warm ? WarmPaper.inkMuted : colors.onSurfaceVariant;
    final cardAlpha = reducedGlass ? 0.93 : (dark ? 0.86 : 0.88);
    final sampleCardColor = colors.surfaceContainerLowest.withValues(
      alpha: config.enabled ? cardAlpha : 1.0,
    );
    final borderSide = dark
        ? const BorderSide(color: Color(0x1AFFFFFF), width: 0.8)
        : (warm
              ? const BorderSide(color: WarmPaper.hairline, width: 0.5)
              : BorderSide(
                  color: colors.outlineVariant.withValues(alpha: 0.60),
                  width: 0.5,
                ));

    return SizedBox(
      height: _previewHeight,
      child: DecoratedBox(
        decoration: ShapeDecoration(shape: _shape, color: colors.surface),
        child: DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: ShapeDecoration(
            shape: RoundedSuperellipseBorder(
              borderRadius: _radius,
              side: borderSide,
            ),
          ),
          child: ClipPath(
            clipper: const ShapeBorderClipper(shape: _shape),
            clipBehavior: Clip.antiAlias,
            child: Stack(
              fit: StackFit.expand,
              children: [
                // Physically isolated upper swimming area above the simulated
                // bottom navigation dock zone.
                Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  bottom: _dockZoneHeight,
                  child: GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onTapUp: config.enabled
                        ? (details) =>
                              controller.notifyTap(details.localPosition)
                        : null,
                    child: AnimatedOpacity(
                      opacity: config.enabled ? 1.0 : 0.40,
                      duration: reducedMotion
                          ? Duration.zero
                          : const Duration(milliseconds: 220),
                      child: RepaintBoundary(
                        child: AmbientKoiBackground(
                          key: const ValueKey('ambient-bg-preview-canvas'),
                          style: config.style,
                          enabled: config.enabled,
                          enableHeaderFade: false,
                          compactPreview: true,
                          controller: controller,
                        ),
                      ),
                    ),
                  ),
                ),
                // Top-left compact hint + top-right mock rice-paper card.
                Positioned(
                  left: 14,
                  top: 12,
                  child: IgnorePointer(
                    child: Text(
                      config.enabled ? '轻点画布可微扰游鱼' : '实时预览',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                        color: muted,
                      ),
                    ),
                  ),
                ),
                Positioned(
                  right: 14,
                  top: 12,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: ShapeDecoration(
                        color: sampleCardColor,
                        shape: RoundedSuperellipseBorder(
                          borderRadius: BorderRadius.circular(14),
                          side: borderSide,
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 7,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              CupertinoIcons.doc_text,
                              size: 13,
                              color: ink.withValues(alpha: 0.72),
                            ),
                            const SizedBox(width: 5),
                            Text(
                              '宣纸微透卡片',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: ink.withValues(alpha: 0.85),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                // Bottom simulated navigation dock exclusion zone.
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  height: _dockZoneHeight,
                  child: IgnorePointer(
                    child: Column(
                      children: [
                        Container(
                          height: 0.5,
                          color: dark
                              ? Colors.white.withValues(alpha: 0.10)
                              : ink.withValues(alpha: 0.10),
                        ),
                        Expanded(
                          child: Center(
                            child: DecoratedBox(
                              decoration: ShapeDecoration(
                                color: dark
                                    ? const Color(0x28FFFFFF)
                                    : const Color(0x99FCFBF8),
                                shape: StadiumBorder(
                                  side: BorderSide(
                                    color: dark
                                        ? const Color(0x24FFFFFF)
                                        : const Color(0x18181816),
                                    width: 0.6,
                                  ),
                                ),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 5,
                                ),
                                child: Text(
                                  '导航栏避让区（游鱼不进入）',
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w500,
                                    color: muted,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (!config.enabled)
                  IgnorePointer(
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: _dockZoneHeight),
                        child: DecoratedBox(
                          decoration: ShapeDecoration(
                            color: colors.surfaceContainerLowest.withValues(
                              alpha: 0.90,
                            ),
                            shape: StadiumBorder(side: borderSide),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 7,
                            ),
                            child: Text(
                              '已关闭 · 开启下方开关体验水墨游鱼',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: ink,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

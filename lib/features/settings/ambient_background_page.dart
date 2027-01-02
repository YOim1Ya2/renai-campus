import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';

import '../../core/ambient_background.dart';
import '../../core/app_state.dart';
import '../../core/ui/actions.dart';
import '../../core/ui/ambient_koi_background.dart';
import '../../core/ui/paper_haptics.dart';
import '../../core/ui/portal_widgets.dart';
import '../../core/ui/taut_bouncing_scroll_physics.dart';
import '../../core/ui/warm_grouped_card.dart';
import '../../core/ui/warm_ios_switch.dart';
import '../../core/ui/warm_scroll_edge_fade.dart';
import '../../core/ui/warm_segmented_control.dart';
import '../../theme/palette.dart';

/// Minimalist secondary settings screen for the ink-wash koi ambient
/// background: text-free live preview + master switch + texture style toggle.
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
    final warm = isWarmToday(context);
    final ink = warm ? WarmPaper.ink : colors.onSurface;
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
                                minHeight: 58,
                                haptic: false,
                                title: Text('水墨游鱼背景', style: rowTitleStyle),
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
  static const List<IconData> _dockIcons = <IconData>[
    CupertinoIcons.sun_max_fill,
    CupertinoIcons.calendar_today,
    CupertinoIcons.compass,
    CupertinoIcons.gear_alt,
  ];

  final AmbientBackgroundConfig config;
  final AmbientKoiController controller;
  final bool reducedMotion;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final warm = isWarmToday(context);
    final ink = warm ? WarmPaper.ink : colors.onSurface;
    final muted = warm ? WarmPaper.inkMuted : colors.onSurfaceVariant;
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
                // Physically isolated upper swimming area above the miniature
                // bottom navigation dock.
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
                      opacity: config.enabled ? 1.0 : 0.36,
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
                // Text-free miniature dock pill visually marking the bottom
                // navigation exclusion zone.
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  height: _dockZoneHeight,
                  child: IgnorePointer(
                    child: Center(
                      child: DecoratedBox(
                        decoration: ShapeDecoration(
                          color: dark
                              ? const Color(0x26FFFFFF)
                              : const Color(0xB8FCFBF8),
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
                            horizontal: 8,
                            vertical: 4,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              for (var i = 0; i < _dockIcons.length; i++)
                                Container(
                                  width: 28,
                                  height: 20,
                                  margin: const EdgeInsets.symmetric(
                                    horizontal: 2,
                                  ),
                                  decoration: i == 0
                                      ? ShapeDecoration(
                                          color: dark
                                              ? const Color(0x24FFFFFF)
                                              : ink.withValues(alpha: 0.08),
                                          shape: const StadiumBorder(),
                                        )
                                      : null,
                                  alignment: Alignment.center,
                                  child: Icon(
                                    _dockIcons[i],
                                    size: 13,
                                    color: i == 0
                                        ? ink.withValues(alpha: 0.85)
                                        : muted.withValues(alpha: 0.72),
                                  ),
                                ),
                            ],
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

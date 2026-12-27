import 'dart:async';
import 'dart:ui' show ImageFilter, lerpDouble;

import 'package:flutter/material.dart';

import '../../core/app_state.dart';
import '../../core/ui/paper_pressable.dart';
import '../../core/ui/reduced_glass.dart';
import '../../core/ui/warm_grouped_card.dart';
import '../../theme/palette.dart';

/// Displays the one-time first-login feature overview as a centered floating
/// liquid-glass card via [showGeneralDialog]. Persists dismissal immediately
/// regardless of how the dialog is closed (CTA button, backdrop tap, or system
/// back).
Future<void> showOnboardingOverviewSheet(
  BuildContext context,
  AppState state,
) async {
  final reduced = MediaQuery.disableAnimationsOf(context);
  try {
    await showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: '欢迎来到仁爱校园',
      barrierColor: Colors.transparent,
      transitionDuration: reduced
          ? Duration.zero
          : const Duration(milliseconds: 280),
      pageBuilder: (dialogContext, _, _) => const _OnboardingOverviewCard(),
      transitionBuilder: (dialogContext, animation, _, child) {
        final disableMotion = MediaQuery.disableAnimationsOf(dialogContext);
        final reducedGlass = ReducedGlassScope.of(dialogContext);
        final dark = Theme.of(dialogContext).brightness == Brightness.dark;
        final double t;
        if (disableMotion) {
          t = 1.0;
        } else if (animation.status == AnimationStatus.reverse) {
          t = Curves.easeInCubic.transform(animation.value);
        } else {
          t = Curves.easeOutCubic.transform(animation.value);
        }

        final scrimColor = dark
            ? const Color(0xFF000000).withValues(
                alpha: (reducedGlass ? 0.56 : 0.46) * t,
              )
            : const Color(0xFF181816).withValues(
                alpha: (reducedGlass ? 0.30 : 0.22) * t,
              );
        final sigma = 4.0 * t;
        final skipBackdropBlur = t <= 0.01 || disableMotion || reducedGlass;

        Widget backdrop = ColoredBox(color: scrimColor);
        if (!skipBackdropBlur) {
          backdrop = BackdropFilter(
            filter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
            child: backdrop,
          );
        }

        final scale = disableMotion ? 1.0 : lerpDouble(0.93, 1.0, t)!;
        final opacity = disableMotion ? 1.0 : t.clamp(0.0, 1.0);

        return Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                key: const ValueKey('onboarding-overview-backdrop'),
                excludeFromSemantics: true,
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  if (ModalRoute.isCurrentOf(dialogContext) == true) {
                    Navigator.of(dialogContext).pop();
                  }
                },
                child: backdrop,
              ),
            ),
            SafeArea(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 24,
                  ),
                  child: Opacity(
                    opacity: opacity,
                    child: Transform.scale(
                      scale: scale,
                      child: child,
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  } finally {
    unawaited(state.markOnboardingOverviewSeen());
  }
}

class _OnboardingOverviewCard extends StatelessWidget {
  const _OnboardingOverviewCard();

  static const _radius = 28.0;
  static const _blurSigma = 22.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final reducedGlass = ReducedGlassScope.of(context);
    final isNeutral = dark
        ? colors.primary.computeLuminance() > 0.70
        : colors.primary.computeLuminance() < 0.06;

    final ink = dark ? const Color(0xFFF5F4EF) : WarmPaper.ink;
    final muted = dark ? const Color(0xFF9E9B94) : WarmPaper.inkSecondary;

    final ctaBg = dark
        ? (isNeutral ? const Color(0xFF33322F) : colors.primary)
        : (isNeutral ? WarmPaper.ink : colors.primary);
    final ctaFg = dark
        ? (isNeutral ? const Color(0xFFF5F4EF) : colors.onPrimary)
        : (isNeutral ? WarmPaper.card : Colors.white);
    final ctaBorder = dark && isNeutral
        ? const BorderSide(color: Color(0x33FFFFFF), width: 1)
        : BorderSide.none;

    final items = [
      (
        icon: Icons.auto_awesome_rounded,
        bg: dark ? const Color(0x28F59E0B) : const Color(0xFFF9EFE0),
        fg: dark ? const Color(0xFFFBBF24) : const Color(0xFFB45309),
        title: '液态底栏与 7 套外观',
        body: '按住底栏可左右拖动折射切换，支持 7 套主题、三档深浅与光学冲击波。',
      ),
      (
        icon: Icons.calendar_view_week_rounded,
        bg: dark ? const Color(0x264ADE80) : WarmPaper.lessonBackground,
        fg: dark ? const Color(0xFF4ADE80) : WarmPaper.lesson,
        title: '课表直觉操作',
        body: '长按空白节次快速加课，点击课程支持单次调课，顶部可呼出 3D 滚轮切学期。',
      ),
      (
        icon: Icons.grid_view_rounded,
        bg: dark ? const Color(0x285B9BFF) : const Color(0xFFE7F0FD),
        fg: dark ? const Color(0xFF7DB2FF) : const Color(0xFF2563EB),
        title: '校园生活直达',
        body: '付款码、宿舍电费、用水码、快递取件与开屏跳过一站收齐。',
      ),
    ];

    final shape = RoundedSuperellipseBorder(
      borderRadius: BorderRadius.circular(_radius),
      side: BorderSide(
        color: dark
            ? const Color(0x1AFFFFFF)
            : (reducedGlass
                  ? const Color(0xFFE5E2D9)
                  : const Color(0xCCFFFFFF)),
        width: dark ? 0.8 : 1.0,
      ),
    );

    final innerContent = DecoratedBox(
      decoration: ShapeDecoration(
        color: reducedGlass
            ? (dark ? const Color(0xF71F1F1D) : const Color(0xF8FCFBF8))
            : null,
        gradient: reducedGlass
            ? null
            : (dark
                  ? const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0xE31F1F1D), Color(0xD6191917)],
                    )
                  : const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0xE0FCFBF8), Color(0xD0F6F3EC)],
                    )),
        shape: shape,
      ),
      child: SingleChildScrollView(
        physics: const ClampingScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(22, 24, 22, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '欢迎来到仁爱校园',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 20.5,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.3,
                color: ink,
              ),
            ),
            const SizedBox(height: 20),
            for (var i = 0; i < items.length; i++) ...[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  WarmIconBadge(
                    icon: items[i].icon,
                    background: items[i].bg,
                    foreground: items[i].fg,
                  ),
                  const SizedBox(width: 13),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          items[i].title,
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                            color: ink,
                            height: 1.25,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          items[i].body,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w400,
                            color: muted,
                            height: 1.45,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (i < items.length - 1) const SizedBox(height: 15),
            ],
            const SizedBox(height: 22),
            PaperPressable(
              key: const ValueKey('onboarding-overview-start'),
              weight: PressWeight.medium,
              borderRadius: BorderRadius.circular(14),
              onTap: () => Navigator.of(context).pop(),
              child: SizedBox(
                height: 48,
                child: DecoratedBox(
                  decoration: ShapeDecoration(
                    color: ctaBg,
                    shape: RoundedSuperellipseBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: ctaBorder,
                    ),
                  ),
                  child: Center(
                    child: Text(
                      '开始使用',
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600,
                        color: ctaFg,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );

    final clipShape = RoundedSuperellipseBorder(
      borderRadius: BorderRadius.circular(_radius),
    );

    return Semantics(
      container: true,
      scopesRoute: true,
      explicitChildNodes: true,
      namesRoute: true,
      label: '欢迎来到仁爱校园',
      child: Material(
        type: MaterialType.transparency,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 348),
          child: DecoratedBox(
            key: const ValueKey('onboarding-overview-card'),
            decoration: ShapeDecoration(
              shape: clipShape,
              shadows: [
                BoxShadow(
                  color: dark
                      ? const Color(0x5A000000)
                      : const Color(0x20181816),
                  blurRadius: 34,
                  offset: const Offset(0, 14),
                ),
              ],
            ),
            child: ClipPath(
              clipper: ShapeBorderClipper(shape: clipShape),
              child: reducedGlass
                  ? innerContent
                  : BackdropFilter(
                      filter: ImageFilter.blur(
                        sigmaX: _blurSigma,
                        sigmaY: _blurSigma,
                      ),
                      child: innerContent,
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

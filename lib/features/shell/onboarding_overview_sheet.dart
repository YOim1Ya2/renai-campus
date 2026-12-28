import 'dart:async';
import 'dart:ui' show ImageFilter, lerpDouble;

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';

import '../../core/app_state.dart';
import '../../core/ui/paper_haptics.dart';
import '../../core/ui/paper_pressable.dart';
import '../../core/ui/reduced_glass.dart';
import '../../core/ui/warm_grouped_card.dart';
import '../../core/ui/warm_paper_dialog.dart';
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
            ? const Color(0xFF000000)
                  .withValues(alpha: (reducedGlass ? 0.56 : 0.46) * t)
            : const Color(0xFF181816)
                  .withValues(alpha: (reducedGlass ? 0.30 : 0.22) * t);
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
                    child: Transform.scale(scale: scale, child: child),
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final isNeutral = dark
        ? colors.primary.computeLuminance() > 0.70
        : colors.primary.computeLuminance() < 0.06;

    final ink = dark
        ? WarmPaperFloatTokens.darkInk
        : WarmPaperFloatTokens.lightInk;
    final muted = dark
        ? WarmPaperFloatTokens.darkSecondary
        : WarmPaperFloatTokens.lightSecondary;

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
        icon: CupertinoIcons.bolt,
        bg: dark ? const Color(0x28F59E0B) : const Color(0xFFF9EFE0),
        fg: dark ? const Color(0xFFFBBF24) : const Color(0xFFB45309),
        title: '高频直达',
        body: '今日页顶部一键取用水码、查快递取件，课表与待考自动置顶。',
      ),
      (
        icon: CupertinoIcons.wifi_slash,
        bg: dark ? const Color(0x264ADE80) : WarmPaper.lessonBackground,
        fg: dark ? const Color(0xFF4ADE80) : WarmPaper.lesson,
        title: '离线随查',
        body: '已同步的课表、成绩与考试本地留存，教务登录过期也不影响日常看课。',
      ),
      (
        icon: CupertinoIcons.hand_raised,
        bg: dark ? const Color(0x285B9BFF) : const Color(0xFFE7F0FD),
        fg: dark ? const Color(0xFF7DB2FF) : const Color(0xFF2563EB),
        title: '可选无障碍辅助',
        body: '支持自动跳过开屏广告与快捷取链；完全在手机本地运行，不上传隐私，可随时在「设置」中按需开启或关闭。',
      ),
    ];

    final content = SingleChildScrollView(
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
                          fontSize: 12.8,
                          fontWeight: FontWeight.w400,
                          color: muted,
                          height: 1.48,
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
            borderRadius: BorderRadius.circular(15),
            haptic: false,
            onTap: () {
              PaperHaptics.confirm();
              Navigator.of(context).pop();
            },
            child: SizedBox(
              height: 50,
              child: DecoratedBox(
                decoration: ShapeDecoration(
                  color: ctaBg,
                  shape: RoundedSuperellipseBorder(
                    borderRadius: BorderRadius.circular(15),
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
          child: WarmPaperFloatSurface(
            key: const ValueKey('onboarding-overview-card'),
            radius: _radius,
            blurSigma: 22,
            child: content,
          ),
        ),
      ),
    );
  }
}

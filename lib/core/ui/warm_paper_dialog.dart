import 'dart:math' as math;
import 'dart:ui' show ImageFilter, lerpDouble;

import 'package:flutter/material.dart';

import '../../theme/palette.dart';
import 'paper_haptics.dart';
import 'paper_pressable.dart';
import 'reduced_glass.dart';

/// Shared neutral warm-paper tokens for floating dialogs, first-run overviews
/// and non-blocking hints. Dark neutral palettes (including mono) use the same
/// deep charcoal so no bright surface collides with the dark shell.
abstract final class WarmPaperFloatTokens {
  /// Normal light surface: one clean translucent warm-white fill, no gradient.
  static const Color light = Color(0xF5FFFFFE);
  /// Legacy names retained for source compatibility; both map to [light].
  static const Color lightTop = light;
  static const Color lightBottom = light;
  static const Color darkTop = Color(0xF21F1F1D);
  static const Color darkBottom = Color(0xED1B1B19);

  /// Opacity is raised when the user turns off live glass transparency.
  static const Color lightReduced = Color(0xFFFFFEFC);
  static const Color darkReduced = Color(0xFF1F1F1D);

  static const Color lightInk = WarmPaper.ink;
  static const Color darkInk = Color(0xFFF5F4EF);
  static const Color lightSecondary = WarmPaper.inkSecondary;
  static const Color darkSecondary = Color(0xFFD0CCC2);
}

/// High-translucency warm paper floating surface with a fine hairline rim.
///
/// Light mode uses a single translucent warm-white face instead of a vertical
/// gradient, with a quiet solid hairline and a restrained shadow. Dark mode
/// keeps the warm-charcoal gradient. When [ReducedGlassScope.reduced] is on,
/// live [BackdropFilter] blur is skipped and the paper becomes opaque. Callers
/// keep ownership of their own outer size, semantics and padding.
class WarmPaperFloatSurface extends StatelessWidget {
  const WarmPaperFloatSurface({
    super.key,
    required this.child,
    this.radius = 28,
    this.blurSigma = 22,
    this.shadowBlur = 34,
    this.shadowOffset = const Offset(0, 14),
  });

  final Widget child;
  final double radius;
  final double blurSigma;
  final double shadowBlur;
  final Offset shadowOffset;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final reducedGlass = ReducedGlassScope.of(context);
    final shape = RoundedSuperellipseBorder(
      borderRadius: BorderRadius.circular(radius),
    );
    final fill = dark
        ? (reducedGlass ? WarmPaperFloatTokens.darkReduced : null)
        : (reducedGlass
              ? WarmPaperFloatTokens.lightReduced
              : WarmPaperFloatTokens.light);
    final gradient = dark && !reducedGlass
        ? const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              WarmPaperFloatTokens.darkTop,
              WarmPaperFloatTokens.darkBottom,
            ],
          )
        : null;

    final paper = DecoratedBox(
      decoration: ShapeDecoration(
        color: fill,
        gradient: gradient,
        shape: shape,
      ),
      child: child,
    );
    final clippedPaper = ClipPath(
      clipper: ShapeBorderClipper(shape: shape),
      child: reducedGlass
          ? paper
          : BackdropFilter(
              filter: ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
              child: paper,
            ),
    );

    return DecoratedBox(
      decoration: ShapeDecoration(
        shape: shape,
        shadows: [
          BoxShadow(
            color: dark ? const Color(0x66000000) : const Color(0x12181816),
            blurRadius: dark ? shadowBlur : shadowBlur * 0.7,
            offset: dark
                ? shadowOffset
                : Offset(shadowOffset.dx * 0.7, shadowOffset.dy * 0.7),
          ),
        ],
      ),
      child: CustomPaint(
        foregroundPainter: _WarmPaperRimPainter(radius: radius, dark: dark),
        child: clippedPaper,
      ),
    );
  }
}

class _WarmPaperRimPainter extends CustomPainter {
  const _WarmPaperRimPainter({required this.radius, required this.dark});

  final double radius;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0.8 || size.height <= 0.8) return;
    final stroke = dark ? 0.8 : 0.6;
    final half = stroke / 2;
    final rect = Rect.fromLTWH(
      half,
      half,
      size.width - stroke,
      size.height - stroke,
    );
    final shape = RoundedSuperellipseBorder(
      borderRadius: BorderRadius.circular(math.max(0, radius - half)),
    );
    final path = shape.getOuterPath(rect, textDirection: TextDirection.ltr);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    if (dark) {
      paint.shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: const [Color(0x3DFFFFFF), Color(0x24FFFFFF), Color(0x14FFFFFF)],
        stops: const [0.0, 0.16, 1.0],
      ).createShader(rect);
    } else {
      paint.color = const Color(0xFFE0DDD4).withValues(alpha: 0.72);
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_WarmPaperRimPainter oldDelegate) =>
      oldDelegate.radius != radius || oldDelegate.dark != dark;
}

enum WarmConfirmTone { neutral, destructive }

const _confirmEnterDuration = Duration(milliseconds: 220);

/// Unified warm-paper second confirmation used by settings destructive actions
/// and by an active refresh that reports an expired portal session.
Future<bool> showWarmPaperConfirmDialog({
  required BuildContext context,
  required String title,
  required String message,
  required String cancelLabel,
  required String confirmLabel,
  WarmConfirmTone tone = WarmConfirmTone.neutral,
  bool barrierDismissible = true,
  String barrierLabel = '关闭确认弹窗',
  Key? cardKey,
  Key? cancelKey,
  Key? confirmKey,
  String? semanticLabel,
}) async {
  final reduced = MediaQuery.disableAnimationsOf(context);
  final result = await showGeneralDialog<bool>(
    context: context,
    barrierDismissible: barrierDismissible,
    barrierLabel: barrierLabel,
    barrierColor: Colors.transparent,
    transitionDuration: reduced ? Duration.zero : _confirmEnterDuration,
    pageBuilder: (dialogContext, _, _) => _WarmPaperConfirmCard(
      title: title,
      message: message,
      cancelLabel: cancelLabel,
      confirmLabel: confirmLabel,
      tone: tone,
      cardKey: cardKey,
      cancelKey: cancelKey,
      confirmKey: confirmKey,
      semanticLabel: semanticLabel ?? title,
    ),
    transitionBuilder: (dialogContext, animation, _, child) {
      final disableMotion =
          reduced || MediaQuery.disableAnimationsOf(dialogContext);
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
      final skipBlur = disableMotion || reducedGlass || t <= 0.01;
      Widget backdrop = ColoredBox(color: scrimColor);
      if (!skipBlur) {
        backdrop = BackdropFilter(
          filter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
          child: backdrop,
        );
      }

      final scale = disableMotion ? 1.0 : lerpDouble(0.95, 1.0, t)!;
      final opacity = disableMotion ? 1.0 : t.clamp(0.0, 1.0);
      return Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              excludeFromSemantics: true,
              behavior: HitTestBehavior.opaque,
              onTap: barrierDismissible
                  ? () {
                      if (ModalRoute.isCurrentOf(dialogContext) == true) {
                        Navigator.of(dialogContext).pop(false);
                      }
                    }
                  : null,
              child: backdrop,
            ),
          ),
          SafeArea(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 22,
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
  return result == true;
}

class _WarmPaperConfirmCard extends StatelessWidget {
  const _WarmPaperConfirmCard({
    required this.title,
    required this.message,
    required this.cancelLabel,
    required this.confirmLabel,
    required this.tone,
    required this.cardKey,
    required this.cancelKey,
    required this.confirmKey,
    required this.semanticLabel,
  });

  final String title;
  final String message;
  final String cancelLabel;
  final String confirmLabel;
  final WarmConfirmTone tone;
  final Key? cardKey;
  final Key? cancelKey;
  final Key? confirmKey;
  final String semanticLabel;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final ink = dark
        ? WarmPaperFloatTokens.darkInk
        : WarmPaperFloatTokens.lightInk;
    final secondary = dark
        ? WarmPaperFloatTokens.darkSecondary
        : WarmPaperFloatTokens.lightSecondary;

    return Semantics(
      container: true,
      scopesRoute: true,
      explicitChildNodes: true,
      namesRoute: true,
      label: semanticLabel,
      child: Material(
        type: MaterialType.transparency,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: WarmPaperFloatSurface(
            key: cardKey,
            radius: 28,
            blurSigma: 22,
            child: SingleChildScrollView(
              physics: const ClampingScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(24, 26, 24, 22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 20.5,
                      fontWeight: FontWeight.w700,
                      height: 1.3,
                      letterSpacing: -0.25,
                      color: ink,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    message,
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w400,
                      height: 1.6,
                      color: secondary,
                    ),
                  ),
                  const SizedBox(height: 24),
                  Row(
                    children: [
                      Expanded(
                        child: _WarmConfirmButton(
                          key: cancelKey,
                          label: cancelLabel,
                          role: _WarmConfirmButtonRole.cancel,
                          dark: dark,
                          onPressed: () => Navigator.of(context).pop(false),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _WarmConfirmButton(
                          key: confirmKey,
                          label: confirmLabel,
                          role: tone == WarmConfirmTone.destructive
                              ? _WarmConfirmButtonRole.danger
                              : _WarmConfirmButtonRole.primary,
                          dark: dark,
                          onPressed: () => Navigator.of(context).pop(true),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

enum _WarmConfirmButtonRole { cancel, primary, danger }

class _WarmConfirmButton extends StatelessWidget {
  const _WarmConfirmButton({
    super.key,
    required this.label,
    required this.role,
    required this.dark,
    required this.onPressed,
  });

  final String label;
  final _WarmConfirmButtonRole role;
  final bool dark;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final Color background;
    final Color foreground;
    final Color border;
    switch (role) {
      case _WarmConfirmButtonRole.cancel:
        background = dark ? const Color(0xFF2C2B28) : const Color(0xFFEFECE5);
        foreground = dark
            ? const Color(0xFFE4E0D8)
            : WarmPaperFloatTokens.lightSecondary;
        border = dark ? const Color(0x1FFFFFFF) : WarmPaper.hairline;
      case _WarmConfirmButtonRole.primary:
        background = dark
            ? const Color(0xFFE8E2D6)
            : WarmPaperFloatTokens.lightInk;
        foreground = dark ? const Color(0xFF201F1B) : const Color(0xFFFCFBF8);
        border = dark ? const Color(0x33FFFFFF) : Colors.transparent;
      case _WarmConfirmButtonRole.danger:
        final danger = dark ? const Color(0xFFFFB4AB) : const Color(0xFFA52E2A);
        background = Color.alphaBlend(
          danger.withValues(alpha: dark ? 0.16 : 0.08),
          dark
              ? WarmPaperFloatTokens.darkReduced
              : WarmPaperFloatTokens.lightReduced,
        );
        foreground = danger;
        border = danger.withValues(alpha: dark ? 0.32 : 0.20);
    }

    return Semantics(
      button: true,
      label: label,
      child: PaperPressable(
        weight: PressWeight.medium,
        borderRadius: BorderRadius.circular(15),
        haptic: false,
        onTap: () {
          if (role == _WarmConfirmButtonRole.cancel) {
            PaperHaptics.tick();
          } else {
            PaperHaptics.confirm();
          }
          onPressed();
        },
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: DecoratedBox(
            decoration: ShapeDecoration(
              color: background,
              shape: RoundedSuperellipseBorder(
                borderRadius: BorderRadius.circular(15),
                side: BorderSide(color: border, width: 0.8),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 13),
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      height: 1.2,
                      color: foreground,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Active-refresh-only confirmation card. Passive expiry never calls this.
Future<bool> showPortalExpiredConfirmCard(BuildContext context) {
  return showWarmPaperConfirmDialog(
    context: context,
    title: '教务登录已过期',
    message: '需要重新登录正方教务系统，才能拉取最新课表与成绩。',
    cancelLabel: '稍后再说',
    confirmLabel: '去重新登录',
    barrierDismissible: false,
    barrierLabel: '教务登录已过期',
    semanticLabel: '教务登录已过期',
    cardKey: const ValueKey('portal-expired-confirm-card'),
    cancelKey: const ValueKey('portal-expired-later'),
    confirmKey: const ValueKey('portal-expired-relogin'),
  );
}

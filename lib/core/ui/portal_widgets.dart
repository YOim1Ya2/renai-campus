import 'dart:ui' show ImageFilter;

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';

import '../../data/tjrac_api.dart';
import '../../theme/palette.dart';
import '../app_state.dart';
import 'actions.dart';
import 'ambient_surface_scope.dart';
import 'dot_matrix_loader.dart';
import 'paper_haptics.dart';
import 'paper_pressable.dart';
import 'reduced_glass.dart';

part 'today_card.dart';

class PortalPageHeader extends StatelessWidget {
  const PortalPageHeader({
    super.key,
    required this.title,
    required this.state,
    required this.refresh,
    this.refreshSuccess = '已刷新',
    this.subtitle,
    this.subtitleAccessory,
    this.alignRefreshToTitle = false,
  });
  final bool alignRefreshToTitle;
  final String title;
  final String? subtitle;
  final Widget? subtitleAccessory;
  final AppState state;
  final Future<void> Function() refresh;
  final String refreshSuccess;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final warm = isWarmToday(context);
    final titleStyle = theme.textTheme.headlineSmall?.copyWith(
      fontSize: 32,
      fontWeight: FontWeight.w700,
      height: 1.15,
      letterSpacing: -0.8,
      color: warm ? WarmPaper.ink : colors.onSurface,
    );
    final subtitleStyle = theme.textTheme.bodySmall?.copyWith(
      fontSize: 13,
      fontWeight: FontWeight.w500,
      height: 1.25,
      color: warm ? WarmPaper.inkSecondary : colors.onSurfaceVariant,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return Padding(
      // Right 16px + 4px transparent margin inside the 48px hit box aligns
      // the 40px circular glass button's visual edge with the 20px content margin.
      padding: const EdgeInsets.fromLTRB(20, 16, 16, 8),
      child: Row(
        crossAxisAlignment: alignRefreshToTitle
            ? CrossAxisAlignment.center
            : CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(title, style: titleStyle),
                if (subtitle != null) ...[
                  const SizedBox(height: 4),
                  Text(subtitle!, style: subtitleStyle),
                ],
                if (subtitleAccessory != null) ...[
                  const SizedBox(height: 4),
                  subtitleAccessory!,
                ],
              ],
            ),
          ),
          const SizedBox(width: 12),
          GlassRefreshButton(
            key: ValueKey('refresh-$title'),
            busy: state.busy,
            onTap: () {
              PaperHaptics.tap();
              runPortalAction(context, state, refresh, success: refreshSuccess);
            },
          ),
        ],
      ),
    );
  }
}

class GlassRefreshButton extends StatelessWidget {
  const GlassRefreshButton({
    super.key,
    required this.busy,
    required this.onTap,
  });

  static const _visualSize = 40.0;
  static const _hitSize = 48.0;

  final bool busy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final warm = isWarmToday(context);
    final reduced = MediaQuery.disableAnimationsOf(context);
    final reducedGlass = ReducedGlassScope.of(context);
    final iconColor = warm ? WarmPaper.ink : colors.onSurface;
    final glassGradient = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: dark
          ? const [Color(0x70262624), Color(0x521E1E1C)]
          : const [Color(0xB0FCFBF8), Color(0x80FCFBF8)],
    );

    final innerCircle = CustomPaint(
      foregroundPainter: _GlassCircleRimPainter(dark: dark),
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: reducedGlass
              ? (dark ? const Color(0xEB222220) : const Color(0xF2FCFBF8))
              : null,
          gradient: reducedGlass ? null : glassGradient,
        ),
        child: Center(
          child: AnimatedSwitcher(
            duration: reduced
                ? Duration.zero
                : const Duration(milliseconds: 220),
            switchInCurve: Curves.easeOutBack,
            switchOutCurve: Curves.easeInCubic,
            transitionBuilder: (child, animation) => FadeTransition(
              opacity: animation,
              child: ScaleTransition(
                scale: Tween<double>(begin: 0.72, end: 1.0).animate(animation),
                child: child,
              ),
            ),
            child: busy
                ? DotMatrixLoader(
                    key: const ValueKey('refresh-loader'),
                    size: 16,
                    color: iconColor,
                  )
                : Icon(
                    CupertinoIcons.arrow_clockwise,
                    key: const ValueKey('refresh-icon'),
                    size: 20,
                    color: iconColor,
                  ),
          ),
        ),
      ),
    );

    final circle = SizedBox.square(
      dimension: _visualSize,
      child: Stack(
        fit: StackFit.expand,
        clipBehavior: Clip.none,
        children: [
          RepaintBoundary(
            child: IgnorePointer(
              child: CustomPaint(
                painter: _GlassCircleShadowPainter(dark: dark),
              ),
            ),
          ),
          ClipOval(
            child: reducedGlass
                ? innerCircle
                : BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                    child: innerCircle,
                  ),
          ),
        ],
      ),
    );

    return Tooltip(
      message: '刷新',
      child: Semantics(
        button: true,
        enabled: !busy,
        label: '刷新',
        excludeSemantics: true,
        child: PaperPressable(
          weight: PressWeight.light,
          borderRadius: BorderRadius.circular(_hitSize / 2),
          haptic: false,
          onTap: busy ? null : onTap,
          child: SizedBox.square(
            dimension: _hitSize,
            child: Center(child: circle),
          ),
        ),
      ),
    );
  }
}

class _GlassCircleShadowPainter extends CustomPainter {
  const _GlassCircleShadowPainter({required this.dark});
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final inner = Path()..addOval(rect);
    final outer = Path()..addRect(rect.inflate(20));
    final cutout = Path.combine(PathOperation.difference, outer, inner);
    canvas.save();
    canvas.clipPath(cutout);
    canvas.drawOval(
      rect.shift(const Offset(0, 3)),
      Paint()
        ..color = dark ? const Color(0x47000000) : const Color(0x14181816)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5.5),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_GlassCircleShadowPainter oldDelegate) =>
      dark != oldDelegate.dark;
}

class _GlassCircleRimPainter extends CustomPainter {
  const _GlassCircleRimPainter({required this.dark});
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawOval(
      rect.deflate(0.45),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.9
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: dark
              ? const [Color(0x52FFFFFF), Color(0x1EFFFFFF), Color(0x10FFFFFF)]
              : const [Color(0xE6FFFFFF), Color(0x38FFFFFF), Color(0x14181816)],
          stops: const [0.0, 0.5, 1.0],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_GlassCircleRimPainter oldDelegate) =>
      dark != oldDelegate.dark;
}

class NoticeBanner extends StatelessWidget {
  const NoticeBanner({
    super.key,
    required this.text,
    this.margin = const EdgeInsets.fromLTRB(20, 4, 20, 8),
  });

  final String text;
  final EdgeInsetsGeometry margin;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final warm = isWarmToday(context);
    final background = dark
        ? colors.surfaceContainerLowest
        : (warm
              ? const Color(0xFFF3EFE6)
              : Color.lerp(colors.surface, colors.onSurface, 0.04)!);
    final borderColor = dark
        ? const Color(0x1AFFFFFF)
        : (warm
              ? WarmPaper.hairline
              : colors.outlineVariant.withValues(alpha: 0.72));
    final iconColor = dark
        ? const Color(0xFFE5C494)
        : (warm ? const Color(0xFF8C5E2A) : colors.onSurfaceVariant);
    final textColor = warm ? WarmPaper.inkSecondary : colors.onSurfaceVariant;

    return Padding(
      padding: margin,
      child: DecoratedBox(
        decoration: ShapeDecoration(
          color: background,
          shape: RoundedSuperellipseBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: borderColor, width: 0.85),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9.5),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 1.5),
                child: Icon(
                  CupertinoIcons.info_circle,
                  size: 16,
                  color: iconColor,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  text,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                    height: 1.38,
                    color: textColor,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class LoginHint extends StatelessWidget {
  const LoginHint({super.key, required this.state, this.message = '登录教务后即可查看'});
  final AppState state;
  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final warm = isWarmToday(context);
    final isDarkNeutral =
        dark && HSLColor.fromColor(colors.primary).saturation < 0.15;

    final badgeBg = dark
        ? Colors.white.withValues(alpha: 0.06)
        : (warm
              ? WarmPaper.groove
              : colors.surfaceContainerHighest.withValues(alpha: 0.75));
    final badgeBorder = dark
        ? const Color(0x16FFFFFF)
        : (warm
              ? WarmPaper.hairline
              : colors.outlineVariant.withValues(alpha: 0.6));
    final iconColor = dark
        ? colors.onSurfaceVariant
        : (warm ? WarmPaper.inkSecondary : colors.primary);
    final textColor = warm ? WarmPaper.inkSecondary : colors.onSurfaceVariant;

    final Color buttonBg;
    final Color buttonFg;
    final BorderSide buttonSide;
    if (dark) {
      if (isDarkNeutral) {
        buttonBg = const Color(0xFF2B2B29);
        buttonFg = colors.onSurface;
        buttonSide = const BorderSide(color: Color(0x2BFFFFFF), width: 0.9);
      } else {
        buttonBg = Color.alphaBlend(
          colors.primary.withValues(alpha: 0.2),
          colors.surfaceContainerLowest,
        );
        buttonFg = colors.primary;
        buttonSide = BorderSide(
          color: colors.primary.withValues(alpha: 0.34),
          width: 0.9,
        );
      }
    } else {
      buttonBg = warm ? WarmPaper.ink : colors.primary;
      buttonFg = warm ? WarmPaper.card : colors.onPrimary;
      buttonSide = BorderSide.none;
    }

    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox.square(
              dimension: 54,
              child: DecoratedBox(
                decoration: ShapeDecoration(
                  color: badgeBg,
                  shape: RoundedSuperellipseBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: BorderSide(color: badgeBorder, width: 0.85),
                  ),
                ),
                child: Icon(CupertinoIcons.book, size: 26, color: iconColor),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontSize: 14,
                height: 1.45,
                color: textColor,
              ),
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              key: const ValueKey('login-button'),
              style: FilledButton.styleFrom(
                backgroundColor: buttonBg,
                foregroundColor: buttonFg,
                elevation: 0,
                minimumSize: const Size(0, 44),
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 10,
                ),
                shape: RoundedSuperellipseBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: buttonSide,
                ),
                textStyle: theme.textTheme.labelLarge?.copyWith(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              onPressed: () {
                PaperHaptics.tap();
                openPortalLogin(context, state);
              },
              icon: const Icon(CupertinoIcons.arrow_right_circle, size: 18),
              label: const Text('登录教务'),
            ),
          ],
        ),
      ),
    );
  }
}

class EmptyHint extends StatelessWidget {
  const EmptyHint({
    super.key,
    required this.icon,
    required this.title,
    this.detail,
  });
  final IconData icon;
  final String title;
  final String? detail;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final warm = isWarmToday(context);
    final badgeBg = dark
        ? Colors.white.withValues(alpha: 0.06)
        : (warm
              ? WarmPaper.groove
              : colors.surfaceContainerHighest.withValues(alpha: 0.72));
    final badgeBorder = dark
        ? const Color(0x16FFFFFF)
        : (warm
              ? WarmPaper.hairline
              : colors.outlineVariant.withValues(alpha: 0.55));
    final titleColor = warm ? WarmPaper.ink : colors.onSurface;
    final detailColor = warm ? WarmPaper.inkMuted : colors.onSurfaceVariant;

    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox.square(
              dimension: 50,
              child: DecoratedBox(
                decoration: ShapeDecoration(
                  color: badgeBg,
                  shape: RoundedSuperellipseBorder(
                    borderRadius: BorderRadius.circular(15),
                    side: BorderSide(color: badgeBorder, width: 0.85),
                  ),
                ),
                child: Icon(icon, size: 24, color: detailColor),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              title,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium?.copyWith(
                fontSize: 15.5,
                fontWeight: FontWeight.w600,
                color: titleColor,
              ),
            ),
            if (detail != null && detail!.trim().isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                detail!,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontSize: 13,
                  height: 1.42,
                  color: detailColor,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

String cachedHint(DateTime? time) {
  if (time == null) return '';
  String two(int n) => n.toString().padLeft(2, '0');
  return '缓存于 ${time.year}-${two(time.month)}-${two(time.day)} ${two(time.hour)}:${two(time.minute)}';
}

typedef PortalExpired = ScheduleSessionExpiredException;

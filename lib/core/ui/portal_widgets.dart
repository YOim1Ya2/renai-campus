import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../../data/tjrac_api.dart';
import '../../theme/palette.dart';
import '../app_state.dart';
import 'actions.dart';
import 'dot_matrix_loader.dart';
import 'paper_haptics.dart';
import 'paper_pressable.dart';

part 'today_card.dart';

class PortalPageHeader extends StatelessWidget {
  const PortalPageHeader({
    super.key,
    required this.title,
    required this.state,
    required this.refresh,
    this.subtitle,
    this.alignRefreshToTitle = false,
  });
  final bool alignRefreshToTitle;
  final String title;
  final String? subtitle;
  final AppState state;
  final Future<void> Function() refresh;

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
              ],
            ),
          ),
          const SizedBox(width: 12),
          _GlassRefreshButton(
            buttonKey: ValueKey('refresh-$title'),
            busy: state.busy,
            onTap: () {
              PaperHaptics.tap();
              runPortalAction(context, state, refresh);
            },
          ),
        ],
      ),
    );
  }
}

class _GlassRefreshButton extends StatelessWidget {
  const _GlassRefreshButton({
    required this.buttonKey,
    required this.busy,
    required this.onTap,
  });

  static const _visualSize = 40.0;
  static const _hitSize = 48.0;

  final Key buttonKey;
  final bool busy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final warm = isWarmToday(context);
    final reduced = MediaQuery.disableAnimationsOf(context);
    final iconColor = warm ? WarmPaper.ink : colors.onSurface;
    final glassGradient = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: dark
          ? const [Color(0x70262624), Color(0x521E1E1C)]
          : const [Color(0xB0FCFBF8), Color(0x80FCFBF8)],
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
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
              child: CustomPaint(
                foregroundPainter: _GlassCircleRimPainter(dark: dark),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: glassGradient,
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
                          scale: Tween<double>(begin: 0.72, end: 1.0)
                              .animate(animation),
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
                              Icons.refresh_rounded,
                              key: const ValueKey('refresh-icon'),
                              size: 20,
                              color: iconColor,
                            ),
                    ),
                  ),
                ),
              ),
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
          key: buttonKey,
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
              ? const [
                  Color(0x52FFFFFF),
                  Color(0x1EFFFFFF),
                  Color(0x10FFFFFF),
                ]
              : const [
                  Color(0xE6FFFFFF),
                  Color(0x38FFFFFF),
                  Color(0x14181816),
                ],
          stops: const [0.0, 0.5, 1.0],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_GlassCircleRimPainter oldDelegate) =>
      dark != oldDelegate.dark;
}

class NoticeBanner extends StatelessWidget {
  const NoticeBanner({super.key, required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.fromLTRB(20, 4, 20, 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(color: colors.secondaryContainer, borderRadius: BorderRadius.circular(14)),
      child: Row(
        children: [
          Icon(Icons.info_outline_rounded, size: 18, color: colors.onSecondaryContainer),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: TextStyle(color: colors.onSecondaryContainer))),
        ],
      ),
    );
  }
}

class LoginHint extends StatelessWidget {
  const LoginHint({super.key, required this.state, this.message = '登录教务后即可查看'});
  final AppState state;
  final String message;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.school_outlined, size: 48, color: Theme.of(context).colorScheme.primary),
          const SizedBox(height: 12),
          Text(message, textAlign: TextAlign.center),
          const SizedBox(height: 16),
          FilledButton.icon(
            key: const ValueKey('login-button'),
            onPressed: () => openPortalLogin(context, state),
            icon: const Icon(Icons.login_rounded),
            label: const Text('登录教务'),
          ),
        ],
      ),
    ),
  );
}

class EmptyHint extends StatelessWidget {
  const EmptyHint({super.key, required this.icon, required this.title, this.detail});
  final IconData icon;
  final String title;
  final String? detail;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 44, color: Theme.of(context).colorScheme.outline),
          const SizedBox(height: 10),
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          if (detail != null) ...[const SizedBox(height: 6), Text(detail!, textAlign: TextAlign.center)],
        ],
      ),
    ),
  );
}

String cachedHint(DateTime? time) {
  if (time == null) return '';
  String two(int n) => n.toString().padLeft(2, '0');
  return '缓存于 ${time.year}-${two(time.month)}-${two(time.day)} ${two(time.hour)}:${two(time.minute)}';
}

typedef PortalExpired = ScheduleSessionExpiredException;

import 'package:flutter/material.dart';

import '../../theme/palette.dart';
import 'paper_haptics.dart';
import 'paper_pressable.dart';
import 'portal_widgets.dart';

/// Shared page title typography matching TodayScreen and CampusScreen.
TextStyle? warmPageTitleStyle(BuildContext context) {
  final theme = Theme.of(context);
  final colors = theme.colorScheme;
  final warm = isWarmToday(context);
  return theme.textTheme.headlineSmall?.copyWith(
    fontSize: 32,
    fontWeight: FontWeight.w700,
    height: 1.15,
    letterSpacing: -0.8,
    color: warm ? WarmPaper.ink : colors.onSurface,
  );
}

/// Shared grouped section heading typography matching TodayScreen and CampusScreen.
TextStyle? warmSectionTitleStyle(BuildContext context) {
  final theme = Theme.of(context);
  final colors = theme.colorScheme;
  final warm = isWarmToday(context);
  return theme.textTheme.labelMedium?.copyWith(
    fontSize: 14.5,
    fontWeight: FontWeight.w600,
    letterSpacing: 0.2,
    color: warm ? WarmPaper.inkSecondary : colors.onSurfaceVariant,
  );
}

/// Subtle hairline divider color inside grouped cards.
Color warmCardDividerColor(BuildContext context) {
  final colors = Theme.of(context).colorScheme;
  final dark = colors.brightness == Brightness.dark;
  final warm = isWarmToday(context);
  if (dark) return Colors.white.withValues(alpha: 0.08);
  if (warm) return WarmPaper.border.withValues(alpha: 0.72);
  return colors.outlineVariant.withValues(alpha: 0.65);
}

/// Continuous superellipse grouped card matching TodayCard and CampusScreen.
class WarmGroupedCard extends StatelessWidget {
  const WarmGroupedCard({
    super.key,
    required this.child,
  });

  final Widget child;

  static const BorderRadius _radius = BorderRadius.all(Radius.circular(22));
  static const RoundedSuperellipseBorder _shape = RoundedSuperellipseBorder(
    borderRadius: _radius,
  );

  /// Shared background decoration matching [WarmGroupedCard], reusable for
  /// `DecoratedSliver` grouped cards that back lazy `SliverList.builder` rows.
  static ShapeDecoration backgroundDecoration(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final warm = isWarmToday(context);
    return warm
        ? const ShapeDecoration(
            shape: _shape,
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFFFFFEFC), Color(0xFFFAF7F0)],
            ),
            shadows: [
              BoxShadow(
                color: Color(0x0B181816),
                blurRadius: 14,
                offset: Offset(0, 4),
              ),
              BoxShadow(
                color: Color(0x06181816),
                blurRadius: 2,
                offset: Offset(0, 1),
              ),
            ],
          )
        : ShapeDecoration(
            shape: _shape,
            color: colors.surfaceContainerLowest,
            shadows: dark
                ? null
                : [
                    BoxShadow(
                      color: colors.shadow.withValues(alpha: 0.08),
                      blurRadius: 12,
                      offset: const Offset(0, 3),
                    ),
                  ],
          );
  }

  /// Shared foreground hairline border matching [WarmGroupedCard].
  static ShapeDecoration foregroundDecoration(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final warm = isWarmToday(context);
    final BorderSide side;
    if (warm) {
      side = const BorderSide(color: WarmPaper.hairline, width: 0.9);
    } else if (dark) {
      side = const BorderSide(color: Color(0x1AFFFFFF), width: 0.8);
    } else {
      side = BorderSide(
        color: colors.outlineVariant.withValues(alpha: 0.7),
        width: 0.85,
      );
    }
    return ShapeDecoration(
      shape: RoundedSuperellipseBorder(
        borderRadius: _radius,
        side: side,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: backgroundDecoration(context),
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: foregroundDecoration(context),
        child: Material(
          type: MaterialType.transparency,
          shape: _shape,
          clipBehavior: Clip.antiAlias,
          child: child,
        ),
      ),
    );
  }
}

/// Hairline separator between rows inside a [WarmGroupedCard].
class WarmCardDivider extends StatelessWidget {
  const WarmCardDivider({
    super.key,
    this.indent = 68,
    this.endIndent = 16,
  });

  final double indent;
  final double endIndent;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 0.5,
      margin: EdgeInsets.only(left: indent, right: endIndent),
      color: warmCardDividerColor(context),
    );
  }
}

/// Muted right-pointing navigation chevron aligned with CampusScreen.
class WarmChevron extends StatelessWidget {
  const WarmChevron({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final warm = isWarmToday(context);
    return Icon(
      Icons.chevron_right_rounded,
      size: 17,
      color: dark
          ? colors.onSurfaceVariant.withValues(alpha: 0.35)
          : (warm
                ? WarmPaper.inkMuted.withValues(alpha: 0.38)
                : colors.onSurfaceVariant.withValues(alpha: 0.38)),
    );
  }
}

/// Borderless soft-tinted superellipse icon badge (38×38, r=10).
class WarmIconBadge extends StatelessWidget {
  const WarmIconBadge({
    super.key,
    required this.icon,
    required this.background,
    required this.foreground,
    this.size = 38,
    this.radius = 10,
    this.iconSize = 19,
  });

  final IconData icon;
  final Color background;
  final Color foreground;
  final double size;
  final double radius;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: DecoratedBox(
        decoration: ShapeDecoration(
          color: background,
          shape: RoundedSuperellipseBorder(
            borderRadius: BorderRadius.circular(radius),
          ),
        ),
        child: Center(
          child: Icon(icon, size: iconSize, color: foreground),
        ),
      ),
    );
  }
}

/// Pressable row for grouped cards with subtle background highlight and
/// micro-scale press feedback matching CampusScreen rows.
class WarmGroupRow extends StatefulWidget {
  const WarmGroupRow({
    super.key,
    this.leading,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
    this.haptic = true,
    this.minHeight = 64,
    this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
  });

  final Widget? leading;
  final Widget title;
  final Widget? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool haptic;
  final double minHeight;
  final EdgeInsetsGeometry padding;

  @override
  State<WarmGroupRow> createState() => _WarmGroupRowState();
}

class _WarmGroupRowState extends State<WarmGroupRow> {
  bool _pressed = false;

  bool get _interactive => widget.onTap != null;

  void _setPressed(bool value) {
    if (_pressed != value && mounted) {
      setState(() => _pressed = value);
    }
  }

  void _handleTap() {
    if (widget.haptic) PaperHaptics.tap();
    widget.onTap?.call();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final reduced = MediaQuery.disableAnimationsOf(context);
    final highlightColor = dark
        ? const Color(0x0FFFFFFF)
        : const Color(0x0A181816);

    final content = ConstrainedBox(
      constraints: BoxConstraints(minHeight: widget.minHeight),
      child: Padding(
        padding: widget.padding,
        child: Row(
          children: [
            if (widget.leading != null) ...[
              widget.leading!,
              const SizedBox(width: 14),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  widget.title,
                  if (widget.subtitle != null) ...[
                    const SizedBox(height: 3),
                    widget.subtitle!,
                  ],
                ],
              ),
            ),
            if (widget.trailing != null) ...[
              const SizedBox(width: 12),
              widget.trailing!,
            ],
          ],
        ),
      ),
    );

    if (!_interactive) return content;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _setPressed(true),
      onTapUp: (_) => _setPressed(false),
      onTapCancel: () => _setPressed(false),
      onTap: _handleTap,
      child: ColoredBox(
        color: _pressed ? highlightColor : Colors.transparent,
        child: reduced
            ? content
            : AnimatedScale(
                scale: _pressed ? 0.988 : 1.0,
                duration: Duration(milliseconds: _pressed ? 85 : 220),
                curve: _pressed
                    ? PaperPressable.curve
                    : PaperPressable.releaseCurve,
                child: content,
              ),
      ),
    );
  }
}

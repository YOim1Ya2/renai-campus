import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';

import '../../theme/palette.dart';
import 'ambient_surface_scope.dart';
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
  const WarmGroupedCard({super.key, required this.child});

  final Widget child;

  static const BorderRadius _radius = BorderRadius.all(Radius.circular(22));
  static const RoundedSuperellipseBorder _shape = RoundedSuperellipseBorder(
    borderRadius: _radius,
  );

  /// Shared background decoration matching [WarmGroupedCard], reusable for
  /// `DecoratedSliver` grouped cards that back lazy `SliverList.builder` rows.
  static ShapeDecoration backgroundDecoration(BuildContext context) {
    return ShapeDecoration(
      shape: _shape,
      color: AmbientSurfaceScope.cardColor(context),
    );
  }

  /// Shared foreground hairline border matching [WarmGroupedCard].
  static ShapeDecoration foregroundDecoration(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final warm = isWarmToday(context);
    final BorderSide side;
    if (warm) {
      side = const BorderSide(color: WarmPaper.hairline, width: 0.5);
    } else if (dark) {
      side = const BorderSide(color: Color(0x1AFFFFFF), width: 0.8);
    } else {
      side = BorderSide(
        color: colors.outlineVariant.withValues(alpha: 0.60),
        width: 0.5,
      );
    }
    return ShapeDecoration(
      shape: RoundedSuperellipseBorder(borderRadius: _radius, side: side),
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
  const WarmCardDivider({super.key, this.indent = 52, this.endIndent = 16});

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
  const WarmChevron({super.key, this.size = 14});

  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final warm = isWarmToday(context);
    return Icon(
      CupertinoIcons.chevron_right,
      size: size,
      color: dark
          ? colors.onSurfaceVariant.withValues(alpha: 0.50)
          : (warm
                ? WarmPaper.inkMuted.withValues(alpha: 0.55)
                : colors.onSurfaceVariant.withValues(alpha: 0.55)),
    );
  }
}

/// Borderless 24×24 icon slot aligned with grouped-row text.
///
/// The icon is drawn directly in the semantic [foreground] colour without a
/// coloured tile, border or shadow. [background], [size], [radius] and
/// [iconSize] remain in the constructor only for source compatibility with
/// callers from the previous badge-based visual system.
class WarmIconBadge extends StatelessWidget {
  const WarmIconBadge({
    super.key,
    required this.icon,
    required this.background,
    required this.foreground,
    this.size = 24,
    this.radius = 10,
    this.iconSize = 20,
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
      child: Center(
        child: Icon(icon, size: iconSize, color: foreground),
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
              const SizedBox(width: 12),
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

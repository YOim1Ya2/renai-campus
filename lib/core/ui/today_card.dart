part of 'portal_widgets.dart';

bool isWarmToday(BuildContext context) {
  final colors = Theme.of(context).colorScheme;
  return colors.brightness == Brightness.light &&
      colors.surface == WarmPaper.paper;
}

class TodayCard extends StatefulWidget {
  const TodayCard({
    super.key,
    this.tapKey,
    this.payment = false,
    this.compact = false,
    this.haptic = true,
    this.radius = 22,
    required this.onTap,
    required this.child,
  });

  final Key? tapKey;
  final bool payment;
  final bool compact;
  final bool haptic;
  final double radius;
  final VoidCallback onTap;
  final Widget child;

  @override
  State<TodayCard> createState() => _TodayCardState();
}

class _TodayCardState extends State<TodayCard> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    final colors = Theme.of(context).colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final warm = isWarmToday(context);
    final tap = InkWell(
      key: widget.tapKey,
      splashFactory: NoSplash.splashFactory,
      highlightColor: Colors.transparent,
      onTap: () {
        if (widget.haptic) PaperHaptics.tap();
        widget.onTap();
      },
      onHighlightChanged: (value) {
        if (mounted) setState(() => _pressed = value);
      },
      child: widget.child,
    );

    final BorderSide side;
    if (dark) {
      side = const BorderSide(color: Color(0x1AFFFFFF), width: 0.8);
    } else if (warm) {
      side = const BorderSide(color: WarmPaper.hairline, width: 0.5);
    } else {
      side = BorderSide(
        color: colors.outlineVariant.withValues(alpha: 0.60),
        width: 0.5,
      );
    }
    final radius = BorderRadius.circular(widget.radius);
    final baseShape = RoundedSuperellipseBorder(borderRadius: radius);
    final shape = RoundedSuperellipseBorder(borderRadius: radius, side: side);
    final decoration = ShapeDecoration(
      shape: shape,
      color: AmbientSurfaceScope.cardColor(context),
    );

    final surface = DecoratedBox(
      decoration: decoration,
      child: Material(
        type: MaterialType.transparency,
        shape: baseShape,
        clipBehavior: Clip.antiAlias,
        child: tap,
      ),
    );
    if (reduce) return surface;
    return AnimatedScale(
      scale: _pressed ? .97 : 1,
      duration: Duration(milliseconds: _pressed ? 85 : 220),
      curve: _pressed ? PaperPressable.curve : PaperPressable.releaseCurve,
      child: surface,
    );
  }
}

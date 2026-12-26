part of 'portal_widgets.dart';

bool isWarmToday(BuildContext context) {
  final colors = Theme.of(context).colorScheme;
  return colors.brightness == Brightness.light &&
      colors.surface == AppPalette.warmPaper.light.paper;
}

class TodayCard extends StatefulWidget {
  const TodayCard({
    super.key,
    this.tapKey,
    this.payment = false,
    this.compact = false,
    this.haptic = true,
    required this.onTap,
    required this.child,
  });

  final Key? tapKey;
  final bool payment;
  final bool compact;
  final bool haptic;
  final VoidCallback onTap;
  final Widget child;

  @override
  State<TodayCard> createState() => _TodayCardState();
}

class _TodayCardState extends State<TodayCard> {
  static const _radius = BorderRadius.all(Radius.circular(22));
  static const _baseShape = RoundedSuperellipseBorder(borderRadius: _radius);

  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    final colors = Theme.of(context).colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final paper = isWarmToday(context);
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

    final side = paper
        ? BorderSide(
            color: widget.compact ? const Color(0x12181816) : WarmPaper.hairline,
            width: widget.compact ? 0.8 : 0.9,
          )
        : (dark
              ? BorderSide(
                  color: Colors.white.withValues(alpha: 0.08),
                  width: 0.8,
                )
              : BorderSide.none);
    final shape = RoundedSuperellipseBorder(
      borderRadius: _radius,
      side: side,
    );

    final ShapeDecoration decoration;
    if (paper) {
      decoration = ShapeDecoration(
        shape: shape,
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: widget.compact
              ? const [Color(0xFFFCFBF8), Color(0xFFF8F5EE)]
              : const [Color(0xFFFFFEFC), Color(0xFFFAF7F0)],
        ),
        shadows: widget.compact
            ? const [
                BoxShadow(
                  color: Color(0x08181816),
                  blurRadius: 8,
                  offset: Offset(0, 2),
                ),
              ]
            : const [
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
      );
    } else {
      decoration = ShapeDecoration(
        shape: shape,
        color: colors.surfaceContainerLowest,
        shadows: dark
            ? null
            : [
                BoxShadow(
                  color: colors.shadow.withValues(alpha: 0.08),
                  blurRadius: widget.compact ? 8 : 12,
                  offset: Offset(0, widget.compact ? 2 : 3),
                ),
              ],
      );
    }

    final surface = DecoratedBox(
      decoration: decoration,
      child: Material(
        type: MaterialType.transparency,
        shape: _baseShape,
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

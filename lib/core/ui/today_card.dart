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
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    final paper = !widget.payment && isWarmToday(context);
    const radius = BorderRadius.all(Radius.circular(18));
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
    Widget surface;
    if (paper) {
      final decoration = widget.compact
          ? const BoxDecoration(
              borderRadius: radius,
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xFFFCFBF8), Color(0xFFF8F5EE)],
              ),
              boxShadow: [
                BoxShadow(
                  color: Color(0x08181816),
                  blurRadius: 8,
                  offset: Offset(0, 2),
                ),
              ],
            )
          : const BoxDecoration(
              borderRadius: radius,
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xFFFFFEFC), Color(0xFFFAF7F0)],
              ),
              boxShadow: [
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
      final side = widget.compact
          ? const BorderSide(color: Color(0x12181816), width: 0.8)
          : const BorderSide(color: WarmPaper.hairline, width: 0.9);
      surface = DecoratedBox(
        decoration: decoration,
        child: Material(
          type: MaterialType.transparency,
          shape: RoundedRectangleBorder(borderRadius: radius, side: side),
          clipBehavior: Clip.antiAlias,
          child: tap,
        ),
      );
    } else if (widget.payment) {
      surface = Material(
        color: AppPalette.warmPaper.light.ink,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: tap,
      );
    } else {
      surface = Card(clipBehavior: Clip.antiAlias, child: tap);
    }
    if (reduce) return surface;
    return AnimatedScale(
      scale: _pressed ? .97 : 1,
      duration: Duration(milliseconds: _pressed ? 85 : 170),
      curve: PaperPressable.curve,
      child: surface,
    );
  }
}

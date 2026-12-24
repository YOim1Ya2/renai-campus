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
    required this.onTap,
    required this.child,
  });

  final Key? tapKey;
  final bool payment;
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
      onTap: widget.onTap,
      onHighlightChanged: (value) {
        if (mounted) setState(() => _pressed = value);
      },
      child: widget.child,
    );
    Widget surface;
    if (paper) {
      surface = DecoratedBox(
        decoration: const BoxDecoration(
          borderRadius: radius,
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFFFFEFC), Color(0xFFFAF7F0)],
          ),
          boxShadow: [
            BoxShadow(
              color: Color(0x0A181816),
              blurRadius: 12,
              offset: Offset(0, 3),
            ),
            BoxShadow(
              color: Color(0x06181816),
              blurRadius: 2,
              offset: Offset(0, 1),
            ),
          ],
        ),
        child: Material(
          type: MaterialType.transparency,
          shape: const RoundedRectangleBorder(
            borderRadius: radius,
            side: BorderSide(color: Color(0x0F181816)),
          ),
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
      duration: const Duration(milliseconds: 100),
      curve: Curves.easeOutCubic,
      child: surface,
    );
  }
}

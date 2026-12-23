import 'package:flutter/widgets.dart';

class WarmFadePageTransitionsBuilder extends PageTransitionsBuilder {
  const WarmFadePageTransitionsBuilder({this.disableAnimations = false});

  final bool disableAnimations;

  // Returning the child alone still leaves the outgoing route on screen
  // until its reverse animation finishes.
  @override
  Duration get transitionDuration =>
      disableAnimations ? Duration.zero : super.transitionDuration;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (disableAnimations || MediaQuery.disableAnimationsOf(context)) {
      return child;
    }
    return WarmFadeTransition(animation: animation, child: child);
  }
}

class WarmFadeTransition extends StatefulWidget {
  const WarmFadeTransition({
    super.key,
    required this.animation,
    required this.child,
  });

  final Animation<double> animation;
  final Widget child;

  @override
  State<WarmFadeTransition> createState() => _WarmFadeTransitionState();
}

class _WarmFadeTransitionState extends State<WarmFadeTransition> {
  late CurvedAnimation _progress = _curve();

  CurvedAnimation _curve() => CurvedAnimation(
    parent: widget.animation,
    curve: Curves.easeOutCubic,
    reverseCurve: Curves.easeInCubic,
  );

  @override
  void didUpdateWidget(WarmFadeTransition oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.animation != widget.animation) {
      _progress.dispose();
      _progress = _curve();
    }
  }

  @override
  void dispose() {
    _progress.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: _progress,
    child: ScaleTransition(
      scale: Tween<double>(begin: 0.985, end: 1).animate(_progress),
      child: widget.child,
    ),
  );
}

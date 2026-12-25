import 'package:flutter/widgets.dart';

class WarmFadePageTransitionsBuilder extends PageTransitionsBuilder {
  const WarmFadePageTransitionsBuilder({this.disableAnimations = false});

  final bool disableAnimations;

  // Returning the child alone still leaves the outgoing route on screen
  // until its reverse animation finishes.
  @override
  Duration get transitionDuration =>
      disableAnimations ? Duration.zero : const Duration(milliseconds: 220);

  @override
  Duration get reverseTransitionDuration =>
      disableAnimations ? Duration.zero : const Duration(milliseconds: 170);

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
    curve: const Cubic(0.22, 1.0, 0.36, 1.0),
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
    child: AnimatedBuilder(
      animation: _progress,
      child: widget.child,
      builder: (context, child) => Transform.translate(
        offset: Offset(0, 10.0 * (1.0 - _progress.value)),
        child: child,
      ),
    ),
  );
}

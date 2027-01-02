import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

/// Global warm-paper horizontal parallax slide transition for hierarchical
/// route pushes.
///
/// Incoming routes slide in crisply from the trailing edge (right in LTR) with
/// a lightweight leading-edge paper shadow and no translucent ghosting, while
/// the underlying route shifts slightly to the leading edge with a subtle warm
/// scrim. Fullscreen dialogs rise vertically from the bottom.
class WarmSlidePageTransitionsBuilder extends PageTransitionsBuilder {
  const WarmSlidePageTransitionsBuilder({this.disableAnimations = false});

  static const Duration enterDuration = Duration(milliseconds: 340);
  static const Duration exitDuration = Duration(milliseconds: 270);

  /// Silky, natural deceleration curve tailored for full-width page slides on
  /// high-refresh displays.
  static const Curve enterCurve = Curves.easeOutCubic;

  /// Evaluated backwards (1 -> 0) on pop, mirroring [enterCurve] with a smooth
  /// glide offscreen.
  static const Curve exitCurve = Curves.easeInCubic;

  /// Horizontal parallax fraction applied to the underlying route.
  static const double parallaxOffsetFraction = -0.24;

  static const double lightScrimMaxOpacity = 0.07;
  static const double darkScrimMaxOpacity = 0.20;

  static const double lightEdgeShadowMaxOpacity = 0.10;
  static const double darkEdgeShadowMaxOpacity = 0.32;
  static const double edgeShadowWidth = 18.0;

  static const Color lightShadowInk = Color(0xFF1A1815);

  final bool disableAnimations;

  // Returning the child alone still leaves the outgoing route on screen
  // until its reverse animation finishes.
  @override
  Duration get transitionDuration =>
      disableAnimations ? Duration.zero : enterDuration;

  @override
  Duration get reverseTransitionDuration =>
      disableAnimations ? Duration.zero : exitDuration;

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
    return WarmSlideTransition(
      animation: animation,
      secondaryAnimation: secondaryAnimation,
      fullscreenDialog: route.fullscreenDialog,
      linearTransition: route.popGestureInProgress,
      child: child,
    );
  }
}

class WarmSlideTransition extends StatefulWidget {
  const WarmSlideTransition({
    super.key,
    required this.animation,
    required this.secondaryAnimation,
    required this.child,
    this.fullscreenDialog = false,
    this.linearTransition = false,
  });

  final Animation<double> animation;
  final Animation<double> secondaryAnimation;
  final Widget child;
  final bool fullscreenDialog;
  final bool linearTransition;

  @override
  State<WarmSlideTransition> createState() => _WarmSlideTransitionState();
}

class _WarmSlideTransitionState extends State<WarmSlideTransition> {
  static final Animatable<Offset> _horizontalEnterTween = Tween<Offset>(
    begin: const Offset(1.0, 0.0),
    end: Offset.zero,
  );

  static final Animatable<Offset> _dialogEnterTween = Tween<Offset>(
    begin: const Offset(0.0, 1.0),
    end: Offset.zero,
  );

  static final Animatable<Offset> _parallaxExitTween = Tween<Offset>(
    begin: Offset.zero,
    end: const Offset(
      WarmSlidePageTransitionsBuilder.parallaxOffsetFraction,
      0.0,
    ),
  );

  late CurvedAnimation _primaryProgress;
  late CurvedAnimation _secondaryProgress;
  late Animation<Offset> _primaryPosition;
  late Animation<Offset> _secondaryPosition;
  late Listenable _visualEffects;

  @override
  void initState() {
    super.initState();
    _initAnimations();
  }

  void _initAnimations() {
    final curve = widget.linearTransition
        ? Curves.linear
        : WarmSlidePageTransitionsBuilder.enterCurve;
    final reverseCurve = widget.linearTransition
        ? Curves.linear
        : WarmSlidePageTransitionsBuilder.exitCurve;

    _primaryProgress = CurvedAnimation(
      parent: widget.animation,
      curve: curve,
      reverseCurve: reverseCurve,
    );
    _secondaryProgress = CurvedAnimation(
      parent: widget.secondaryAnimation,
      curve: curve,
      reverseCurve: reverseCurve,
    );
    _primaryPosition = _primaryProgress.drive(
      widget.fullscreenDialog ? _dialogEnterTween : _horizontalEnterTween,
    );
    _secondaryPosition = _secondaryProgress.drive(_parallaxExitTween);
    _visualEffects = Listenable.merge([_primaryProgress, _secondaryProgress]);
  }

  void _disposeAnimations() {
    _primaryProgress.dispose();
    _secondaryProgress.dispose();
  }

  @override
  void didUpdateWidget(WarmSlideTransition oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.animation != widget.animation ||
        oldWidget.secondaryAnimation != widget.secondaryAnimation ||
        oldWidget.linearTransition != widget.linearTransition) {
      _disposeAnimations();
      _initAnimations();
    } else if (oldWidget.fullscreenDialog != widget.fullscreenDialog) {
      _primaryPosition = _primaryProgress.drive(
        widget.fullscreenDialog ? _dialogEnterTween : _horizontalEnterTween,
      );
    }
  }

  @override
  void dispose() {
    _disposeAnimations();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final textDirection = Directionality.maybeOf(context) ?? TextDirection.ltr;

    return SlideTransition(
      position: _secondaryPosition,
      textDirection: textDirection,
      child: SlideTransition(
        position: _primaryPosition,
        textDirection: textDirection,
        child: AnimatedBuilder(
          animation: _visualEffects,
          child: widget.child,
          builder: (context, child) {
            final primary = _primaryProgress.value;
            final secondary = _secondaryProgress.value;

            final edgeOpacity =
                (!widget.fullscreenDialog && primary > 0.0 && primary < 1.0)
                ? _computeEdgeShadowOpacity(primary, dark: dark)
                : 0.0;

            final scrimOpacity = secondary > 0.0
                ? lerpDouble(
                    0.0,
                    dark
                        ? WarmSlidePageTransitionsBuilder.darkScrimMaxOpacity
                        : WarmSlidePageTransitionsBuilder.lightScrimMaxOpacity,
                    secondary.clamp(0.0, 1.0),
                  )!
                : 0.0;

            final baseColor = dark
                ? Colors.black
                : WarmSlidePageTransitionsBuilder.lightShadowInk;

            return CustomPaint(
              painter: edgeOpacity > 0.0
                  ? _WarmEdgeShadowPainter(
                      color: baseColor.withValues(alpha: edgeOpacity),
                      width: WarmSlidePageTransitionsBuilder.edgeShadowWidth,
                      textDirection: textDirection,
                    )
                  : null,
              foregroundPainter: scrimOpacity > 0.0
                  ? _WarmScrimPainter(
                      color: baseColor.withValues(alpha: scrimOpacity),
                    )
                  : null,
              child: child,
            );
          },
        ),
      ),
    );
  }

  static double _computeEdgeShadowOpacity(
    double progress, {
    required bool dark,
  }) {
    final maxAlpha = dark
        ? WarmSlidePageTransitionsBuilder.darkEdgeShadowMaxOpacity
        : WarmSlidePageTransitionsBuilder.lightEdgeShadowMaxOpacity;
    // Smoothly ramp in at the start and taper out right before full settle
    // so there is never an abrupt shadow pop.
    final fadeIn = (progress * 6.0).clamp(0.0, 1.0);
    final fadeOut = ((1.0 - progress) * 6.0).clamp(0.0, 1.0);
    return maxAlpha * fadeIn * fadeOut;
  }
}

class _WarmEdgeShadowPainter extends CustomPainter {
  const _WarmEdgeShadowPainter({
    required this.color,
    required this.width,
    required this.textDirection,
  });

  final Color color;
  final double width;
  final TextDirection textDirection;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || width <= 0) return;

    final isLtr = textDirection == TextDirection.ltr;
    final rect = isLtr
        ? Rect.fromLTWH(-width, 0, width, size.height)
        : Rect.fromLTWH(size.width, 0, width, size.height);

    final transparent = color.withValues(alpha: 0.0);
    final soft = color.withValues(alpha: color.a * 0.14);
    final mid = color.withValues(alpha: color.a * 0.45);

    final shader = LinearGradient(
      begin: isLtr ? Alignment.centerLeft : Alignment.centerRight,
      end: isLtr ? Alignment.centerRight : Alignment.centerLeft,
      colors: [transparent, soft, mid, color],
      stops: const [0.0, 0.35, 0.72, 1.0],
    ).createShader(rect);

    canvas.drawRect(rect, Paint()..shader = shader);
  }

  @override
  bool shouldRepaint(_WarmEdgeShadowPainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.width != width ||
      oldDelegate.textDirection != textDirection;
}

class _WarmScrimPainter extends CustomPainter {
  const _WarmScrimPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    canvas.drawRect(Offset.zero & size, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_WarmScrimPainter oldDelegate) =>
      oldDelegate.color != color;
}

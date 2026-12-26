import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// High-damping bouncing scroll physics that keeps overscroll tight and crisp
/// on short pages without impeding normal in-bounds scrolling.
class TautBouncingScrollPhysics extends BouncingScrollPhysics {
  const TautBouncingScrollPhysics({this.maxOverscroll = 20.0, super.parent});

  final double maxOverscroll;

  @override
  TautBouncingScrollPhysics applyTo(ScrollPhysics? ancestor) {
    return TautBouncingScrollPhysics(
      maxOverscroll: maxOverscroll,
      parent: buildParent(ancestor),
    );
  }

  @override
  SpringDescription get spring => SpringDescription.withDampingRatio(
    mass: 1.0,
    stiffness: 420.0,
    ratio: 1.05,
  );

  @override
  double applyPhysicsToUserOffset(ScrollMetrics position, double offset) {
    if (offset == 0.0) return 0.0;

    if (offset > 0.0) {
      // Finger moving down: pixels move toward/past minScrollExtent.
      final double consumedInBounds;
      final double excess;
      final double currentOverscroll;
      if (position.pixels > position.minScrollExtent) {
        final inBounds = position.pixels - position.minScrollExtent;
        if (offset <= inBounds) return offset;
        consumedInBounds = inBounds;
        excess = offset - inBounds;
        currentOverscroll = 0.0;
      } else {
        consumedInBounds = 0.0;
        excess = offset;
        currentOverscroll = position.minScrollExtent - position.pixels;
      }
      return consumedInBounds + _dampOverscroll(excess, currentOverscroll);
    }

    // Finger moving up (offset < 0): pixels move toward/past maxScrollExtent.
    final magnitude = -offset;
    final double consumedInBounds;
    final double excess;
    final double currentOverscroll;
    if (position.pixels < position.maxScrollExtent) {
      final inBounds = position.maxScrollExtent - position.pixels;
      if (magnitude <= inBounds) return offset;
      consumedInBounds = inBounds;
      excess = magnitude - inBounds;
      currentOverscroll = 0.0;
    } else {
      consumedInBounds = 0.0;
      excess = magnitude;
      currentOverscroll = position.pixels - position.maxScrollExtent;
    }
    return -(consumedInBounds + _dampOverscroll(excess, currentOverscroll));
  }

  double _dampOverscroll(double excess, double currentOverscroll) {
    if (maxOverscroll <= 0.0) return 0.0;
    final remaining = (maxOverscroll - currentOverscroll).clamp(
      0.0,
      maxOverscroll,
    );
    final ratio = remaining / maxOverscroll;
    final factor = 0.28 * ratio * ratio;
    return math.min(excess * factor, remaining);
  }

  @override
  Simulation? createBallisticSimulation(
    ScrollMetrics position,
    double velocity,
  ) {
    final nonScrollable = position.maxScrollExtent <= position.minScrollExtent;
    final effectiveVelocity = (nonScrollable || position.outOfRange)
        ? velocity.clamp(-240.0, 240.0)
        : velocity;
    return super.createBallisticSimulation(position, effectiveVelocity);
  }
}

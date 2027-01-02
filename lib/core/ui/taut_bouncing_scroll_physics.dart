import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// High-damping bouncing scroll physics that keeps overscroll tight and crisp
/// on short pages without impeding normal in-bounds scrolling.
///
/// Use [TautBouncingScrollPhysics.pullToRefresh] on pages that support
/// pull-to-refresh: the top edge allows a smooth damped pull stroke while the
/// bottom edge remains strictly capped at [maxOverscroll] (`<= 20px`).
class TautBouncingScrollPhysics extends BouncingScrollPhysics {
  const TautBouncingScrollPhysics({
    this.maxOverscroll = 20.0,
    this.topMaxOverscroll,
    this.topDampingFactor = 0.28,
    super.parent,
  });

  const TautBouncingScrollPhysics.pullToRefresh({
    this.maxOverscroll = 20.0,
    this.topMaxOverscroll = 132.0,
    this.topDampingFactor = 0.52,
    super.parent = const AlwaysScrollableScrollPhysics(),
  });

  final double maxOverscroll;
  final double? topMaxOverscroll;
  final double topDampingFactor;

  @override
  TautBouncingScrollPhysics applyTo(ScrollPhysics? ancestor) {
    return TautBouncingScrollPhysics(
      maxOverscroll: maxOverscroll,
      topMaxOverscroll: topMaxOverscroll,
      topDampingFactor: topDampingFactor,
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
      final topLimit = topMaxOverscroll ?? maxOverscroll;
      return consumedInBounds +
          _dampOverscroll(
            excess,
            currentOverscroll,
            limit: topLimit,
            baseFactor: topDampingFactor,
            linearDecay: topMaxOverscroll != null,
          );
    }

    // Finger moving up (offset < 0): pixels move toward/past maxScrollExtent.
    // Bottom overscroll always stays tightly locked at [maxOverscroll].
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
    return -(consumedInBounds +
        _dampOverscroll(
          excess,
          currentOverscroll,
          limit: maxOverscroll,
          baseFactor: 0.28,
          linearDecay: false,
        ));
  }

  double _dampOverscroll(
    double excess,
    double currentOverscroll, {
    required double limit,
    required double baseFactor,
    required bool linearDecay,
  }) {
    if (limit <= 0.0) return 0.0;
    final remaining = (limit - currentOverscroll).clamp(0.0, limit);
    final ratio = remaining / limit;
    final factor = linearDecay ? baseFactor * ratio : baseFactor * ratio * ratio;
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

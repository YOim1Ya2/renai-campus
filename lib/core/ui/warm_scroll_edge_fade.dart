import 'package:flutter/material.dart';

import 'ambient_surface_scope.dart';

/// Top and bottom linear-gradient scroll edge fades overlaid via
/// [IgnorePointer] (no `ShaderMask` so scrolling content stays crisp and fast).
class WarmScrollEdgeFade extends StatelessWidget {
  const WarmScrollEdgeFade({
    super.key,
    required this.child,
    this.top = true,
    this.bottom = true,
    this.topHeight,
    this.bottomHeight,
    this.color,
    this.topKey,
    this.bottomKey,
  });

  final Widget child;
  final bool top;
  final bool bottom;
  final double? topHeight;
  final double? bottomHeight;
  final Color? color;
  final Key? topKey;
  final Key? bottomKey;

  @override
  Widget build(BuildContext context) {
    final mediaPadding = MediaQuery.paddingOf(context);
    final ambientActive = AmbientSurfaceScope.of(context);
    final fadeColor = color ?? Theme.of(context).colorScheme.surface;
    final topTail = ambientActive ? 10.0 : 20.0;
    final topMidAlpha = ambientActive ? 0.72 : 0.82;
    final resolvedTopHeight =
        topHeight ??
        (mediaPadding.top > 0
            ? mediaPadding.top + topTail
            : (ambientActive ? 8.0 : 14.0));
    final resolvedBottomHeight =
        bottomHeight ?? (mediaPadding.bottom > 0 ? mediaPadding.bottom + 8.0 : 0.0);

    return Stack(
      children: [
        child,
        if (top && resolvedTopHeight > 0)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: resolvedTopHeight,
            child: IgnorePointer(
              child: DecoratedBox(
                key: topKey,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: mediaPadding.top > 0 && topHeight == null
                        ? [
                            fadeColor,
                            fadeColor.withValues(alpha: topMidAlpha),
                            fadeColor.withValues(alpha: 0.0),
                          ]
                        : [
                            fadeColor.withValues(alpha: topMidAlpha),
                            fadeColor.withValues(alpha: 0.0),
                          ],
                    stops: mediaPadding.top > 0 && topHeight == null
                        ? [0.0, mediaPadding.top / resolvedTopHeight, 1.0]
                        : const [0.0, 1.0],
                  ),
                ),
              ),
            ),
          ),
        if (bottom && resolvedBottomHeight > 0)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: resolvedBottomHeight,
            child: IgnorePointer(
              child: DecoratedBox(
                key: bottomKey,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      fadeColor.withValues(alpha: 0.0),
                      fadeColor.withValues(alpha: 0.56),
                      fadeColor.withValues(alpha: 0.88),
                    ],
                    stops: const [0.0, 0.45, 1.0],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

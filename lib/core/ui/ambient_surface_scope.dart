import 'package:flutter/material.dart';

import 'reduced_glass.dart';

/// Propagates whether the HomeShell ink-wash koi ambient background is active
/// so cards inside the 4 primary tabs adopt a subtle rice-paper translucency
/// while keeping secondary routes 100% opaque.
///
/// Defaults to `false` when no ancestor [AmbientSurfaceScope] is present.
class AmbientSurfaceScope extends InheritedWidget {
  const AmbientSurfaceScope({
    super.key,
    required this.active,
    required super.child,
  });

  final bool active;

  static bool of(BuildContext context) {
    return context
            .dependOnInheritedWidgetOfExactType<AmbientSurfaceScope>()
            ?.active ??
        false;
  }

  /// Resolves the card fill color, returning [base] (or
  /// `colorScheme.surfaceContainerLowest`) unchanged when ambient background is
  /// inactive, and applying gentle rice-paper translucency when active.
  ///
  /// Border strokes are untouched because callers keep rim decorations
  /// separated from card background fills.
  static Color cardColor(BuildContext context, [Color? base]) {
    final colors = Theme.of(context).colorScheme;
    final resolved = base ?? colors.surfaceContainerLowest;
    if (!of(context)) return resolved;
    final reducedGlass = ReducedGlassScope.of(context);
    final dark = colors.brightness == Brightness.dark;
    final double alpha;
    if (reducedGlass) {
      alpha = 0.93;
    } else {
      alpha = dark ? 0.86 : 0.88;
    }
    return resolved.withValues(alpha: alpha);
  }

  @override
  bool updateShouldNotify(AmbientSurfaceScope oldWidget) =>
      active != oldWidget.active;
}

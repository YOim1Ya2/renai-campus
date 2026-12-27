import 'package:flutter/widgets.dart';

/// Propagates the user's "reduce glass transparency" preference to all floating
/// glass controls without requiring every widget to accept an explicit flag.
///
/// Defaults to `false` when no ancestor [ReducedGlassScope] is present (for
/// example in isolated widget tests or standalone page previews).
class ReducedGlassScope extends InheritedWidget {
  const ReducedGlassScope({
    super.key,
    required this.reduced,
    required super.child,
  });

  final bool reduced;

  static bool of(BuildContext context) {
    return context
            .dependOnInheritedWidgetOfExactType<ReducedGlassScope>()
            ?.reduced ??
        false;
  }

  @override
  bool updateShouldNotify(ReducedGlassScope oldWidget) =>
      reduced != oldWidget.reduced;
}

import 'package:flutter/material.dart';

import '../../theme/palette.dart';
import 'portal_widgets.dart';

class WarmSegmentOption<T> {
  const WarmSegmentOption({
    required this.value,
    required this.label,
    this.key,
  });

  final T value;
  final String label;
  final Key? key;
}

/// Equal-width sliding segmented control with recessed groove and floating
/// capsule indicator in both light and dark modes.
class WarmSegmentedControl<T> extends StatelessWidget {
  const WarmSegmentedControl({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
    this.enabled = true,
    this.height = 40,
    this.tabularFigures = false,
  }) : assert(options.length > 0);

  static const Color darkGrooveColor = Color(0xFF141413);
  static const Color darkCapsuleColor = Color(0xFF2C2C2A);

  final List<WarmSegmentOption<T>> options;
  final T value;
  final ValueChanged<T> onChanged;
  final bool enabled;
  final double height;
  final bool tabularFigures;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final warm = isWarmToday(context);
    final reduced = MediaQuery.disableAnimationsOf(context);

    final groove = dark
        ? darkGrooveColor
        : (warm ? WarmPaper.groove : colors.surfaceContainerHighest);
    final capsule = dark
        ? darkCapsuleColor
        : (warm ? WarmPaper.card : colors.surfaceContainerLowest);
    final capsuleBorder = dark
        ? Colors.white.withValues(alpha: 0.12)
        : (warm ? WarmPaper.border : colors.outlineVariant);
    final activeInk = dark
        ? const Color(0xFFF5F5F5)
        : (warm ? WarmPaper.ink : colors.onSurface);
    final inactiveInk = dark
        ? const Color(0xFFB8B5AE)
        : (warm ? WarmPaper.inkSecondary : colors.onSurfaceVariant);

    final rawIndex = options.indexWhere((o) => o.value == value);
    final selectedIndex = rawIndex < 0 ? 0 : rawIndex;
    final fraction = options.length > 1
        ? -1.0 + 2.0 * selectedIndex / (options.length - 1)
        : 0.0;

    final pill = DecoratedBox(
      decoration: BoxDecoration(
        color: capsule,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: capsuleBorder, width: 0.8),
        boxShadow: [
          BoxShadow(
            color: dark ? const Color(0x38000000) : const Color(0x12181816),
            blurRadius: 6,
            offset: const Offset(0, 1.5),
          ),
        ],
      ),
    );

    final control = Container(
      height: height,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: groove,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Stack(
        children: [
          AnimatedAlign(
            alignment: Alignment(fraction, 0),
            duration: reduced
                ? Duration.zero
                : const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            child: FractionallySizedBox(
              widthFactor: 1 / options.length,
              heightFactor: 1,
              child: pill,
            ),
          ),
          Row(
            children: [
              for (final option in options)
                Expanded(
                  child: Semantics(
                    button: true,
                    enabled: enabled,
                    selected: option.value == value,
                    label: option.label,
                    child: GestureDetector(
                      key: option.key,
                      behavior: HitTestBehavior.opaque,
                      onTap: enabled
                          ? () {
                              if (option.value == value) return;
                              onChanged(option.value);
                            }
                          : null,
                      child: Center(
                        child: Text(
                          option.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: option.value == value
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color: option.value == value
                                ? activeInk
                                : inactiveInk,
                            fontFeatures: tabularFigures
                                ? const [FontFeature.tabularFigures()]
                                : null,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );

    return IgnorePointer(
      ignoring: !enabled,
      child: AnimatedOpacity(
        opacity: enabled ? 1.0 : 0.42,
        duration: reduced
            ? Duration.zero
            : const Duration(milliseconds: 180),
        child: control,
      ),
    );
  }
}

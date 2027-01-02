import 'package:flutter/material.dart';

import '../../theme/palette.dart';
import 'portal_widgets.dart';

/// Custom iOS 26-style pill toggle switch with subtle liquid thumb stretch on
/// press, high-contrast dark mode active track for neutral palettes, and full
/// reduced-motion / semantics support.
class WarmIosSwitch extends StatefulWidget {
  const WarmIosSwitch({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;

  static const double trackWidth = 50;
  static const double trackHeight = 28;
  static const double _padding = 2;
  static const double _thumbHeight = 24;
  static const double _thumbIdleWidth = 24;
  static const double _thumbPressedWidth = 27;

  @override
  State<WarmIosSwitch> createState() => _WarmIosSwitchState();
}

class _WarmIosSwitchState extends State<WarmIosSwitch> {
  bool _pressed = false;

  bool get _enabled => widget.onChanged != null;

  void _setPressed(bool value) {
    if (_pressed != value && mounted) {
      setState(() => _pressed = value);
    }
  }

  static bool _isNeutralPalette(ColorScheme colors) {
    final p = colors.primary;
    if (p == AppPalette.warmPaper.light.accent ||
        p == AppPalette.warmPaper.dark.accent ||
        p == AppPalette.mono.light.accent ||
        p == AppPalette.mono.dark.accent) {
      return true;
    }
    return HSLColor.fromColor(p).saturation < 0.12;
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final warm = isWarmToday(context);
    final reduced = MediaQuery.disableAnimationsOf(context);
    final neutral = _isNeutralPalette(colors);

    final Color activeTrackColor;
    if (neutral) {
      activeTrackColor = dark
          ? const Color(0xFF30C858)
          : const Color(0xFF181816);
    } else {
      activeTrackColor = colors.primary;
    }

    final Color inactiveTrackColor;
    if (dark) {
      inactiveTrackColor = Colors.white.withValues(alpha: 0.16);
    } else if (warm) {
      inactiveTrackColor = const Color(0xFFE4E0D6);
    } else {
      inactiveTrackColor = colors.onSurface.withValues(alpha: 0.14);
    }

    final trackColor = widget.value ? activeTrackColor : inactiveTrackColor;
    final thumbWidth = (_pressed && _enabled && !reduced)
        ? WarmIosSwitch._thumbPressedWidth
        : WarmIosSwitch._thumbIdleWidth;
    final toggleDuration = reduced
        ? Duration.zero
        : const Duration(milliseconds: 220);
    final stretchDuration = reduced
        ? Duration.zero
        : const Duration(milliseconds: 140);

    return Semantics(
      toggled: widget.value,
      enabled: _enabled,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: _enabled ? (_) => _setPressed(true) : null,
        onTapUp: _enabled ? (_) => _setPressed(false) : null,
        onTapCancel: _enabled ? () => _setPressed(false) : null,
        onTap: _enabled ? () => widget.onChanged!(!widget.value) : null,
        child: AnimatedOpacity(
          opacity: _enabled ? 1.0 : 0.45,
          duration: reduced
              ? Duration.zero
              : const Duration(milliseconds: 160),
          child: AnimatedContainer(
            duration: toggleDuration,
            curve: Curves.easeOutCubic,
            width: WarmIosSwitch.trackWidth,
            height: WarmIosSwitch.trackHeight,
            padding: const EdgeInsets.all(WarmIosSwitch._padding),
            decoration: BoxDecoration(
              color: trackColor,
              borderRadius: BorderRadius.circular(
                WarmIosSwitch.trackHeight / 2,
              ),
            ),
            child: AnimatedAlign(
              duration: toggleDuration,
              curve: const Cubic(0.22, 1.08, 0.36, 1.0),
              alignment: widget.value
                  ? Alignment.centerRight
                  : Alignment.centerLeft,
              child: AnimatedContainer(
                duration: stretchDuration,
                curve: Curves.easeOutCubic,
                width: thumbWidth,
                height: WarmIosSwitch._thumbHeight,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(
                    WarmIosSwitch._thumbHeight / 2,
                  ),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x24000000),
                      blurRadius: 4,
                      offset: Offset(0, 1.5),
                    ),
                    BoxShadow(
                      color: Color(0x0E000000),
                      blurRadius: 1,
                      offset: Offset(0, 0.5),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

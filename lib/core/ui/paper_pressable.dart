import 'package:flutter/material.dart';

import 'paper_haptics.dart';

enum PressWeight {
  heavy(
    scale: 0.980,
    pressDuration: Duration(milliseconds: 85),
    releaseDuration: Duration(milliseconds: 240),
  ),
  medium(
    scale: 0.965,
    pressDuration: Duration(milliseconds: 80),
    releaseDuration: Duration(milliseconds: 220),
  ),
  light(
    scale: 0.935,
    pressDuration: Duration(milliseconds: 70),
    releaseDuration: Duration(milliseconds: 190),
  );

  const PressWeight({
    required this.scale,
    required this.pressDuration,
    required this.releaseDuration,
  });

  final double scale;
  final Duration pressDuration;
  final Duration releaseDuration;
}

class PaperPressable extends StatefulWidget {
  const PaperPressable({
    super.key,
    required this.child,
    this.weight = PressWeight.medium,
    this.onTap,
    this.onLongPress,
    this.borderRadius,
    this.haptic = true,
  });

  static const Curve curve = Cubic(0.22, 1.0, 0.36, 1.0);
  // Subtle underdamped elastic release matching the dock's gentle settle.
  static const Curve releaseCurve = Cubic(0.22, 1.30, 0.36, 1.0);

  final Widget child;
  final PressWeight weight;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final BorderRadius? borderRadius;
  final bool haptic;

  @override
  State<PaperPressable> createState() => _PaperPressableState();
}

class _PaperPressableState extends State<PaperPressable> {
  bool _pressed = false;

  bool get _enabled => widget.onTap != null || widget.onLongPress != null;

  void _setPressed(bool value) {
    if (_pressed != value && mounted) {
      setState(() => _pressed = value);
    }
  }

  void _handleTap() {
    if (widget.haptic) {
      if (widget.weight == PressWeight.light) {
        PaperHaptics.tick();
      } else {
        PaperHaptics.tap();
      }
    }
    widget.onTap?.call();
  }

  void _handleLongPress() {
    if (widget.haptic) PaperHaptics.tap();
    widget.onLongPress?.call();
  }

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    final active = _pressed && _enabled;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final overlayColor = dark
        ? const Color(0x10FFFFFF)
        : const Color(0x08181816);

    final content = Stack(
      fit: StackFit.passthrough,
      children: [
        widget.child,
        if (active)
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: overlayColor,
                  borderRadius: widget.borderRadius,
                ),
              ),
            ),
          ),
      ],
    );

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: _enabled ? (_) => _setPressed(true) : null,
      onTapUp: _enabled ? (_) => _setPressed(false) : null,
      onTapCancel: _enabled ? () => _setPressed(false) : null,
      onTap: widget.onTap != null ? _handleTap : null,
      onLongPress: widget.onLongPress != null ? _handleLongPress : null,
      child: reduced
          ? content
          : AnimatedScale(
              scale: active ? widget.weight.scale : 1.0,
              duration: active
                  ? widget.weight.pressDuration
                  : widget.weight.releaseDuration,
              curve: active ? PaperPressable.curve : PaperPressable.releaseCurve,
              child: content,
            ),
    );
  }
}

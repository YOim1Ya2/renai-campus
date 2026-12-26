import 'package:flutter/material.dart';

/// Plays a subtle one-shot reveal on cold start while preserving the child's
/// element identity and state once completed.
class ColdStartReveal extends StatefulWidget {
  const ColdStartReveal({super.key, required this.child});

  final Widget child;

  @override
  State<ColdStartReveal> createState() => _ColdStartRevealState();
}

class _ColdStartRevealState extends State<ColdStartReveal>
    with SingleTickerProviderStateMixin {
  final _contentKey = GlobalKey();
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 280),
  );
  late final CurvedAnimation _progress = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeOutCubic,
  );
  late final CurvedAnimation _opacity = CurvedAnimation(
    parent: _controller,
    curve: const Interval(0.0, 0.75, curve: Curves.easeOutCubic),
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduced = MediaQuery.disableAnimationsOf(context);
    if (!_started) {
      _started = true;
      if (reduced) {
        _controller.value = 1.0;
      } else {
        _controller.forward();
      }
    } else if (reduced && _controller.value < 1.0) {
      _controller.value = 1.0;
    }
  }

  @override
  void dispose() {
    _opacity.dispose();
    _progress.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final paper = brightness == Brightness.dark
        ? const Color(0xFF191919)
        : Theme.of(context).colorScheme.surface;
    return AnimatedBuilder(
      animation: _controller,
      child: RepaintBoundary(key: _contentKey, child: widget.child),
      builder: (context, child) {
        final done = _controller.isCompleted;
        final t = done ? 1.0 : _progress.value;
        final opacity = done ? 1.0 : _opacity.value;
        return ColoredBox(
          color: done ? const Color(0x00000000) : paper,
          child: Opacity(
            opacity: opacity,
            child: Transform.translate(
              offset: Offset(0, 6.0 * (1.0 - t)),
              child: Transform.scale(
                scale: 0.986 + 0.014 * t,
                child: child,
              ),
            ),
          ),
        );
      },
    );
  }
}

import 'package:flutter/widgets.dart';

/// Keeps each tab mounted and animates only the page painted by IndexedStack.
class FadeIndexedStack extends StatefulWidget {
  const FadeIndexedStack({
    super.key,
    required this.index,
    required this.children,
    this.duration = const Duration(milliseconds: 220),
    this.curve = Curves.easeOutCubic,
  }) : assert(index >= 0);

  final int index;
  final List<Widget> children;
  final Duration duration;
  final Curve curve;

  @override
  State<FadeIndexedStack> createState() => _FadeIndexedStackState();
}

class _FadeIndexedStackState extends State<FadeIndexedStack>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: widget.duration,
    value: 1,
  );
  bool _disableAnimations = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _disableAnimations = MediaQuery.disableAnimationsOf(context);
    if (_disableAnimations && !_controller.isCompleted) _controller.value = 1;
  }

  @override
  void didUpdateWidget(FadeIndexedStack oldWidget) {
    super.didUpdateWidget(oldWidget);
    _controller.duration = widget.duration;
    if (widget.index != oldWidget.index && !_disableAnimations) {
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    assert(widget.index < widget.children.length);
    final progress = _controller.drive(CurveTween(curve: widget.curve));
    return ColoredBox(
      color: const Color(0xFFF6F5F0),
      child: FadeTransition(
        opacity: progress,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.015),
            end: Offset.zero,
          ).animate(progress),
          child: IndexedStack(
            index: widget.index,
            children: [
              for (final (index, child) in widget.children.indexed)
                IgnorePointer(
                  ignoring: index != widget.index,
                  child: TickerMode(
                    enabled: index == widget.index,
                    child: child,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

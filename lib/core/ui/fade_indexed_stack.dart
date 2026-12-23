import 'package:flutter/widgets.dart';

/// Retains the tab subtrees while painting at most two whole pages.
class FadeIndexedStack extends StatefulWidget {
  const FadeIndexedStack({
    super.key,
    required this.index,
    required this.children,
    this.duration = const Duration(milliseconds: 240),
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
  late final _controller = AnimationController(vsync: this, value: 1)
    ..addStatusListener((status) {
      if (status == AnimationStatus.completed && _previous != null) {
        setState(() => _previous = null);
      }
    });
  bool _disableAnimations = false;
  int? _previous;
  Animation<double> _enter = const AlwaysStoppedAnimation(1);
  Animation<double> _exit = const AlwaysStoppedAnimation(0);
  Animation<double> _scaleIn = const AlwaysStoppedAnimation(1);
  Animation<double> _scaleOut = const AlwaysStoppedAnimation(1);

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
    if (widget.index == oldWidget.index || _disableAnimations) return;

    // A reversal keeps both pages at their current opacity and scale. For
    // a third destination retain the more visible page with the combined
    // coverage, so repeated interruptions cannot fade the whole stack away.
    final reversing = widget.index == _previous;
    final keepExit = !reversing && _exit.value > _enter.value;
    final opacity = reversing ? _exit.value : 0.0;
    final scale = reversing ? _scaleOut.value : .985;
    final coverage = reversing
        ? _enter.value
        : _enter.value + (1 - _enter.value) * _exit.value;
    final outgoingScale = keepExit ? _scaleOut.value : _scaleIn.value;
    _previous = keepExit ? _previous : oldWidget.index;

    final incoming = _controller.drive(CurveTween(curve: widget.curve));
    final outgoing = _controller.drive(CurveTween(curve: Curves.easeOutQuad));
    _enter = Tween(begin: opacity, end: 1.0).animate(incoming);
    _scaleIn = Tween(begin: scale, end: 1.0).animate(incoming);
    _exit = Tween(begin: coverage, end: 0.0).animate(outgoing);
    _scaleOut = Tween(begin: outgoingScale, end: .99).animate(outgoing);
    _controller.forward(from: 0);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    assert(widget.index < widget.children.length);
    return ColoredBox(
      color: const Color(0xFFF6F5F0),
      child: Stack(
        fit: StackFit.expand,
        children: [
          for (final (index, child) in widget.children.indexed)
            _page(index, child),
        ],
      ),
    );
  }

  Widget _page(int index, Widget child) {
    final active = index == widget.index;
    final visible = active || index == _previous;
    final (opacity, scale) = switch (index) {
      _ when active => (_enter, _scaleIn),
      _ when visible => (_exit, _scaleOut),
      _ => const (AlwaysStoppedAnimation(0.0), AlwaysStoppedAnimation(1.0)),
    };
    return Offstage(
      offstage: !visible,
      child: TickerMode(
        enabled: visible,
        child: IgnorePointer(
          ignoring: !active,
          child: ExcludeFocus(
            excluding: !active,
            child: ExcludeSemantics(
              excluding: !active,
              child: FadeTransition(
                opacity: opacity,
                child: ScaleTransition(
                  scale: scale,
                  child: RepaintBoundary(child: child),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

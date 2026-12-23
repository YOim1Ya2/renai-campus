import 'dart:ui' show ImageFilter;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/gestures.dart' show kPrimaryButton;
import 'package:flutter/physics.dart';
import 'package:flutter/scheduler.dart' show SchedulerBinding;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

const kPopCurve = Cubic(0.23, 1.42, 0.35, 1.0);
const _ink = Color(0xFF181816);
const _pill = BorderRadius.all(Radius.circular(55));
const _trackTime = Duration(milliseconds: 65);
const _muted = Color(0xFF6E6C66);
final _spring = SpringDescription.withDurationAndBounce(
  duration: const Duration(milliseconds: 240),
  bounce: .18,
);

class PrismLiquidDock extends StatefulWidget {
  const PrismLiquidDock({
    super.key,
    required int index,
    required this.items,
    required this.onChanged,
  }) : _index = index,
       selection = null,
       assert(items.length == 4),
       assert(index >= 0 && index < 4);

  // The shell can change tabs without rebuilding the glass or its host.
  const PrismLiquidDock.controlled({
    super.key,
    required ValueListenable<int> this.selection,
    required this.items,
    required this.onChanged,
  }) : _index = null,
       assert(items.length == 4);

  final int? _index;
  final ValueListenable<int>? selection;
  int get index => selection?.value ?? _index!;
  final List<({IconData icon, String label})> items;
  final ValueChanged<int> onChanged;

  @override
  State<PrismLiquidDock> createState() => _PrismLiquidDockState();
}

class _PrismLiquidDockState extends State<PrismLiquidDock>
    with TickerProviderStateMixin {
  // Use tab units rather than pixels so a resize never changes the selection.
  late final _position = AnimationController.unbounded(
    vsync: this,
    value: widget.index.toDouble(),
    animationBehavior: AnimationBehavior.normal,
  );
  late final _pop = AnimationController.unbounded(
    vsync: this,
    animationBehavior: AnimationBehavior.normal,
  );
  late final _icons = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 180),
  );
  late final _motion = Listenable.merge([_position, _pop, _icons]);
  int? _pointer;
  int _nearest = 0;
  double _target = 0;
  bool _pendingFrame = false;
  bool _disableAnimations = false;
  bool get _held => _pointer != null;

  @override
  void initState() {
    super.initState();
    widget.selection?.addListener(_onSelection);
  }

  void _onSelection() {
    if (!_held) _snap(widget.index);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _disableAnimations = MediaQuery.disableAnimationsOf(context);
    if (_disableAnimations) {
      _position.value = widget.index.toDouble();
      _pop.value = 0;
      _icons.value = 0;
    }
  }

  @override
  void didUpdateWidget(PrismLiquidDock oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selection != oldWidget.selection) {
      oldWidget.selection?.removeListener(_onSelection);
      widget.selection?.addListener(_onSelection);
    }
    if (widget.index != oldWidget.index) _onSelection();
  }

  @override
  void dispose() {
    widget.selection?.removeListener(_onSelection);
    _position.dispose();
    _pop.dispose();
    _icons.dispose();
    super.dispose();
  }

  void _snap(int index) {
    if (_disableAnimations) {
      _position.value = index.toDouble();
      return;
    }
    _position.animateWith(
      SpringSimulation(
        _spring,
        _position.value,
        index.toDouble(),
        _position.velocity.clamp(-10.0, 10.0),
        snapToEnd: true,
      ),
    );
  }

  void _track(PointerEvent event, double width) {
    if (event.pointer != _pointer) return;
    final n = (event.localPosition.dx / width - .5).clamp(0.0, 3.0);
    if (_nearest != n.round()) {
      _nearest = n.round();
      HapticFeedback.selectionClick();
    }
    if (_disableAnimations) return;
    _target = n;
    // Coalesce high-frequency pointer events. Restarting the controller
    // before every tick would freeze the lens on a continuous drag.
    if (_pendingFrame) return;
    _pendingFrame = true;
    SchedulerBinding.instance.scheduleFrameCallback((_) {
      _pendingFrame = false;
      if (mounted && _held && !_disableAnimations) {
        _position.animateTo(
          _target,
          duration: _trackTime,
          curve: Curves.linear,
        );
      }
    });
  }

  void _start(PointerDownEvent event, double width) {
    if (_held || event.buttons != kPrimaryButton) return;
    _pointer = event.pointer;
    _nearest = widget.index;
    _track(event, width);
    if (_disableAnimations) return;
    _pop.animateTo(
      1,
      duration: const Duration(milliseconds: 360),
      curve: kPopCurve,
    );
    _icons.forward();
  }

  void _end(PointerEvent event, double width, {bool cancel = false}) {
    if (event.pointer != _pointer) return;
    if (!cancel) _track(event, width);
    _pointer = null;
    if (!_disableAnimations) {
      _pop.animateTo(
        0,
        duration: const Duration(milliseconds: 350),
        curve: kPopCurve,
      );
      _icons.reverse();
    }
    final target = cancel ? widget.index : _nearest;
    if (target == widget.index) {
      _snap(target);
    } else {
      widget.onChanged(target);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Container(
        height: 64,
        margin: const EdgeInsets.fromLTRB(20, 0, 20, 12),
        decoration: const BoxDecoration(
          borderRadius: _pill,
          boxShadow: [
            BoxShadow(
              color: Color(0x16181816),
              blurRadius: 24,
              offset: Offset(0, 8),
            ),
          ],
        ),
        // Clip the blur only. The pressed glass can swell past the rim.
        child: Stack(
          fit: StackFit.expand,
          clipBehavior: Clip.none,
          children: [
            ClipRRect(
              borderRadius: _pill,
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                child: const CustomPaint(
                  foregroundPainter: _Rim(),
                  child: ColoredBox(color: Color(0xDDFCFBF8)),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(6),
              child: LayoutBuilder(
                builder: (context, bounds) {
                  final width = bounds.maxWidth / widget.items.length;
                  return Listener(
                    behavior: HitTestBehavior.opaque,
                    onPointerDown: (event) => _start(event, width),
                    onPointerMove: (event) => _track(event, width),
                    onPointerUp: (event) => _end(event, width),
                    onPointerCancel: (event) =>
                        _end(event, width, cancel: true),
                    child: AnimatedBuilder(
                      animation: _motion,
                      builder: (context, _) => _trackView(width),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _trackView(double width) {
    // Bound spring overshoot at the two ends of the dock.
    final n = _position.value.clamp(-.08, 3.08);
    final left = n * width;
    final blend = _icons.value;

    final speed = (_position.velocity.abs() / 10).clamp(0.0, 1.0);
    final swell = .07 * _pop.value;
    final scaleX = 1 + swell + (.11 - swell) * speed;
    final scaleY = 1 + swell + (.06 - swell) * speed;

    Color color(int i) =>
        Color.lerp(_muted, _ink, (1 - (n - i).abs()).clamp(0.0, 1.0))!;

    // Magnify around each glyph's centre. Fading at the rim keeps an icon
    // straddling two tabs from being cut in half or painted twice.
    Widget icon(int i, {bool copy = false}) {
      final distance = (n - i).abs();
      final proximity = (1 - distance).clamp(0.0, 1.0);
      final inside = ((.5 - distance) * width / 16).clamp(0.0, 1.0);
      final mix = inside * blend;
      final base = 1 + .2 * proximity * blend;
      return Opacity(
        opacity: copy ? mix : 1 - mix,
        child: Transform.translate(
          offset: Offset(0, -7 * (1 - blend)),
          child: Transform.scale(
            scaleX: base + (scaleX - base) * mix,
            scaleY: base + (scaleY - base) * mix,
            child: Icon(widget.items[i].icon, size: 22, color: color(i)),
          ),
        ),
      );
    }

    return Stack(
      clipBehavior: Clip.none,
      fit: StackFit.expand,
      children: [
        Positioned(
          left: left,
          top: 0,
          bottom: 0,
          width: width,
          child: Transform.scale(
            key: const ValueKey('dock-lens'),
            scaleX: scaleX,
            scaleY: scaleY,
            child: _Glass(blend: blend),
          ),
        ),
        Row(
          children: [
            for (var i = 0; i < widget.items.length; i++)
              Expanded(child: _tab(i, icon(i), color(i))),
          ],
        ),
        // The copy moves in the opposite direction within the lens, so
        // the icons stay registered with their tabs throughout the drag.
        if (blend > 0)
          Positioned(
            left: left,
            top: 0,
            bottom: 0,
            width: width,
            child: ExcludeSemantics(
              child: ClipRRect(
                borderRadius: _pill,
                child: Stack(
                  children: [
                    Positioned(
                      top: 0,
                      bottom: 0,
                      left: -left,
                      width: width * widget.items.length,
                      child: Row(
                        children: [
                          for (var i = 0; i < widget.items.length; i++)
                            Expanded(child: icon(i, copy: true)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _tab(int i, Widget icon, Color color) {
    final item = widget.items[i];
    final selected = i == widget.index;
    return Semantics(
      label: item.label,
      selected: selected,
      button: true,
      excludeSemantics: true,
      onTap: () => widget.onChanged(i),
      child: Stack(
        alignment: Alignment.center,
        fit: StackFit.expand,
        children: [
          icon,
          Positioned(
            bottom: 5,
            child: AnimatedOpacity(
              opacity: _held && !_disableAnimations ? 0 : 1,
              duration: _disableAnimations
                  ? Duration.zero
                  : const Duration(milliseconds: 150),
              child: Text(
                item.label,
                textScaler: MediaQuery.textScalerOf(context)
                    .clamp(maxScaleFactor: 1.3),
                style: TextStyle(
                  color: color,
                  fontSize: 10,
                  height: 1.2,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Glass extends StatelessWidget {
  const _Glass({required this.blend});
  final double blend;

  @override
  Widget build(BuildContext context) {
    Color tone(double alpha) => Color.lerp(
      const Color(0xCCEAE8E1),
      const Color(0xFFFFFFFF).withValues(alpha: alpha),
      blend,
    )!;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: _pill,
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [tone(.78), tone(.42), tone(.65)],
        ),
        boxShadow: [
          BoxShadow(
            color: _ink.withValues(alpha: .12 * blend),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: CustomPaint(foregroundPainter: _Rim(blend: blend)),
    );
  }
}

class _Rim extends CustomPainter {
  const _Rim({this.blend});
  final double? blend;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final colors = blend == null
        ? const [Color(0xE6FFFFFF), Color(0xFFDDD9CE)]
        : [
            Color.lerp(
              const Color(0xAAFFFFFF),
              const Color(0xFFFFFFFF),
              blend!,
            )!,
            Color.lerp(
              const Color(0x00FFFFFF),
              const Color(0xDDFFFFFF),
              blend!,
            )!,
          ];
    final stroke = 1 + .4 * (blend ?? 0);
    canvas.drawRRect(
      _pill.toRRect(rect.deflate(stroke / 2)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: colors,
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_Rim oldDelegate) => blend != oldDelegate.blend;
}

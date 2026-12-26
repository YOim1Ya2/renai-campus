import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui show FilterQuality, FragmentProgram, ImageFilter, lerpDouble;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/gestures.dart' show kPrimaryButton;
import 'package:flutter/physics.dart' show SpringDescription, SpringSimulation, Tolerance;
import 'package:flutter/scheduler.dart' show SchedulerBinding;
import 'package:flutter/widgets.dart';

import 'paper_haptics.dart';

const _lightInk = Color(0xFF181816);
const _lightMuted = Color(0xFF6E6C66);
const _darkInk = Color(0xFFF5F5F5);
const _darkMuted = Color(0xFF9E9B94);

const _dockHeight = 64.0;
const _trackInset = 4.0;
const _trackHeight = _dockHeight - _trackInset * 2; // 56.0
const _pill = BorderRadius.all(Radius.circular(55));
const _restingRadius = 17.0;
const _lensRadius = 19.0;
const _restingPill = BorderRadius.all(Radius.circular(_restingRadius));
const _trackTime = Duration(milliseconds: 65);
const _dockCurve = Cubic(0.22, 1.0, 0.36, 1.0);
const _breakoutY = 3.0; // Breaks out 3px above & 3px below dock outer rim (+6px total)
const _breakoutX = 3.0; // Breaks out 3px left & 3px right (+6px total)

// Jelly physics: restrained underdamped 2nd-order springs (ζ ≈ 0.49 for wobble).
const _jellySpring = SpringDescription(mass: 1.0, stiffness: 420.0, damping: 20.0);
const _lensLiftSpring = SpringDescription(mass: 1.0, stiffness: 420.0, damping: 24.0);
const _springTolerance = Tolerance(distance: 0.0002, velocity: 0.005);
const _maxJellyStretchX = 0.064; // +6.4% horizontal stretch at peak drag speed
const _maxJellySquashY = 0.046; // -4.6% vertical squash (approx. area-conserving)
const _minJellyOvershoot = -0.58; // Bounds peak inverse overshoot to ~-3.7% X / +2.7% Y

class PrismLiquidDock extends StatefulWidget {
  const PrismLiquidDock({
    super.key,
    required int index,
    required this.items,
    required this.onChanged,
    this.brightness = Brightness.light,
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
    this.brightness = Brightness.light,
  }) : _index = null,
       assert(items.length == 4);

  final int? _index;
  final ValueListenable<int>? selection;
  int get index => selection?.value ?? _index!;
  final List<({IconData icon, String label})> items;
  final ValueChanged<int> onChanged;
  final Brightness brightness;

  @override
  State<PrismLiquidDock> createState() => _PrismLiquidDockState();
}

class _PrismLiquidDockState extends State<PrismLiquidDock>
    with TickerProviderStateMixin {
  static ui.FragmentProgram? _cachedProgram;
  static bool _shaderLoadStarted = false;

  final _dockKey = GlobalKey();
  final _trackKey = GlobalKey();

  // Use tab units rather than pixels so a resize never changes the selection.
  late final _position = AnimationController.unbounded(
    vsync: this,
    value: widget.index.toDouble(),
    animationBehavior: AnimationBehavior.normal,
  );
  late final _lens = AnimationController.unbounded(
    vsync: this,
    value: 0.0,
    animationBehavior: AnimationBehavior.normal,
  );
  // Signed horizontal jelly deformation strain:
  // > 0 stretches X / squashes Y during drag; < 0 is restrained anti-phase rebound.
  late final _jelly = AnimationController.unbounded(
    vsync: this,
    value: 0.0,
    animationBehavior: AnimationBehavior.normal,
  );
  late final _motion = Listenable.merge([_position, _lens, _jelly]);
  int? _pointer;
  int _nearest = 0;
  double _target = 0;
  bool _pendingFrame = false;
  bool _disableAnimations = false;
  bool _hadDragMotion = false;
  double? _lastPointerX;
  Duration? _lastPointerTime;
  double _lastDragDir = 0.0;
  double _smoothedSpeed = 0.0;
  Timer? _dragIdleTimer;
  Rect? _lastDockRectPx;
  bool _rectSyncScheduled = false;
  bool get _held => _pointer != null;
  bool get _useShader =>
      ui.ImageFilter.isShaderFilterSupported &&
      _cachedProgram != null &&
      !_disableAnimations;

  @override
  void initState() {
    super.initState();
    widget.selection?.addListener(_onSelection);
    _ensureShaderLoaded();
  }

  void _ensureShaderLoaded() {
    if (!ui.ImageFilter.isShaderFilterSupported) return;
    if (_cachedProgram != null || _shaderLoadStarted) return;
    _shaderLoadStarted = true;
    unawaited(
      ui.FragmentProgram.fromAsset('shaders/liquid_glass.frag')
          .then((program) {
            _cachedProgram = program;
            if (mounted) setState(() {});
          })
          .catchError((_) {
            // Gracefully fall back to simulated liquid glass if shader fails.
          }),
    );
  }

  void _onSelection() {
    if (!_held) _snap(widget.index);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _disableAnimations = MediaQuery.disableAnimationsOf(context);
    if (_disableAnimations) {
      _dragIdleTimer?.cancel();
      _dragIdleTimer = null;
      _hadDragMotion = false;
      _smoothedSpeed = 0.0;
      _position.value = widget.index.toDouble();
      _lens.value = 0;
      _jelly.value = 0;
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
    _dragIdleTimer?.cancel();
    widget.selection?.removeListener(_onSelection);
    _position.dispose();
    _lens.dispose();
    _jelly.dispose();
    super.dispose();
  }

  void _snap(int index) {
    if (_disableAnimations) {
      _position.value = index.toDouble();
      return;
    }
    _position.animateTo(
      index.toDouble(),
      duration: const Duration(milliseconds: 260),
      curve: _dockCurve,
    );
  }

  void _reboundJelly({double impulseVelocity = 0.0}) {
    if (_disableAnimations) {
      _jelly.value = 0.0;
      _hadDragMotion = false;
      return;
    }
    if (_jelly.value.abs() < 0.01 && impulseVelocity.abs() < 0.05) {
      _jelly.value = 0.0;
      if (!_held) _hadDragMotion = false;
      return;
    }
    final sim = SpringSimulation(
      _jellySpring,
      _jelly.value,
      0.0,
      impulseVelocity.clamp(-11.0, 4.0),
      tolerance: _springTolerance,
    );
    _jelly.animateWith(sim).whenCompleteOrCancel(() {
      if (mounted && !_held && _jelly.value.abs() < 0.02) {
        _hadDragMotion = false;
      }
    });
  }

  void _driveDragJelly(PointerEvent event, {bool crossedTab = false}) {
    final prevX = _lastPointerX;
    final prevTime = _lastPointerTime;
    final curX = event.localPosition.dx;
    final curTime = event.timeStamp;
    _lastPointerX = curX;
    _lastPointerTime = curTime;
    if (_disableAnimations || prevX == null || prevTime == null) return;

    final dx = curX - prevX;
    if (dx.abs() < 0.5) return;

    final dtUs = (curTime - prevTime).inMicroseconds;
    final dt = dtUs > 0 ? (dtUs / 1000000.0).clamp(0.004, 0.05) : 0.016;
    final speedPxPerSec = dx.abs() / dt;
    final normalized = (speedPxPerSec / 650.0).clamp(0.0, 1.0);
    final dir = dx > 0 ? 1.0 : -1.0;

    // Detect sharp direction reversal mid-drag and kick a subtle Q-bounce pulse.
    final reversed =
        _lastDragDir != 0.0 && dir != _lastDragDir && _smoothedSpeed > 0.25;
    _lastDragDir = dir;
    _hadDragMotion = true;
    _smoothedSpeed = ui.lerpDouble(_smoothedSpeed, normalized, 0.45)!;

    if (reversed) {
      final sim = SpringSimulation(
        _jellySpring,
        _jelly.value,
        normalized,
        -6.5,
        tolerance: _springTolerance,
      );
      _jelly.animateWith(sim);
    } else {
      final target = crossedTab
          ? math.min(_smoothedSpeed + 0.08, 1.0)
          : _smoothedSpeed;
      // Frame-rate-independent exponential smoothing during continuous drag so
      // 60/120Hz PointerMoveEvents never freeze by restarting animateTo().
      final alpha = 1.0 - math.exp(-dt / 0.028);
      if (_jelly.isAnimating) _jelly.stop();
      _jelly.value = ui.lerpDouble(_jelly.value, target, alpha)!;
    }

    _dragIdleTimer?.cancel();
    _dragIdleTimer = Timer(const Duration(milliseconds: 55), () {
      if (!mounted || !_held || _disableAnimations) return;
      final kick = -3.8 * _smoothedSpeed.clamp(0.0, 1.0);
      _smoothedSpeed = 0.0;
      _reboundJelly(impulseVelocity: kick);
    });
  }

  void _track(PointerEvent event, double width, {bool isMove = false}) {
    if (event.pointer != _pointer) return;
    final n = (event.localPosition.dx / width - .5).clamp(0.0, 3.0);
    final crossedTab = _nearest != n.round();
    if (crossedTab) {
      _nearest = n.round();
      PaperHaptics.tick();
    }
    if (isMove) _driveDragJelly(event, crossedTab: crossedTab);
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
    _dragIdleTimer?.cancel();
    _pointer = event.pointer;
    _nearest = widget.index;
    _hadDragMotion = false;
    _lastPointerX = event.localPosition.dx;
    _lastPointerTime = event.timeStamp;
    _lastDragDir = 0.0;
    _smoothedSpeed = 0.0;
    _track(event, width);
    if (_disableAnimations) return;
    _lens.animateWith(
      SpringSimulation(
        _lensLiftSpring,
        _lens.value,
        1.0,
        _lens.velocity,
        tolerance: _springTolerance,
      ),
    );
  }

  void _end(PointerEvent event, double width, {bool cancel = false}) {
    if (event.pointer != _pointer) return;
    _dragIdleTimer?.cancel();
    _dragIdleTimer = null;
    if (!cancel) _track(event, width);
    final wasDrag = _hadDragMotion;
    final releaseKick = wasDrag
        ? -4.5 * math.max(_smoothedSpeed, _jelly.value.clamp(0.0, 1.0))
        : 0.0;
    _pointer = null;
    _lastPointerX = null;
    _lastPointerTime = null;
    _lastDragDir = 0.0;
    _smoothedSpeed = 0.0;
    if (!_disableAnimations) {
      if (wasDrag) {
        _lens.animateWith(
          SpringSimulation(
            _lensLiftSpring,
            _lens.value,
            0.0,
            _lens.velocity,
            tolerance: _springTolerance,
          ),
        );
        _reboundJelly(impulseVelocity: releaseKick);
      } else {
        // Quick tap: immediately collapse lens and keep jelly strain at zero
        // so normal taps never stretch horizontally (_held guard preserved).
        _lens.value = 0.0;
        _jelly.value = 0.0;
        _hadDragMotion = false;
      }
    }
    final target = cancel ? widget.index : _nearest;
    if (target == widget.index) {
      _snap(target);
    } else {
      widget.onChanged(target);
    }
  }

  bool _rectDiffers(Rect? a, Rect? b) {
    if (a == null && b == null) return false;
    if (a == null || b == null) return true;
    return (a.left - b.left).abs() > 0.5 ||
        (a.top - b.top).abs() > 0.5 ||
        (a.width - b.width).abs() > 0.5 ||
        (a.height - b.height).abs() > 0.5;
  }

  void _scheduleDockRectSync(double dpr) {
    if (_rectSyncScheduled || !_useShader) return;
    _rectSyncScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _rectSyncScheduled = false;
      if (!mounted || !_useShader) return;
      final measured = _globalPhysicalRect(_dockKey, dpr);
      if (_rectDiffers(measured, _lastDockRectPx)) {
        setState(() => _lastDockRectPx = measured);
      }
    });
  }

  Rect? _globalPhysicalRect(GlobalKey key, double dpr) {
    final obj = key.currentContext?.findRenderObject();
    if (obj is! RenderBox || !obj.attached || !obj.hasSize || obj.size.isEmpty) {
      return null;
    }
    final origin = obj.localToGlobal(Offset.zero);
    return Rect.fromLTWH(
      origin.dx * dpr,
      origin.dy * dpr,
      obj.size.width * dpr,
      obj.size.height * dpr,
    );
  }

  ui.ImageFilter? _buildShaderFilter({
    required Rect? rectPx,
    required double mode,
    required double dpr,
    required bool dark,
    required double strength,
    required double cornerRadiusPx,
    double velocityNorm = 0.0,
  }) {
    final program = _cachedProgram;
    if (!ui.ImageFilter.isShaderFilterSupported ||
        program == null ||
        _disableAnimations ||
        rectPx == null) {
      return null;
    }
    final shader = program.fragmentShader();
    // u_size (0, 1) is auto-bound by the engine to the backdrop texture size.
    shader
      ..setFloat(0, rectPx.width)
      ..setFloat(1, rectPx.height)
      ..setFloat(2, rectPx.left)
      ..setFloat(3, rectPx.top)
      ..setFloat(4, rectPx.width)
      ..setFloat(5, rectPx.height)
      ..setFloat(6, mode)
      ..setFloat(7, dpr)
      ..setFloat(8, dark ? 1.0 : 0.0)
      ..setFloat(9, strength)
      ..setFloat(10, cornerRadiusPx)
      ..setFloat(11, velocityNorm)
      ..setFloat(12, 0.0)
      ..setFloat(13, 0.0);
    return ui.ImageFilter.shader(shader, filterQuality: ui.FilterQuality.low);
  }

  @override
  Widget build(BuildContext context) {
    final dark = widget.brightness == Brightness.dark;
    // Subscribe to viewport metrics so Android edge-to-edge WindowInsets
    // changes trigger a rebuild and re-measure _dockKey instead of keeping a
    // stale physical rect.
    MediaQuery.paddingOf(context);
    MediaQuery.sizeOf(context);
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final dockRectPx = _useShader ? _globalPhysicalRect(_dockKey, dpr) : null;
    if (_useShader) {
      _lastDockRectPx = dockRectPx;
      _scheduleDockRectSync(dpr);
    }
    final dockFilter = _buildShaderFilter(
      rectPx: dockRectPx,
      mode: 0.0,
      dpr: dpr,
      dark: dark,
      strength: 1.0,
      cornerRadiusPx: (_dockHeight / 2) * dpr,
    );

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
        // Attach _dockKey strictly inside margin so _globalPhysicalRect matches
        // the exact ClipRRect glass bounds (width without 40px horizontal margin,
        // height = 64px without 12px bottom margin).
        child: SizedBox(
          key: _dockKey,
          height: _dockHeight,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: _pill,
              boxShadow: [
                BoxShadow(
                  color: dark
                      ? const Color(0x47000000)
                      : const Color(0x14181816),
                  blurRadius: 22,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            // Never clip the outer Stack so the breakout crystal lens can overflow
            // above and below the dock frame during drag interactions.
            child: Stack(
              fit: StackFit.expand,
              clipBehavior: Clip.none,
              children: [
                // Layer 1: Dock body transparent refractive glass (Mode A),
                // individually clipped to the outer capsule shape.
                ClipRRect(
                  borderRadius: _pill,
                  child: BackdropFilter(
                    filter:
                        dockFilter ??
                        ui.ImageFilter.blur(sigmaX: 14, sigmaY: 14),
                    child: CustomPaint(
                      foregroundPainter: _DockRim(dark: dark),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: dockFilter != null
                              ? null
                              : LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: dark
                                      ? const [
                                          Color(0x661E1E1C),
                                          Color(0x571E1E1C),
                                        ]
                                      : const [
                                          Color(0x52FCFBF8),
                                          Color(0x42FCFBF8),
                                        ],
                                ),
                        ),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(_trackInset),
                  child: LayoutBuilder(
                    builder: (context, bounds) {
                      final width = bounds.maxWidth / widget.items.length;
                      return Listener(
                        key: _trackKey,
                        behavior: HitTestBehavior.opaque,
                        onPointerDown: (event) => _start(event, width),
                        onPointerMove: (event) =>
                            _track(event, width, isMove: true),
                        onPointerUp: (event) => _end(event, width),
                        onPointerCancel: (event) =>
                            _end(event, width, cancel: true),
                        child: AnimatedBuilder(
                          animation: _motion,
                          builder: (context, _) => _trackView(
                            width: width,
                            dark: dark,
                            dpr: dpr,
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _trackView({
    required double width,
    required bool dark,
    required double dpr,
  }) {
    final n = _position.value;
    final left = n * width;
    final rawLens = _disableAnimations ? 0.0 : _lens.value;
    final lensT = rawLens.clamp(0.0, 1.0);
    final curvedT = _disableAnimations
        ? 0.0
        : _dockCurve.transform(lensT).clamp(0.0, 1.0);

    // Subtle lift overshoot from the underdamped lift spring (never negative on rest).
    final liftBounce = _disableAnimations
        ? 0.0
        : (rawLens - lensT).clamp(-0.04, 0.035);

    // Strictly guard horizontal jelly stretch/wobble behind _held or active
    // post-drag spring rebound so a normal quick tap never stretches horizontally.
    final jelly = _disableAnimations
        ? 0.0
        : _jelly.value.clamp(_minJellyOvershoot, 1.0);
    final activeJelly = (_held || _hadDragMotion) ? jelly : 0.0;
    final swell = 0.035 * curvedT;
    final scaleX =
        (1.0 + swell + liftBounce + activeJelly * _maxJellyStretchX).clamp(
          0.95,
          1.11,
        );
    final scaleY =
        (1.0 + swell + liftBounce - activeJelly * _maxJellySquashY).clamp(
          0.94,
          1.08,
        );

    final muted = dark ? _darkMuted : _lightMuted;
    final ink = dark ? _darkInk : _lightInk;

    // Compact squircle breakout lens geometry relative to the padded 56px inner track.
    final padY = _trackInset + _breakoutY; // 7px above & below inner track (= 3px past dock rim)
    final lensW = width + _breakoutX * 2 * curvedT;
    final lensH = _trackHeight + padY * 2 * curvedT;
    final lensLeft = left - _breakoutX * curvedT;
    final lensTop = -padY * curvedT;
    final lensRect = Rect.fromLTWH(lensLeft, lensTop, lensW, lensH);
    final activeRadius = ui.lerpDouble(_restingRadius, _lensRadius, curvedT)!;

    // Compute physical screen rect for Mode B lens shader when active.
    ui.ImageFilter? lensFilter;
    if (lensT > 0.01 && _useShader) {
      final trackRectPx = _globalPhysicalRect(_trackKey, dpr);
      if (trackRectPx != null) {
        final scaledW = lensW * scaleX;
        final scaledH = lensH * scaleY;
        final cx = trackRectPx.left + (lensLeft + lensW / 2) * dpr;
        final cy = trackRectPx.top + (lensTop + lensH / 2) * dpr;
        final lensRectPx = Rect.fromCenter(
          center: Offset(cx, cy),
          width: scaledW * dpr,
          height: scaledH * dpr,
        );
        final lensRadiusPx =
            (activeRadius * math.min(scaleX, scaleY)).clamp(
              1.0,
              math.min(scaledW, scaledH) / 2,
            ) *
            dpr;
        lensFilter = _buildShaderFilter(
          rectPx: lensRectPx,
          mode: 1.0,
          dpr: dpr,
          dark: dark,
          strength: curvedT,
          cornerRadiusPx: lensRadiusPx,
          velocityNorm: _held ? (_position.velocity / 12).clamp(-1.0, 1.0) : 0.0,
        );
      }
    }

    final textScaler = MediaQuery.textScalerOf(context).clamp(
      maxScaleFactor: 1.3,
    );

    Widget tabIcon(int i, Color color, {bool selectedCopy = false}) {
      final distance = (n - i).abs();
      final proximity = (1 - distance).clamp(0.0, 1.0);
      final boost = selectedCopy ? 1.0 + 0.08 * proximity * curvedT : 1.0;
      return Transform.translate(
        offset: Offset(0, -7 * (1 - curvedT)),
        child: Transform.scale(
          scale: boost,
          child: Icon(widget.items[i].icon, size: 22, color: color),
        ),
      );
    }

    return Stack(
      clipBehavior: Clip.none,
      fit: StackFit.expand,
      children: [
        // Layer 2: Resting-state warm-white glass inner squircle (fades out as
        // the breakout crystal lens takes over).
        Positioned(
          left: left,
          top: 0,
          bottom: 0,
          width: width,
          child: Opacity(
            opacity: (1.0 - curvedT).clamp(0.0, 1.0),
            child: Transform.scale(
              key: const ValueKey('dock-lens'),
              scaleX: scaleX,
              scaleY: scaleY,
              child: _RestingCapsule(dark: dark),
            ),
          ),
        ),
        // Layer 3: All tab icons and labels in unselected muted ink.
        // Kept as the sole Semantics/Text tree so accessibility and finders
        // stay unambiguous (1 Text widget per tab).
        Row(
          children: [
            for (var i = 0; i < widget.items.length; i++)
              Expanded(
                child: _baseTab(
                  i: i,
                  icon: tabIcon(i, muted),
                  muted: muted,
                  textScaler: textScaler,
                ),
              ),
          ],
        ),
        // Layer 4: Selected-ink copy strictly clipped to the moving squircle
        // geometry, creating real-time half-icon/half-text ink sweep.
        Positioned.fill(
          child: ExcludeSemantics(
            child: IgnorePointer(
              child: ClipPath(
                clipper: _CapsuleClipper(
                  rect: _scaledRect(lensRect, scaleX, scaleY),
                  radiusX: activeRadius * scaleX,
                  radiusY: activeRadius * scaleY,
                ),
                child: Stack(
                  fit: StackFit.expand,
                  clipBehavior: Clip.none,
                  children: [
                    Row(
                      children: [
                        for (var i = 0; i < widget.items.length; i++)
                          Expanded(
                            child: Stack(
                              alignment: Alignment.center,
                              fit: StackFit.expand,
                              children: [
                                tabIcon(i, ink, selectedCopy: true),
                              ],
                            ),
                          ),
                      ],
                    ),
                    CustomPaint(
                      painter: _SelectedLabelPainter(
                        labels: [
                          for (final item in widget.items) item.label,
                        ],
                        color: ink,
                        selectedIndex: widget.index,
                        textScaler: textScaler,
                        direction: Directionality.of(context),
                        baseStyle: DefaultTextStyle.of(context).style,
                        labelOpacity: _held && !_disableAnimations ? 0.0 : 1.0,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        // Layer 5: Breakout crystal squircle lens (only active when lensT > 0.01)
        // placed above the icon/label layers so it refracts, subtly magnifies
        // and disperses both page backdrop and tab glyphs beneath it.
        if (lensT > 0.01)
          Positioned(
            left: lensLeft,
            top: lensTop,
            width: lensW,
            height: lensH,
            child: IgnorePointer(
              child: ExcludeSemantics(
                child: Transform.scale(
                  key: const ValueKey('dock-breakout-lens'),
                  scaleX: scaleX,
                  scaleY: scaleY,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(activeRadius),
                      boxShadow: [
                        BoxShadow(
                          color: dark
                              ? Color.fromRGBO(0, 0, 0, 0.30 * curvedT)
                              : Color.fromRGBO(24, 24, 22, 0.13 * curvedT),
                          blurRadius: 14 * curvedT,
                          offset: Offset(0, 4 * curvedT),
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(activeRadius),
                      child: lensFilter != null
                          ? BackdropFilter(
                              filter: lensFilter,
                              child: _CrystalLensRim(
                                dark: dark,
                                strength: curvedT,
                                radius: activeRadius,
                                hasShader: true,
                              ),
                            )
                          : _CrystalLensRim(
                              dark: dark,
                              strength: curvedT,
                              radius: activeRadius,
                              hasShader: false,
                            ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Rect _scaledRect(Rect rect, double scaleX, double scaleY) => Rect.fromCenter(
    center: rect.center,
    width: rect.width * scaleX,
    height: rect.height * scaleY,
  );

  Widget _baseTab({
    required int i,
    required Widget icon,
    required Color muted,
    required TextScaler textScaler,
  }) {
    final item = widget.items[i];
    final selected = i == widget.index;
    return Semantics(
      label: item.label,
      selected: selected,
      button: true,
      excludeSemantics: true,
      onTap: () {
        if (i != widget.index) PaperHaptics.tick();
        widget.onChanged(i);
      },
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
                textScaler: textScaler,
                style: TextStyle(
                  color: muted,
                  fontSize: selected ? 10.5 : 10,
                  height: 1.2,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RestingCapsule extends StatelessWidget {
  const _RestingCapsule({required this.dark});
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final gradient = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: dark
          ? const [Color(0x24FFFFFF), Color(0x17FFFFFF)]
          : const [Color(0xC7FCFBF8), Color(0x9EFCFBF8)],
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: _restingPill,
        gradient: gradient,
        border: Border.all(
          color: dark ? const Color(0x29FFFFFF) : const Color(0x26181816),
          width: 0.8,
        ),
        boxShadow: dark
            ? null
            : const [
                BoxShadow(
                  color: Color(0x0D181816),
                  blurRadius: 8,
                  offset: Offset(0, 2),
                ),
              ],
      ),
      child: dark
          ? null
          : const CustomPaint(foregroundPainter: _InnerTopHighlight()),
    );
  }
}

class _InnerTopHighlight extends CustomPainter {
  const _InnerTopHighlight();

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = _restingPill.toRRect(rect.deflate(0.4));
    canvas.drawRRect(
      rrect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xE6FFFFFF), Color(0x00FFFFFF)],
          stops: [0.0, 0.55],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_InnerTopHighlight oldDelegate) => false;
}

class _CrystalLensRim extends StatelessWidget {
  const _CrystalLensRim({
    required this.dark,
    required this.strength,
    required this.radius,
    required this.hasShader,
  });

  final bool dark;
  final double strength;
  final double radius;
  final bool hasShader;

  @override
  Widget build(BuildContext context) {
    final borderRadius = BorderRadius.circular(radius);
    // Keep tint ultra-clear (<= 0.08 light, <= 0.12 dark). When shader is active,
    // tint is already mixed in GLSL so this only draws the crisp rim overlay.
    final fallbackTint = hasShader
        ? null
        : LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: dark
                ? [
                    Color.fromRGBO(255, 255, 255, 0.10 * strength),
                    Color.fromRGBO(30, 30, 28, 0.08 * strength),
                  ]
                : [
                    Color.fromRGBO(252, 251, 248, 0.08 * strength),
                    Color.fromRGBO(252, 251, 248, 0.04 * strength),
                  ],
          );
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        gradient: fallbackTint,
        border: Border.all(
          color: dark
              ? Color.fromRGBO(255, 255, 255, 0.34 * strength)
              : Color.fromRGBO(255, 255, 255, 0.82 * strength),
          width: 1.0,
        ),
      ),
    );
  }
}

class _DockRim extends CustomPainter {
  const _DockRim({required this.dark});
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final colors = dark
        ? const [Color(0x2EFFFFFF), Color(0x14FFFFFF)]
        : const [Color(0xCCFFFFFF), Color(0x1A181816)];
    canvas.drawRRect(
      _pill.toRRect(rect.deflate(0.5)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: colors,
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_DockRim oldDelegate) => dark != oldDelegate.dark;
}

class _CapsuleClipper extends CustomClipper<Path> {
  const _CapsuleClipper({
    required this.rect,
    required this.radiusX,
    required this.radiusY,
  });
  final Rect rect;
  final double radiusX;
  final double radiusY;

  @override
  Path getClip(Size size) => Path()
    ..addRRect(RRect.fromRectXY(rect, radiusX, radiusY));

  @override
  bool shouldReclip(_CapsuleClipper oldClipper) =>
      rect != oldClipper.rect ||
      radiusX != oldClipper.radiusX ||
      radiusY != oldClipper.radiusY;
}

class _SelectedLabelPainter extends CustomPainter {
  const _SelectedLabelPainter({
    required this.labels,
    required this.color,
    required this.selectedIndex,
    required this.textScaler,
    required this.direction,
    required this.baseStyle,
    required this.labelOpacity,
  });

  final List<String> labels;
  final Color color;
  final int selectedIndex;
  final TextScaler textScaler;
  final TextDirection direction;
  final TextStyle baseStyle;
  final double labelOpacity;

  @override
  void paint(Canvas canvas, Size size) {
    if (labelOpacity <= 0.001 || labels.isEmpty) return;
    final slotWidth = size.width / labels.length;
    final paintedColor = color.withValues(alpha: color.a * labelOpacity);
    for (var i = 0; i < labels.length; i++) {
      final selected = i == selectedIndex;
      final style = baseStyle.copyWith(
        color: paintedColor,
        fontSize: selected ? 10.5 : 10,
        height: 1.2,
        fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
      );
      final painter = TextPainter(
        text: TextSpan(text: labels[i], style: style),
        textDirection: direction,
        textScaler: textScaler,
      )..layout();
      final dx = i * slotWidth + (slotWidth - painter.width) / 2;
      final dy = size.height - 5 - painter.height;
      painter.paint(canvas, Offset(dx, dy));
      painter.dispose();
    }
  }

  @override
  bool shouldRepaint(_SelectedLabelPainter oldDelegate) =>
      color != oldDelegate.color ||
      selectedIndex != oldDelegate.selectedIndex ||
      labelOpacity != oldDelegate.labelOpacity ||
      textScaler != oldDelegate.textScaler ||
      baseStyle != oldDelegate.baseStyle;
}

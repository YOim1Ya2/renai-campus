import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui show FilterQuality, FragmentProgram, ImageFilter, lerpDouble;

import 'package:flutter/foundation.dart' show ValueListenable, visibleForTesting;
import 'package:flutter/gestures.dart' show kPrimaryButton;
import 'package:flutter/physics.dart' show SpringDescription, SpringSimulation, Tolerance;
import 'package:flutter/scheduler.dart' show SchedulerBinding;
import 'package:flutter/widgets.dart';

import 'paper_haptics.dart';
import 'reduced_glass.dart';

const _lightInk = Color(0xFF181816);
const _lightMuted = Color(0xFF64615A);
const _darkInk = Color(0xFFF5F5F5);
const _darkMuted = Color(0xFF9E9B94);

const _dockHeight = 64.0;
const _trackInset = 4.0;
const _trackHeight = _dockHeight - _trackInset * 2; // 56.0
const _restingInsetX = 0.0; // Strictly concentric: uniform 4px inset on all sides
const _pill = BorderRadius.all(Radius.circular(_dockHeight / 2)); // 32.0
const _restingRadius = _trackHeight / 2; // 28.0 (concentric: 32 - 4)
const _restingPill = BorderRadius.all(Radius.circular(_restingRadius));
const _trackTime = Duration(milliseconds: 65);
const _dockCurve = Cubic(0.22, 1.0, 0.36, 1.0);
const _breakoutY = 1.55; // Converged ~14.6% total overflow (5.45 vs 6.38px local) to hug the 1.04x dock
const _dragHeight = _dockHeight + _breakoutY * 2; // 67.1 (~69.45px local / ~72.23px on-screen at 1.04x)
const _dragWidthFactor = 1.22; // 1.18 ~ 1.24 * slotWidth
const _dragAspectFloor = 1.62; // Elongated iOS 26 pill ratio (1.60 : 1 ~ 1.75 : 1)
const _edgeOverflowX = 4.0; // Smooth rim limit past outer dock left/right edge

// Outer dock synchronized breathing & elastic follow drift.
const _dockHoldScale = 1.04; // 1.038 ~ 1.042 during hold / drag
const _dockTapPeakScale = 1.018; // Restrained single-tap pulse: 1.0 -> 1.018 -> 1.0
const _dockTapPulseDuration = Duration(milliseconds: 195);
const _maxDockDriftX = 2.5; // Smoothly damped ±2.0 ~ 3.0px horizontal follow drift

// Jelly physics: restrained underdamped 2nd-order spring (ζ ≈ 0.51 for wobble).
const _jellySpring = SpringDescription(mass: 1.0, stiffness: 420.0, damping: 21.0);
const _lensLiftSpring = SpringDescription(mass: 1.0, stiffness: 420.0, damping: 24.0);
const _springTolerance = Tolerance(distance: 0.0002, velocity: 0.005);
const _maxJellyStretchX = 0.055; // +5.5% horizontal stretch at peak drag speed
const _maxJellySquashY = 0.038; // -3.8% vertical squash (approx. volume-conserving)
const _minJellyOvershoot = -0.52; // Bounds peak inverse overshoot to ~-2.86% X / +1.98% Y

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
  final List<({IconData icon, IconData activeIcon, String label})> items;
  final ValueChanged<int> onChanged;
  final Brightness brightness;

  @visibleForTesting
  static ValueChanged<Rect>? debugOnShaderRectResolved;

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
  // Synchronized outer dock scale & horizontal elastic drift.
  late final _dockScale = AnimationController.unbounded(
    vsync: this,
    value: 1.0,
    animationBehavior: AnimationBehavior.normal,
  );
  late final _dockDriftX = AnimationController.unbounded(
    vsync: this,
    value: 0.0,
    animationBehavior: AnimationBehavior.normal,
  );
  late final _tapPulse = AnimationController(
    vsync: this,
    duration: _dockTapPulseDuration,
  )..addListener(_onTapPulseTick);
  Animation<double>? _tapPulseAnim;
  Animation<double>? _routeAnimation;
  Animation<double>? _routeSecondaryAnimation;
  late Listenable _dockMotion = Listenable.merge([_dockScale, _dockDriftX]);
  late final _motion = Listenable.merge([
    _position,
    _lens,
    _jelly,
    _dockScale,
    _dockDriftX,
  ]);
  int? _pointer;
  int _nearest = 0;
  double _target = 0;
  bool _pendingFrame = false;
  bool _disableAnimations = false;
  bool _reducedGlass = false;
  bool _hadDragMotion = false;
  double? _dragStartX;
  double? _lastPointerX;
  Duration? _lastPointerTime;
  double _lastDragDir = 0.0;
  double _smoothedSpeed = 0.0;
  Timer? _dragIdleTimer;
  Rect? _lastDockRectPx;
  double _lastDpr = 1.0;
  bool _rectSyncScheduled = false;
  bool get _held => _pointer != null;
  double get _currentDockScale =>
      _disableAnimations ? 1.0 : _dockScale.value.clamp(0.985, 1.055);
  double get _currentDockDriftX =>
      _disableAnimations ? 0.0 : _dockDriftX.value.clamp(-3.2, 3.2);
  bool get _useShader =>
      ui.ImageFilter.isShaderFilterSupported &&
      _cachedProgram != null &&
      !_disableAnimations &&
      !_reducedGlass;
  bool get _trackDockRect =>
      _useShader || PrismLiquidDock.debugOnShaderRectResolved != null;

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
    _reducedGlass = ReducedGlassScope.of(context);
    _lastDpr = MediaQuery.devicePixelRatioOf(context);
    _syncRouteAnimations(context);
    if (_disableAnimations) {
      _dragIdleTimer?.cancel();
      _dragIdleTimer = null;
      _tapPulse.stop();
      _tapPulseAnim = null;
      _hadDragMotion = false;
      _dragStartX = null;
      _smoothedSpeed = 0.0;
      _position.value = widget.index.toDouble();
      _lens.value = 0;
      _jelly.value = 0;
      _dockScale.value = 1.0;
      _dockDriftX.value = 0.0;
    }
  }

  void _onTapPulseTick() {
    final anim = _tapPulseAnim;
    if (anim == null || _disableAnimations) return;
    _dockScale.value = _tapPulse.isCompleted ? 1.0 : anim.value;
    if (_tapPulse.isCompleted) _tapPulseAnim = null;
  }

  void _triggerTapPulse() {
    if (_disableAnimations) {
      _dockScale.value = 1.0;
      return;
    }
    _tapPulse.stop();
    final start = _dockScale.value;
    if (start >= _dockTapPeakScale) {
      // If a brief press already lifted past 1.018, settle smoothly without a double-bump.
      _tapPulseAnim = Tween(begin: start, end: 1.0)
          .chain(CurveTween(curve: Curves.easeOutCubic))
          .animate(_tapPulse);
    } else {
      _tapPulseAnim = TweenSequence<double>([
        TweenSequenceItem(
          tween: Tween(begin: start, end: _dockTapPeakScale)
              .chain(CurveTween(curve: Curves.easeOutCubic)),
          weight: 38,
        ),
        TweenSequenceItem(
          tween: Tween(begin: _dockTapPeakScale, end: 1.0)
              .chain(CurveTween(curve: Curves.easeInOutCubic)),
          weight: 62,
        ),
      ]).animate(_tapPulse);
    }
    _tapPulse.forward(from: 0.0);
  }

  void _updateDockDrift(double localX, double slotWidth, {bool isMove = false}) {
    if (_disableAnimations) return;
    final trackW = slotWidth * widget.items.length;
    if (trackW <= 0) return;
    final centerRatio = ((localX / trackW) * 2.0 - 1.0).clamp(-1.0, 1.0);
    final startX = _dragStartX;
    final dragRatio = isMove && startX != null
        ? ((localX - startX) / (trackW * 0.35)).clamp(-1.0, 1.0)
        : 0.0;
    final raw = isMove
        ? centerRatio * 0.35 + dragRatio * 0.85
        : centerRatio * 0.32;
    // Soft hyperbolic saturation keeps outer glass drift gracefully inside ±2.5px.
    final target = _maxDockDriftX * (raw / (1.0 + raw.abs() * 0.25)).clamp(-1.0, 1.0);
    if (isMove) {
      if (_dockDriftX.isAnimating) _dockDriftX.stop();
      _dockDriftX.value = ui.lerpDouble(_dockDriftX.value, target, 0.32)!;
    } else {
      _dockDriftX.animateWith(
        SpringSimulation(
          _lensLiftSpring,
          _dockDriftX.value,
          target,
          _dockDriftX.velocity,
          tolerance: _springTolerance,
        ),
      );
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

  void _syncRouteAnimations(BuildContext context) {
    final route = ModalRoute.of(context);
    final nextPrimary = route?.animation;
    final nextSecondary = route?.secondaryAnimation;
    if (nextPrimary == _routeAnimation &&
        nextSecondary == _routeSecondaryAnimation) {
      return;
    }
    _routeAnimation?.removeStatusListener(_onRouteAnimationStatus);
    _routeSecondaryAnimation?.removeStatusListener(_onRouteAnimationStatus);
    _routeAnimation = nextPrimary;
    _routeSecondaryAnimation = nextSecondary;
    _routeAnimation?.addStatusListener(_onRouteAnimationStatus);
    _routeSecondaryAnimation?.addStatusListener(_onRouteAnimationStatus);
    _dockMotion = Listenable.merge([
      _dockScale,
      _dockDriftX,
      ?_routeAnimation,
      ?_routeSecondaryAnimation,
    ]);
  }

  void _onRouteAnimationStatus(AnimationStatus status) {
    if (!mounted) return;
    if (status == AnimationStatus.completed ||
        status == AnimationStatus.dismissed) {
      _scheduleDockRectSync(_lastDpr);
    }
  }

  @override
  void dispose() {
    _dragIdleTimer?.cancel();
    _routeAnimation?.removeStatusListener(_onRouteAnimationStatus);
    _routeSecondaryAnimation?.removeStatusListener(_onRouteAnimationStatus);
    widget.selection?.removeListener(_onSelection);
    _tapPulse.removeListener(_onTapPulseTick);
    _tapPulse.dispose();
    _dockScale.dispose();
    _dockDriftX.dispose();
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
      impulseVelocity.clamp(-9.0, 3.5),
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
        -5.2,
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
      final kick = -3.2 * _smoothedSpeed.clamp(0.0, 1.0);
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
    if (isMove) {
      _driveDragJelly(event, crossedTab: crossedTab);
      _updateDockDrift(event.localPosition.dx, width, isMove: true);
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
    _dragIdleTimer?.cancel();
    _tapPulse.stop();
    _tapPulseAnim = null;
    _pointer = event.pointer;
    _nearest = widget.index;
    _hadDragMotion = false;
    _dragStartX = event.localPosition.dx;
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
    _dockScale.animateWith(
      SpringSimulation(
        _lensLiftSpring,
        _dockScale.value,
        _dockHoldScale,
        _dockScale.velocity,
        tolerance: _springTolerance,
      ),
    );
    _updateDockDrift(event.localPosition.dx, width);
  }

  void _end(PointerEvent event, double width, {bool cancel = false}) {
    if (event.pointer != _pointer) return;
    _dragIdleTimer?.cancel();
    _dragIdleTimer = null;
    if (!cancel) _track(event, width);
    final wasDrag = _hadDragMotion;
    final releaseKick = wasDrag
        ? -3.6 * math.max(_smoothedSpeed, _jelly.value.clamp(0.0, 1.0))
        : 0.0;
    _pointer = null;
    _dragStartX = null;
    _lastPointerX = null;
    _lastPointerTime = null;
    _lastDragDir = 0.0;
    _smoothedSpeed = 0.0;
    final target = cancel ? widget.index : _nearest;
    if (!_disableAnimations) {
      _dockDriftX.animateWith(
        SpringSimulation(
          _lensLiftSpring,
          _dockDriftX.value,
          0.0,
          _dockDriftX.velocity,
          tolerance: _springTolerance,
        ),
      );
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
        _dockScale.animateWith(
          SpringSimulation(
            _lensLiftSpring,
            _dockScale.value,
            1.0,
            _dockScale.velocity,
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
        if (!cancel && target != widget.index) {
          _triggerTapPulse();
        } else {
          _dockScale.animateWith(
            SpringSimulation(
              _lensLiftSpring,
              _dockScale.value,
              1.0,
              _dockScale.velocity,
              tolerance: _springTolerance,
            ),
          );
        }
      }
    }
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
    if (_rectSyncScheduled || !_trackDockRect) return;
    _rectSyncScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _rectSyncScheduled = false;
      if (!mounted || !_trackDockRect) return;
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

  Rect? _transformedPhysicalRect(Rect? basePx, double dockScale, double driftX, double dpr) {
    if (basePx == null) return null;
    final center = Offset(basePx.center.dx + driftX * dpr, basePx.center.dy);
    return Rect.fromCenter(
      center: center,
      width: basePx.width * dockScale,
      height: basePx.height * dockScale,
    );
  }

  @override
  Widget build(BuildContext context) {
    final dark = widget.brightness == Brightness.dark;
    // Subscribe to stable viewport metrics (viewPadding, not dynamic IME
    // padding) so orientation/system-bar changes re-measure _dockKey while
    // IME open/close never shifts the dock or re-uploads shader uniforms.
    final viewPadding = MediaQuery.viewPaddingOf(context);
    MediaQuery.sizeOf(context);
    final dpr = MediaQuery.devicePixelRatioOf(context);
    _lastDpr = dpr;
    if (_trackDockRect) {
      _scheduleDockRectSync(dpr);
    }

    final trackLayer = Padding(
      padding: const EdgeInsets.all(_trackInset),
      child: LayoutBuilder(
        builder: (context, bounds) {
          final width = bounds.maxWidth / widget.items.length;
          return Listener(
            key: _trackKey,
            behavior: HitTestBehavior.opaque,
            onPointerDown: (event) => _start(event, width),
            onPointerMove: (event) => _track(event, width, isMove: true),
            onPointerUp: (event) => _end(event, width),
            onPointerCancel: (event) => _end(event, width, cancel: true),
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
    );

    final shadowLayer = Positioned.fill(
      child: RepaintBoundary(
        child: IgnorePointer(
          child: CustomPaint(
            key: const ValueKey('dock-outer-shadow'),
            painter: _OuterDockShadowPainter(dark: dark),
          ),
        ),
      ),
    );

    return Padding(
      padding: EdgeInsets.fromLTRB(
        20 + viewPadding.left,
        0,
        20 + viewPadding.right,
        12 + viewPadding.bottom,
      ),
      // Attach _dockKey to the untransformed layout box strictly inside
      // margin so shader rects are derived analytically from the exact
      // transformed bounds without one-frame lag.
      child: SizedBox(
        key: _dockKey,
        height: _dockHeight,
        child: AnimatedBuilder(
            animation: _dockMotion,
            child: trackLayer,
            builder: (context, child) {
              final dockScale = _currentDockScale;
              final driftX = _currentDockDriftX;
              final liveBaseRectPx = _trackDockRect
                  ? (_globalPhysicalRect(_dockKey, dpr) ?? _lastDockRectPx)
                  : null;
              if (_trackDockRect && liveBaseRectPx != null) {
                _lastDockRectPx = liveBaseRectPx;
              }
              final dockRectPx = _transformedPhysicalRect(
                liveBaseRectPx,
                dockScale,
                driftX,
                dpr,
              );
              if (dockRectPx != null) {
                PrismLiquidDock.debugOnShaderRectResolved?.call(dockRectPx);
              }
              final dockFilter = _buildShaderFilter(
                rectPx: dockRectPx,
                mode: 0.0,
                dpr: dpr,
                dark: dark,
                strength: 1.0,
                cornerRadiusPx: (_dockHeight / 2) * dpr * dockScale,
              );
              final matrix = Matrix4.identity()
                ..translateByDouble(driftX, 0.0, 0.0, 1.0)
                ..scaleByDouble(dockScale, dockScale, 1.0, 1.0);
              return Transform(
                alignment: Alignment.center,
                transform: matrix,
                // Never clip the outer Stack so the breakout crystal lens can
                // overflow above and below the dock frame during drag.
                child: Stack(
                  fit: StackFit.expand,
                  clipBehavior: Clip.none,
                  children: [
                    // Layer 0: Outer ambient shadow clipped strictly OUTSIDE
                    // the dock capsule so BackdropFilter never samples dark
                    // shadow bleed into the glass interior.
                    shadowLayer,
                    // Layer 1: Dock body transparent refractive glass (Mode A),
                    // individually clipped to the outer capsule shape.
                    ClipRRect(
                      borderRadius: _pill,
                      child: _reducedGlass
                          ? CustomPaint(
                              foregroundPainter: _DockRim(dark: dark),
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: dark
                                      ? const Color(0xEC1F1F1D)
                                      : const Color(0xF0FCFBF8),
                                ),
                              ),
                            )
                          : BackdropFilter(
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
                    child!,
                  ],
                ),
              );
            },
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
          0.96,
          1.095,
        );
    final scaleY =
        (1.0 + swell + liftBounce - activeJelly * _maxJellySquashY).clamp(
          0.95,
          1.065,
        );

    final muted = dark ? _darkMuted : _lightMuted;
    final ink = dark ? _darkInk : _lightInk;

    // Elongated full-pill geometry (radius strictly equals height / 2) relative
    // to the padded 56px inner track.
    final trackW = width * widget.items.length;
    final restW = width - _restingInsetX * 2;
    final restH = _trackHeight;
    final restLeft = left + _restingInsetX;

    final dragW = math.min(
      trackW,
      math.max(width * _dragWidthFactor, _dragHeight * _dragAspectFloor),
    );
    final dragH = _dragHeight;
    final dragPadY = _trackInset + _breakoutY; // 6px above & below inner track
    final minEdgeX = -(_trackInset + _edgeOverflowX); // 4px past outer dock rim
    final maxEdgeX = trackW + _trackInset + _edgeOverflowX;
    final dragLeft = (left + width / 2 - dragW / 2).clamp(
      minEdgeX,
      maxEdgeX - dragW,
    );

    final lensW = ui.lerpDouble(restW, dragW, curvedT)!;
    final lensH = ui.lerpDouble(restH, dragH, curvedT)!;
    final lensLeft = ui.lerpDouble(restLeft, dragLeft, curvedT)!;
    final lensTop = ui.lerpDouble(0.0, -dragPadY, curvedT)!;
    final lensCenterX = lensLeft + lensW / 2;
    final lensCenterY = lensTop + lensH / 2;

    // Apply jelly deformation directly to capsule width/height so ClipPath,
    // ClipRRect, specular rim and GLSL SDF share identical exact height/2 caps.
    final scaledW = lensW * scaleX;
    final scaledH = lensH * scaleY;
    final scaledLeft = (lensCenterX - scaledW / 2)
        .clamp(minEdgeX, math.max(minEdgeX, maxEdgeX - scaledW))
        .toDouble();
    final scaledTop = lensCenterY - scaledH / 2;
    final scaledLensRect = Rect.fromLTWH(
      scaledLeft,
      scaledTop,
      scaledW,
      scaledH,
    );
    final scaledRadius = scaledH / 2;

    // Compute physical screen rect for Mode B crystal lens shader when active,
    // derived analytically through the outer dock breathing transform so the
    // lens refraction stays pixel-locked with zero one-frame lag.
    ui.ImageFilter? lensFilter;
    if (lensT > 0.01 && _useShader) {
      final baseDockRectPx = _globalPhysicalRect(_dockKey, dpr);
      if (baseDockRectPx != null) {
        final dockScale = _currentDockScale;
        final driftX = _currentDockDriftX;
        final dockCenterX = baseDockRectPx.center.dx + driftX * dpr;
        final dockCenterY = baseDockRectPx.center.dy;
        final lensLocalCenterX =
            (_trackInset + scaledLensRect.center.dx) * dpr;
        final lensLocalCenterY =
            (_trackInset + scaledLensRect.center.dy) * dpr;
        final lensRectPx = Rect.fromCenter(
          center: Offset(
            dockCenterX + (lensLocalCenterX - baseDockRectPx.width / 2) * dockScale,
            dockCenterY + (lensLocalCenterY - baseDockRectPx.height / 2) * dockScale,
          ),
          width: scaledLensRect.width * dpr * dockScale,
          height: scaledLensRect.height * dpr * dockScale,
        );
        lensFilter = _buildShaderFilter(
          rectPx: lensRectPx,
          mode: 1.0,
          dpr: dpr,
          dark: dark,
          strength: curvedT,
          cornerRadiusPx: (scaledLensRect.height / 2) * dpr * dockScale,
          velocityNorm: _held ? (_position.velocity / 12).clamp(-1.0, 1.0) : 0.0,
        );
      }
    }

    final textScaler = MediaQuery.textScalerOf(context).clamp(
      maxScaleFactor: 1.3,
    );

    Widget tabIconAt(int i, Color color, {bool active = false}) {
      final item = widget.items[i];
      return Transform.translate(
        offset: const Offset(0, -7),
        child: Icon(
          active ? item.activeIcon : item.icon,
          size: 22,
          color: color,
        ),
      );
    }

    return Stack(
      clipBehavior: Clip.none,
      fit: StackFit.expand,
      children: [
        // Layer 2: Resting-state warm-white glass inner pill (fades out as
        // the breakout crystal pill takes over).
        Positioned(
          left: restLeft,
          top: 0,
          bottom: 0,
          width: restW,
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
                  icon: tabIconAt(i, muted),
                  muted: muted,
                  textScaler: textScaler,
                ),
              ),
          ],
        ),
        // Layer 4: Selected-ink copy strictly clipped to the moving full-pill
        // geometry, creating real-time icon + label ink sweep.
        Positioned.fill(
          child: ExcludeSemantics(
            child: IgnorePointer(
              child: ClipPath(
                clipper: _CapsuleClipper(
                  rect: scaledLensRect,
                  radius: scaledRadius,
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
                                tabIconAt(i, ink, active: true),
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
                        labelOpacity: 1.0,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        // Layer 5: Breakout crystal pill lens (only active when lensT > 0.01)
        // placed above the icon/label layers so it refracts, subtly magnifies
        // and disperses both page backdrop and tab glyphs beneath it.
        if (lensT > 0.01)
          Positioned(
            left: scaledLensRect.left,
            top: scaledLensRect.top,
            width: scaledLensRect.width,
            height: scaledLensRect.height,
            child: IgnorePointer(
              child: ExcludeSemantics(
                child: DecoratedBox(
                  key: const ValueKey('dock-breakout-lens'),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(scaledRadius),
                    boxShadow: [
                      BoxShadow(
                        color: dark
                            ? Color.fromRGBO(0, 0, 0, 0.30 * curvedT)
                            : Color.fromRGBO(24, 24, 22, 0.14 * curvedT),
                        blurRadius: 16 * curvedT,
                        offset: Offset(0, 5 * curvedT),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(scaledRadius),
                    child: lensFilter != null
                        ? BackdropFilter(
                            filter: lensFilter,
                            child: _CrystalLensRim(
                              dark: dark,
                              strength: curvedT,
                              radius: scaledRadius,
                              hasShader: true,
                            ),
                          )
                        : _CrystalLensRim(
                            dark: dark,
                            strength: curvedT,
                            radius: scaledRadius,
                            hasShader: false,
                          ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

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
              opacity: 1,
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
          ? const [Color(0x24FFFFFF), Color(0x16FFFFFF)]
          : const [Color(0xC7FCFBF8), Color(0x9EFCFBF8)],
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: _restingPill,
        gradient: gradient,
        boxShadow: dark
            ? null
            : const [
                BoxShadow(
                  color: Color(0x0A181816),
                  blurRadius: 8,
                  offset: Offset(0, 2),
                ),
              ],
      ),
      child: CustomPaint(foregroundPainter: _RestingCapsuleRim(dark: dark)),
    );
  }
}

class _RestingCapsuleRim extends CustomPainter {
  const _RestingCapsuleRim({required this.dark});
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = _restingPill.toRRect(rect.deflate(0.4));
    canvas.drawRRect(
      rrect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: dark
              ? const [
                  Color(0x38FFFFFF),
                  Color(0x14FFFFFF),
                  Color(0x12FFFFFF),
                ]
              : const [
                  Color(0x80FFFFFF),
                  Color(0x26FFFFFF),
                  Color(0x0F181816),
                ],
          stops: const [0.0, 0.5, 1.0],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_RestingCapsuleRim oldDelegate) =>
      dark != oldDelegate.dark;
}

class _OuterDockShadowPainter extends CustomPainter {
  const _OuterDockShadowPainter({required this.dark});
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Offset.zero & size;
    final dockRRect = _pill.toRRect(rect);
    final dockPath = Path()..addRRect(dockRRect);
    final outerPath = Path()..addRect(rect.inflate(48));
    final cutout = Path.combine(PathOperation.difference, outerPath, dockPath);
    canvas.save();
    canvas.clipPath(cutout);
    canvas.drawRRect(
      dockRRect.shift(const Offset(0, 8)),
      Paint()
        ..color = dark ? const Color(0x42000000) : const Color(0x14181816)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 11.0),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_OuterDockShadowPainter oldDelegate) =>
      dark != oldDelegate.dark;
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
    // Keep center crystal clear (light alpha <= 0.05, dark alpha <= 0.08).
    // When shader is active, tint is already mixed in GLSL so this only adds
    // the crisp anti-aliased specular rim ring.
    final fallbackTint = hasShader
        ? null
        : LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: dark
                ? [
                    Color.fromRGBO(30, 30, 28, 0.075 * strength),
                    Color.fromRGBO(30, 30, 28, 0.045 * strength),
                  ]
                : [
                    Color.fromRGBO(252, 251, 248, 0.045 * strength),
                    Color.fromRGBO(252, 251, 248, 0.025 * strength),
                  ],
          );
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        gradient: fallbackTint,
      ),
      child: CustomPaint(
        foregroundPainter: _CrystalSpecularRimPainter(
          dark: dark,
          strength: strength,
          radius: radius,
        ),
      ),
    );
  }
}

class _CrystalSpecularRimPainter extends CustomPainter {
  const _CrystalSpecularRimPainter({
    required this.dark,
    required this.strength,
    required this.radius,
  });

  final bool dark;
  final double strength;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    if (strength <= 0.001 || size.isEmpty) return;
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(
      rect.deflate(0.5),
      Radius.circular(math.max(0.0, radius - 0.5)),
    );
    // iOS 26 specular border ring: bright upper rim (#E6FFFFFF), delicate mid
    // transparency, soft lower bounce (#70FFFFFF), softened in dark mode.
    final topColor = dark
        ? Color.fromRGBO(255, 255, 255, 0.38 * strength)
        : Color.fromRGBO(255, 255, 255, 0.90 * strength);
    final midColor = dark
        ? Color.fromRGBO(255, 255, 255, 0.14 * strength)
        : Color.fromRGBO(255, 255, 255, 0.28 * strength);
    final bottomColor = dark
        ? Color.fromRGBO(255, 255, 255, 0.22 * strength)
        : Color.fromRGBO(255, 255, 255, 0.44 * strength);
    canvas.drawRRect(
      rrect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [topColor, midColor, bottomColor],
          stops: const [0.0, 0.52, 1.0],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_CrystalSpecularRimPainter oldDelegate) =>
      dark != oldDelegate.dark ||
      strength != oldDelegate.strength ||
      radius != oldDelegate.radius;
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
    required this.radius,
  });
  final Rect rect;
  final double radius;

  @override
  Path getClip(Size size) => Path()
    ..addRRect(RRect.fromRectAndRadius(rect, Radius.circular(radius)));

  @override
  bool shouldReclip(_CapsuleClipper oldClipper) =>
      rect != oldClipper.rect || radius != oldClipper.radius;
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

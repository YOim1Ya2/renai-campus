import 'dart:async';
import 'dart:ui' as ui show FragmentProgram, FragmentShader;

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart' show SpringDescription, SpringSimulation;
import 'package:flutter/scheduler.dart' show Ticker;

import '../../core/ui/paper_haptics.dart';
import '../../core/ui/paper_pressable.dart';
import '../../core/ui/portal_widgets.dart';
import '../../core/ui/reduced_glass.dart';
import '../../core/ui/warm_grouped_card.dart';
import '../../theme/palette.dart';

/// Whole-card watercolor fluid progress card for the current semester.
///
/// Renders a subtle GLSL fluid wash (`shaders/semester_fluid.frag`) inside a
/// 22pt superellipse warm-paper container, supporting horizontal drag preview
/// with per-week haptics and high-damping spring return, while automatically
/// pausing offscreen/background tickers and falling back to a static Canvas
/// wash under reduced motion, reduced glass, or test environments.
class SemesterFluidCard extends StatefulWidget {
  const SemesterFluidCard({
    super.key,
    required this.termLabel,
    required this.currentWeek,
    required this.totalWeeks,
    required this.inTerm,
    required this.finished,
    required this.palette,
    this.reducedEffects = false,
    this.onTap,
  });

  final String termLabel;
  final int currentWeek;
  final int totalWeeks;
  final bool inTerm;
  final bool finished;
  final AppPalette palette;
  final bool reducedEffects;
  final VoidCallback? onTap;

  @override
  State<SemesterFluidCard> createState() => _SemesterFluidCardState();
}

class _SemesterFluidCardState extends State<SemesterFluidCard>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  static const String _shaderAsset = 'shaders/semester_fluid.frag';
  static const RoundedSuperellipseBorder _cardShape = RoundedSuperellipseBorder(
    borderRadius: BorderRadius.all(Radius.circular(22)),
  );
  static const SpringDescription _returnSpring = SpringDescription(
    mass: 1.0,
    stiffness: 260.0,
    damping: 24.0,
  );

  static ui.FragmentProgram? _cachedProgram;
  static Future<ui.FragmentProgram?>? _programFuture;

  ui.FragmentShader? _shader;
  late final Ticker _ambientTicker;
  late final AnimationController _springController;
  final ValueNotifier<int> _paintTick = ValueNotifier<int>(0);

  Duration? _lastElapsed;
  double _time = 0.0;
  double _displayProgress = 0.0;
  double _velocity = 0.0;
  double _pointerY = 0.5;
  double _dragIntensity = 0.0;

  double _springStartProgress = 0.0;
  double _springStartIntensity = 0.0;
  double _springStartVelocity = 0.0;

  bool _pressed = false;
  bool _isDragging = false;
  bool _isPreviewing = false;
  int _previewWeek = 1;
  int? _lastHapticWeek;

  bool _appResumed = true;
  bool _tickerEnabled = true;
  bool _degraded = false;
  Size _cardSize = Size.zero;

  bool get _hasSchedule => widget.totalWeeks > 0;

  double get _actualProgress {
    if (!_hasSchedule) return 0.0;
    if (widget.inTerm) {
      return (widget.currentWeek / widget.totalWeeks).clamp(0.0, 1.0);
    }
    return widget.finished ? 1.0 : 0.0;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _appResumed = lifecycle == null || lifecycle == AppLifecycleState.resumed;

    _displayProgress = _actualProgress;
    _previewWeek = _weekForProgress(_displayProgress);

    _ambientTicker = createTicker(_onAmbientTick);
    _springController = AnimationController.unbounded(vsync: this)
      ..addListener(_onSpringTick)
      ..addStatusListener(_onSpringStatus);

    _initShader();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _tickerEnabled = TickerMode.of(context);
    final reducedMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final reducedGlass = widget.reducedEffects || ReducedGlassScope.of(context);
    _degraded = reducedMotion || reducedGlass;
    _syncAmbientTicker();
  }

  @override
  void didUpdateWidget(covariant SemesterFluidCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    final reducedMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final reducedGlass = widget.reducedEffects || ReducedGlassScope.of(context);
    _degraded = reducedMotion || reducedGlass;

    if (!_isDragging && !_springController.isAnimating) {
      _displayProgress = _actualProgress;
      _previewWeek = _weekForProgress(_displayProgress);
      _paintTick.value++;
    }
    _syncAmbientTicker();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final nextResumed = state == AppLifecycleState.resumed;
    if (nextResumed != _appResumed) {
      _appResumed = nextResumed;
      _syncAmbientTicker();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ambientTicker.dispose();
    _springController
      ..removeListener(_onSpringTick)
      ..removeStatusListener(_onSpringStatus)
      ..dispose();
    _paintTick.dispose();
    _shader?.dispose();
    _shader = null;
    super.dispose();
  }

  static bool get _isTestEnvironment =>
      WidgetsBinding.instance.runtimeType.toString().contains('Test');

  void _initShader() {
    if (_isTestEnvironment) return;
    final cached = _cachedProgram;
    if (cached != null) {
      _shader = cached.fragmentShader();
      _syncAmbientTicker();
      return;
    }
    _programFuture ??= _loadProgram();
    unawaited(
      _programFuture!.then((program) {
        if (!mounted || program == null) return;
        _shader = program.fragmentShader();
        _paintTick.value++;
        _syncAmbientTicker();
        setState(() {});
      }),
    );
  }

  static Future<ui.FragmentProgram?> _loadProgram() async {
    try {
      final program = await ui.FragmentProgram.fromAsset(_shaderAsset);
      _cachedProgram = program;
      return program;
    } catch (_) {
      return null;
    }
  }

  int _weekForProgress(double progress) {
    if (widget.totalWeeks <= 0) return 1;
    return (progress * widget.totalWeeks).round().clamp(1, widget.totalWeeks);
  }

  bool get _shouldRunAmbientTicker {
    if (_degraded || !_appResumed || !_tickerEnabled) return false;
    if (_shader == null) return false;
    return _displayProgress > 0.001 ||
        _isDragging ||
        _springController.isAnimating;
  }

  void _syncAmbientTicker() {
    if (_shouldRunAmbientTicker) {
      if (!_ambientTicker.isActive) {
        _lastElapsed = null;
        _ambientTicker.start();
      }
    } else if (_ambientTicker.isActive) {
      _ambientTicker.stop();
      _lastElapsed = null;
    }
  }

  void _onAmbientTick(Duration elapsed) {
    final prev = _lastElapsed;
    _lastElapsed = elapsed;
    final dt = prev == null
        ? 0.016
        : ((elapsed - prev).inMicroseconds / 1000000.0).clamp(0.0, 0.05);
    _time += dt;
    if (!_isDragging && !_springController.isAnimating && _velocity.abs() > 0.0005) {
      _velocity *= (1.0 - (dt * 7.5).clamp(0.0, 0.85));
      if (_velocity.abs() <= 0.0005) _velocity = 0.0;
    }
    _paintTick.value++;
  }

  void _onSpringTick() {
    final t = _springController.value;
    final prevPercent = (_displayProgress * 100).round();
    final prevWeek = _previewWeek;

    _displayProgress =
        (_springStartProgress + (_actualProgress - _springStartProgress) * t)
            .clamp(0.0, 1.0);
    _dragIntensity = (_springStartIntensity * (1.0 - t)).clamp(0.0, 1.0);
    _velocity = (_springStartVelocity * (1.0 - t).clamp(0.0, 1.0)).clamp(
      -1.0,
      1.0,
    );
    _previewWeek = _weekForProgress(_displayProgress);
    _paintTick.value++;

    final nextPercent = (_displayProgress * 100).round();
    if (mounted && (nextPercent != prevPercent || _previewWeek != prevWeek)) {
      setState(() {});
    }
  }

  void _onSpringStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed ||
        status == AnimationStatus.dismissed) {
      _displayProgress = _actualProgress;
      _dragIntensity = 0.0;
      _velocity = 0.0;
      _previewWeek = _weekForProgress(_displayProgress);
      _paintTick.value++;
      if (mounted && _isPreviewing) {
        setState(() => _isPreviewing = false);
      }
      _syncAmbientTicker();
    }
  }

  void _setPressed(bool value) {
    if (_pressed != value && mounted) {
      setState(() => _pressed = value);
    }
  }

  void _handleTap() {
    if (widget.onTap == null) return;
    PaperHaptics.tap();
    widget.onTap!.call();
  }

  void _handleDragStart(DragStartDetails details) {
    if (!_hasSchedule) return;
    _setPressed(false);
    _springController.stop();
    _isDragging = true;
    _isPreviewing = true;
    _lastHapticWeek = _weekForProgress(_displayProgress);
    _applyDragPosition(details.localPosition, dx: 0.0);
    _syncAmbientTicker();
  }

  void _handleDragUpdate(DragUpdateDetails details) {
    if (!_hasSchedule || !_isDragging) return;
    _applyDragPosition(details.localPosition, dx: details.delta.dx);
  }

  void _applyDragPosition(Offset localPosition, {required double dx}) {
    final width = _cardSize.width > 1 ? _cardSize.width : 320.0;
    final height = _cardSize.height > 1 ? _cardSize.height : 84.0;
    final prevPercent = (_displayProgress * 100).round();
    final prevWeek = _previewWeek;

    final nextProgress = (localPosition.dx / width).clamp(0.0, 1.0);
    final instantVel = (dx / width * 16.0).clamp(-1.0, 1.0);
    _velocity = (_velocity * 0.60 + instantVel * 0.40).clamp(-1.0, 1.0);
    _pointerY = (localPosition.dy / height).clamp(0.0, 1.0);
    _dragIntensity = 1.0;
    _displayProgress = nextProgress;

    final nextWeek = _weekForProgress(nextProgress);
    _previewWeek = nextWeek;
    if (_lastHapticWeek != null && nextWeek != _lastHapticWeek) {
      _lastHapticWeek = nextWeek;
      PaperHaptics.tick();
    }
    _paintTick.value++;

    final nextPercent = (_displayProgress * 100).round();
    if (mounted &&
        (nextPercent != prevPercent ||
            nextWeek != prevWeek ||
            !_isPreviewing)) {
      setState(() {});
    }
  }

  void _handleDragEnd([DragEndDetails? details]) {
    if (!_isDragging) return;
    _isDragging = false;
    _lastHapticWeek = null;

    if (_degraded) {
      _displayProgress = _actualProgress;
      _dragIntensity = 0.0;
      _velocity = 0.0;
      _isPreviewing = false;
      _previewWeek = _weekForProgress(_displayProgress);
      _paintTick.value++;
      if (mounted) setState(() {});
      _syncAmbientTicker();
      return;
    }

    _springStartProgress = _displayProgress;
    _springStartIntensity = _dragIntensity;
    _springStartVelocity = _velocity;

    final simulation = SpringSimulation(_returnSpring, 0.0, 1.0, 0.0);
    _springController.animateWith(simulation);
    _syncAmbientTicker();
  }

  ({Color deep, Color mid, Color highlight}) _resolveSilkPalette(
    BuildContext context,
    ColorScheme colors,
    bool dark,
  ) {
    final warm = isWarmToday(context);
    if (widget.palette == AppPalette.warmPaper || warm) {
      if (dark) {
        return (
          deep: const Color(0xFF0E3B25),
          mid: const Color(0xFF2EC478),
          highlight: const Color(0xFF72E8AB),
        );
      }
      return (
        deep: const Color(0xFF1A5C39),
        mid: const Color(0xFF2D8254),
        highlight: const Color(0xFFA8DFBE),
      );
    }
    if (widget.palette == AppPalette.mono) {
      if (dark) {
        return (
          deep: const Color(0xFF2B2E35),
          mid: const Color(0xFF707885),
          highlight: const Color(0xFFC5CCD6),
        );
      }
      return (
        deep: const Color(0xFF3E4249),
        mid: const Color(0xFF636871),
        highlight: const Color(0xFFD5D8DE),
      );
    }
    final hsl = HSLColor.fromColor(colors.primary);
    if (dark) {
      return (
        deep: hsl
            .withSaturation(hsl.saturation.clamp(0.45, 0.72).toDouble())
            .withLightness(0.18)
            .toColor(),
        mid: hsl
            .withSaturation(hsl.saturation.clamp(0.50, 0.74).toDouble())
            .withLightness(0.48)
            .toColor(),
        highlight: hsl
            .withSaturation(hsl.saturation.clamp(0.48, 0.72).toDouble())
            .withLightness(0.73)
            .toColor(),
      );
    }
    return (
      deep: hsl
          .withSaturation(hsl.saturation.clamp(0.45, 0.70).toDouble())
          .withLightness(0.28)
          .toColor(),
      mid: hsl
          .withSaturation(hsl.saturation.clamp(0.42, 0.65).toDouble())
          .withLightness(0.42)
          .toColor(),
      highlight: hsl
          .withSaturation(hsl.saturation.clamp(0.36, 0.58).toDouble())
          .withLightness(0.79)
          .toColor(),
    );
  }

  String _subtitleText() {
    if (_isPreviewing && _hasSchedule) {
      return '预览 · 第 $_previewWeek / ${widget.totalWeeks} 周';
    }
    if (!_hasSchedule) return '待同步课表';
    if (widget.inTerm) return '第 ${widget.currentWeek} / ${widget.totalWeeks} 周';
    if (widget.finished) return '本学期教学周已结束';
    return '本学期尚未开课';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final warm = isWarmToday(context);
    final reducedMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;

    final ink = dark
        ? const Color(0xFFF5F3EE)
        : (warm ? WarmPaper.ink : colors.onSurface);
    final subtitleColor = dark
        ? const Color(0xD0ECEAE3)
        : (warm ? const Color(0xFF3E3D38) : colors.onSurfaceVariant);
    final unitColor = dark
        ? const Color(0xD0ECEAE3)
        : (warm ? const Color(0xFF3E3D38) : colors.onSurfaceVariant);
    final chevronColor = dark
        ? const Color(0xADF5F3EE)
        : (warm
              ? WarmPaper.ink.withValues(alpha: 0.58)
              : colors.onSurfaceVariant.withValues(alpha: 0.62));
    final baseColor = colors.surfaceContainerLowest;
    final silk = _resolveSilkPalette(context, colors, dark);
    final percentInt = (_displayProgress * 100).round().clamp(0, 100);
    final activePressOverlay = dark
        ? const Color(0x10FFFFFF)
        : const Color(0x08181816);

    final Widget percentWidget;
    if (_hasSchedule) {
      percentWidget = Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: '$percentInt',
              style: theme.textTheme.headlineSmall?.copyWith(
                fontSize: 26,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.6,
                height: 1.05,
                color: ink,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            TextSpan(
              text: '%',
              style: theme.textTheme.labelLarge?.copyWith(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                height: 1.05,
                color: unitColor,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        key: const ValueKey('semester-fluid-percent'),
        maxLines: 1,
        softWrap: false,
      );
    } else {
      percentWidget = Text(
        '--',
        key: const ValueKey('semester-fluid-percent'),
        maxLines: 1,
        softWrap: false,
        style: theme.textTheme.titleLarge?.copyWith(
          fontSize: 22,
          fontWeight: FontWeight.w600,
          height: 1.05,
          color: subtitleColor,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      );
    }

    final cardSurface = DecoratedBox(
      decoration: WarmGroupedCard.backgroundDecoration(context),
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: WarmGroupedCard.foregroundDecoration(context),
        child: ClipPath(
          clipper: const ShapeBorderClipper(shape: _cardShape),
          clipBehavior: Clip.antiAlias,
          child: LayoutBuilder(
            builder: (context, constraints) {
              return Stack(
                children: [
                  Positioned.fill(
                    child: CustomPaint(
                      key: const ValueKey('semester-fluid-canvas'),
                      painter: _SemesterFluidPainter(
                        repaint: _paintTick,
                        shader: _degraded ? null : _shader,
                        readTime: () => _time,
                        readProgress: () => _displayProgress,
                        readVelocity: () => _velocity,
                        readPointerY: () => _pointerY,
                        readDragIntensity: () => _dragIntensity,
                        isDark: dark,
                        baseColor: baseColor,
                        deepColor: silk.deep,
                        midColor: silk.mid,
                        highlightColor: silk.highlight,
                        onMeasured: (size) => _cardSize = size,
                      ),
                    ),
                  ),
                  ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 80),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 16,
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  widget.termLabel,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontSize: 15.5,
                                    fontWeight: FontWeight.w600,
                                    height: 1.25,
                                    color: ink,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 5),
                                Text(
                                  _subtitleText(),
                                  key: const ValueKey(
                                    'semester-fluid-subtitle',
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    fontSize: 13,
                                    fontWeight: _isPreviewing
                                        ? FontWeight.w600
                                        : FontWeight.w500,
                                    height: 1.25,
                                    color: _isPreviewing ? ink : subtitleColor,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              percentWidget,
                              if (widget.onTap != null) ...[
                                const SizedBox(width: 6),
                                Icon(
                                  CupertinoIcons.chevron_right,
                                  size: 14,
                                  color: chevronColor,
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (_pressed && widget.onTap != null)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: ColoredBox(color: activePressOverlay),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );

    final interactive = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: widget.onTap != null ? (_) => _setPressed(true) : null,
      onTapUp: widget.onTap != null ? (_) => _setPressed(false) : null,
      onTapCancel: widget.onTap != null ? () => _setPressed(false) : null,
      onTap: widget.onTap != null ? _handleTap : null,
      onHorizontalDragStart: _hasSchedule ? _handleDragStart : null,
      onHorizontalDragUpdate: _hasSchedule ? _handleDragUpdate : null,
      onHorizontalDragEnd: _hasSchedule ? _handleDragEnd : null,
      onHorizontalDragCancel: _hasSchedule ? _handleDragEnd : null,
      child: reducedMotion
          ? cardSurface
          : AnimatedScale(
              scale: (_pressed && widget.onTap != null) ? 0.985 : 1.0,
              duration: Duration(milliseconds: _pressed ? 80 : 220),
              curve: _pressed
                  ? PaperPressable.curve
                  : PaperPressable.releaseCurve,
              child: cardSurface,
            ),
    );

    return RepaintBoundary(child: interactive);
  }
}

class _SemesterFluidPainter extends CustomPainter {
  const _SemesterFluidPainter({
    required super.repaint,
    required this.shader,
    required this.readTime,
    required this.readProgress,
    required this.readVelocity,
    required this.readPointerY,
    required this.readDragIntensity,
    required this.isDark,
    required this.baseColor,
    required this.deepColor,
    required this.midColor,
    required this.highlightColor,
    required this.onMeasured,
  });

  final ui.FragmentShader? shader;
  final double Function() readTime;
  final double Function() readProgress;
  final double Function() readVelocity;
  final double Function() readPointerY;
  final double Function() readDragIntensity;
  final bool isDark;
  final Color baseColor;
  final Color deepColor;
  final Color midColor;
  final Color highlightColor;
  final ValueChanged<Size> onMeasured;

  @override
  void paint(Canvas canvas, Size size) {
    onMeasured(size);
    final rect = Offset.zero & size;
    final progress = readProgress().clamp(0.0, 1.0);
    final activeShader = shader;

    if (activeShader != null) {
      activeShader
        ..setFloat(0, size.width)
        ..setFloat(1, size.height)
        ..setFloat(2, readTime())
        ..setFloat(3, progress)
        ..setFloat(4, readVelocity().clamp(-1.0, 1.0))
        ..setFloat(5, readPointerY().clamp(0.0, 1.0))
        ..setFloat(6, readDragIntensity().clamp(0.0, 1.0))
        ..setFloat(7, isDark ? 1.0 : 0.0)
        ..setFloat(8, baseColor.r)
        ..setFloat(9, baseColor.g)
        ..setFloat(10, baseColor.b)
        ..setFloat(11, deepColor.r)
        ..setFloat(12, deepColor.g)
        ..setFloat(13, deepColor.b)
        ..setFloat(14, midColor.r)
        ..setFloat(15, midColor.g)
        ..setFloat(16, midColor.b)
        ..setFloat(17, highlightColor.r)
        ..setFloat(18, highlightColor.g)
        ..setFloat(19, highlightColor.b);
      // Lock shader coordinate space strictly to local (0, 0)..(size.width, size.height)
      // so scrolling or parent transforms never shift UV origin across Impeller/Skia.
      canvas.saveLayer(rect, Paint());
      canvas.drawRect(rect, Paint()..shader = activeShader);
      canvas.restore();
      return;
    }

    // Static watercolor fallback (reduced motion / reduced glass / test environment).
    canvas.drawRect(rect, Paint()..color = baseColor);
    if (progress <= 0.002) return;

    final startAlpha = isDark ? 0.42 : 0.24;
    final endAlpha = isDark ? 0.72 : 0.44;
    final feather = (progress + 0.055).clamp(0.0, 1.0);
    final washPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        colors: [
          Color.lerp(baseColor, deepColor, startAlpha)!,
          Color.lerp(baseColor, midColor, endAlpha)!,
          Color.lerp(baseColor, highlightColor, isDark ? 0.35 : 0.28)!,
          baseColor,
        ],
        stops: [
          0.0,
          (progress * 0.88).clamp(0.0, 1.0),
          (progress * 0.98).clamp(0.0, 1.0),
          progress >= 0.99 ? 1.0 : feather,
        ],
      ).createShader(rect);
    canvas.drawRect(rect, washPaint);
  }

  @override
  bool shouldRepaint(covariant _SemesterFluidPainter oldDelegate) =>
      oldDelegate.shader != shader ||
      oldDelegate.isDark != isDark ||
      oldDelegate.baseColor != baseColor ||
      oldDelegate.deepColor != deepColor ||
      oldDelegate.midColor != midColor ||
      oldDelegate.highlightColor != highlightColor;
}

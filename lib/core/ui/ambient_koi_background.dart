import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart' show Ticker;

import '../../theme/palette.dart';
import '../ambient_background.dart';
import 'koi_simulation.dart';
import 'portal_widgets.dart';

/// Sequenced event controller for delivering tap ripples to
/// [AmbientKoiBackground] without swallowing repeated taps at identical
/// coordinates (which `ValueNotifier<Offset?>` would ignore via `==`).
class AmbientKoiController extends ChangeNotifier {
  int _tapSeq = 0;
  Offset? _lastTap;

  int get tapSeq => _tapSeq;
  Offset? get lastTap => _lastTap;

  void notifyTap(Offset localPosition) {
    _lastTap = localPosition;
    _tapSeq++;
    notifyListeners();
  }
}

/// Procedural ink-wash koi school rendered on a high-density crisp square-cell
/// halftone matrix or DPR-scaled ASCII glyph atlas via zero-GC `drawRawAtlas`.
///
/// Designed to be mounted inside a physically isolated `Positioned` +
/// `RepaintBoundary` above `PrismLiquidDock` so native 60-120Hz repaints never
/// intersect bottom glass refraction layers.
class AmbientKoiBackground extends StatefulWidget {
  const AmbientKoiBackground({
    super.key,
    required this.style,
    this.enabled = true,
    this.topSafe = 0.0,
    this.controller,
    this.enableHeaderFade = true,
    this.compactPreview = false,
    this.playEntrance = true,
  });

  /// Mirrors `SemesterFluidCard`'s test guard so unrelated widget tests using
  /// `pumpAndSettle()` on `HomeShell` / `RenaiApp` do not time out on an
  /// infinite ambient ticker. Set to `true` in dedicated animation tests.
  @visibleForTesting
  static bool debugAllowTickerInTests = false;

  final AmbientBackgroundStyle style;
  final bool enabled;
  final double topSafe;
  final AmbientKoiController? controller;
  final bool enableHeaderFade;
  final bool compactPreview;
  final bool playEntrance;

  @override
  State<AmbientKoiBackground> createState() => _AmbientKoiBackgroundState();
}

class _AmbientKoiBackgroundState extends State<AmbientKoiBackground>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final KoiSchoolSimulation _simulation;
  final ValueNotifier<int> _paintTick = ValueNotifier<int>(0);
  late final Ticker _ticker;
  late final _KoiSchoolPainter _painter;

  Duration? _lastTickElapsed;
  int _handledTapSeq = 0;

  bool _appResumed = true;
  bool _tickerEnabled = true;
  bool _routeIsCurrent = true;
  bool _disableAnimations = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _appResumed = lifecycle == null || lifecycle == AppLifecycleState.resumed;

    _simulation = KoiSchoolSimulation(
      compactPreview: widget.compactPreview,
      playEntrance: widget.playEntrance && widget.enabled,
    );
    _painter = _KoiSchoolPainter(
      simulation: _simulation,
      paintTick: _paintTick,
      style: widget.style,
      topSafe: widget.topSafe,
      enableHeaderFade: widget.enableHeaderFade,
    );
    _ticker = createTicker(_onTick);
    _attachController(widget.controller);
  }

  void _attachController(AmbientKoiController? controller) {
    if (controller == null) return;
    _handledTapSeq = controller.tapSeq;
    controller.addListener(_onControllerTap);
  }

  void _detachController(AmbientKoiController? controller) {
    controller?.removeListener(_onControllerTap);
  }

  void _onControllerTap() {
    final ctrl = widget.controller;
    if (ctrl == null) return;
    if (ctrl.tapSeq == _handledTapSeq) return;
    _handledTapSeq = ctrl.tapSeq;
    if (!widget.enabled || _disableAnimations) return;
    final pos = ctrl.lastTap;
    if (pos == null) return;
    if (_simulation.notifyTap(pos) > 0) {
      _paintTick.value++;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final warm = isWarmToday(context);
    final ink = dark
        ? colors.onSurface
        : (warm ? WarmPaper.ink : colors.onSurface);
    final dpr = MediaQuery.devicePixelRatioOf(context).clamp(1.0, 3.0);

    _tickerEnabled = TickerMode.valuesOf(context).enabled;
    _routeIsCurrent = ModalRoute.isCurrentOf(context) ?? true;
    _disableAnimations = MediaQuery.maybeDisableAnimationsOf(context) ?? false;

    if ((_disableAnimations || !widget.enabled) && _simulation.isIntroActive) {
      _simulation.snapToBalancedPose();
      _paintTick.value++;
    }

    final visualChanged = _painter.updateConfig(
      style: widget.style,
      ink: ink,
      dark: dark,
      dpr: dpr,
      topSafe: widget.topSafe,
      enableHeaderFade: widget.enableHeaderFade,
      allowEntrance: widget.playEntrance && widget.enabled && !_disableAnimations,
    );
    if (visualChanged) {
      _paintTick.value++;
    }
    _syncTicker();
  }

  @override
  void didUpdateWidget(covariant AmbientKoiBackground oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      _detachController(oldWidget.controller);
      _attachController(widget.controller);
    }
    if (!oldWidget.enabled &&
        widget.enabled &&
        widget.playEntrance &&
        !_disableAnimations) {
      _simulation.triggerEntrance();
      _paintTick.value++;
    } else if (oldWidget.enabled &&
        !widget.enabled &&
        _simulation.isIntroActive) {
      _simulation.snapToBalancedPose();
      _paintTick.value++;
    }
    final changed = _painter.updateStyleAndLayout(
      style: widget.style,
      topSafe: widget.topSafe,
      enableHeaderFade: widget.enableHeaderFade,
      allowEntrance: widget.playEntrance && widget.enabled && !_disableAnimations,
    );
    if (changed) {
      _paintTick.value++;
    }
    _syncTicker();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final nextResumed = state == AppLifecycleState.resumed;
    if (nextResumed != _appResumed) {
      _appResumed = nextResumed;
      _syncTicker();
    }
  }

  static bool get _isTestEnvironment =>
      WidgetsBinding.instance.runtimeType.toString().contains('Test');

  bool get _shouldAnimate =>
      widget.enabled &&
      _appResumed &&
      _tickerEnabled &&
      _routeIsCurrent &&
      !_disableAnimations &&
      (!_isTestEnvironment || AmbientKoiBackground.debugAllowTickerInTests);

  void _syncTicker() {
    if (_shouldAnimate) {
      if (!_ticker.isActive) {
        _lastTickElapsed = null;
        _ticker.start();
      }
    } else if (_ticker.isActive) {
      _ticker.stop();
      _lastTickElapsed = null;
    }
  }

  void _onTick(Duration elapsed) {
    if (!_shouldAnimate) {
      _syncTicker();
      return;
    }
    final prev = _lastTickElapsed;
    if (prev != null && elapsed <= prev) return;
    _lastTickElapsed = elapsed;
    final rawDt = prev == null
        ? 0.016
        : (elapsed - prev).inMicroseconds / 1000000.0;
    final dt = rawDt.clamp(0.001, 0.05);
    _simulation.step(dt);
    _paintTick.value++;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _detachController(widget.controller);
    _ticker.dispose();
    _painter.dispose();
    _paintTick.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _painter,
      size: Size.infinite,
      isComplex: true,
      willChange: _shouldAnimate,
    );
  }
}

/// Pre-baked DPR-aware pure-white transparent strip of 6 graduated crisp
/// halftone squares (`34%..84%` fill with `>= 16%` bright inter-cell gap) drawn
/// in one zero-GC `canvas.drawRawAtlas` call with `BlendMode.modulate`.
class _SquareCellAtlas {
  _SquareCellAtlas({
    required this.dpr,
    required this.invScale,
    required this.logicalTileSize,
    required this.image,
    required this.srcRectsFlat,
  });

  static const int levelCount = 6;
  static const double logicalCellStep = 3.4;

  // Slot 0 unused; levels 1..6 leave >= 16% clean bright gap between neighbors.
  static const List<double> widthFractions = <double>[
    0.0,
    0.34,
    0.46,
    0.58,
    0.69,
    0.78,
    0.84,
  ];

  final double dpr;
  final double invScale;
  final double logicalTileSize;
  final ui.Image image;

  /// Flattened `[left, top, right, bottom]` per slot for zero-copy packing.
  final Float32List srcRectsFlat;

  static _SquareCellAtlas? bake(double dpr) {
    final scale = dpr.clamp(1.0, 3.0);
    const slotCount = levelCount + 1;
    final physCell = (logicalCellStep * scale).ceil();
    final physW = physCell * slotCount;
    final physH = physCell;
    if (physW <= 0 || physH <= 0) return null;

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(
      recorder,
      Rect.fromLTWH(0, 0, physW.toDouble(), physH.toDouble()),
    );

    final fillPaint = Paint()
      ..color = const Color(0xFFFFFFFF)
      ..isAntiAlias = true;
    final cellF = physCell.toDouble();
    final cornerRadius = Radius.circular(0.22 * scale);

    for (var level = 1; level <= levelCount; level++) {
      final side = (cellF * widthFractions[level]).clamp(1.0, cellF - 0.5);
      final pad = (cellF - side) * 0.5;
      final rect = Rect.fromLTWH(level * cellF + pad, pad, side, side);
      canvas.drawRRect(RRect.fromRectAndRadius(rect, cornerRadius), fillPaint);
    }

    final picture = recorder.endRecording();
    ui.Image? image;
    try {
      image = picture.toImageSync(physW, physH);
    } catch (_) {
      image = null;
    } finally {
      picture.dispose();
    }
    if (image == null) return null;

    final flat = Float32List(slotCount * 4);
    for (var i = 0; i < slotCount; i++) {
      final o = i * 4;
      flat[o] = i * cellF;
      flat[o + 1] = 0.0;
      flat[o + 2] = (i + 1) * cellF;
      flat[o + 3] = cellF;
    }

    return _SquareCellAtlas(
      dpr: scale,
      invScale: 1.0 / scale,
      logicalTileSize: cellF / scale,
      image: image,
      srcRectsFlat: flat,
    );
  }

  void dispose() {
    image.dispose();
  }
}

/// Pre-baked DPR-aware pure-white transparent ASCII glyph strip drawn in one
/// zero-GC `canvas.drawRawAtlas` call with `BlendMode.modulate` theme tinting.
class _AsciiGlyphAtlas {
  _AsciiGlyphAtlas({
    required this.dpr,
    required this.invScale,
    required this.tileWidth,
    required this.tileHeight,
    required this.image,
    required this.srcRectsFlat,
  });

  // 16 glyphs sorted strictly by ascending visual ink coverage (index 0 empty).
  static const String glyphs = ' ·.,:;-~=+*x#%@&';
  static const double logicalTileW = 6.6;
  static const double logicalTileH = 7.6;

  final double dpr;
  final double invScale;
  final double tileWidth;
  final double tileHeight;
  final ui.Image image;

  /// Flattened `[left, top, right, bottom]` per glyph for zero-copy packing.
  final Float32List srcRectsFlat;

  static _AsciiGlyphAtlas? bake(double dpr) {
    final scale = dpr.clamp(1.0, 3.0);
    final count = glyphs.length;
    final physTileW = (logicalTileW * scale).ceil();
    final physTileH = (logicalTileH * scale).ceil();
    final physW = physTileW * count;
    final physH = physTileH;
    if (physW <= 0 || physH <= 0) return null;

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(
      recorder,
      Rect.fromLTWH(0, 0, physW.toDouble(), physH.toDouble()),
    );

    final fontSize = logicalTileH * 0.92 * scale;
    final tileWf = physTileW.toDouble();
    final tileHf = physTileH.toDouble();

    for (var i = 1; i < count; i++) {
      final ch = glyphs[i];
      final builder = ui.ParagraphBuilder(
        ui.ParagraphStyle(
          fontFamily: 'monospace',
          fontSize: fontSize,
          height: 1.0,
          fontWeight: FontWeight.w600,
          textAlign: TextAlign.center,
        ),
      )
        ..pushStyle(ui.TextStyle(color: const Color(0xFFFFFFFF)))
        ..addText(ch);
      final paragraph = builder.build()
        ..layout(ui.ParagraphConstraints(width: tileWf));
      final dy = (tileHf - paragraph.height) * 0.5;
      canvas.drawParagraph(paragraph, Offset(i * tileWf, dy));
      paragraph.dispose();
    }

    final picture = recorder.endRecording();
    ui.Image? image;
    try {
      image = picture.toImageSync(physW, physH);
    } catch (_) {
      image = null;
    } finally {
      picture.dispose();
    }
    if (image == null) return null;

    final flat = Float32List(count * 4);
    for (var i = 0; i < count; i++) {
      final o = i * 4;
      flat[o] = i * tileWf;
      flat[o + 1] = 0.0;
      flat[o + 2] = (i + 1) * tileWf;
      flat[o + 3] = tileHf;
    }

    return _AsciiGlyphAtlas(
      dpr: scale,
      invScale: 1.0 / scale,
      tileWidth: tileWf / scale,
      tileHeight: tileHf / scale,
      image: image,
      srcRectsFlat: flat,
    );
  }

  void dispose() {
    image.dispose();
  }
}

class _KoiSchoolPainter extends CustomPainter {
  _KoiSchoolPainter({
    required this.simulation,
    required this.paintTick,
    required this._style,
    required this._topSafe,
    required this._enableHeaderFade,
  }) : super(repaint: paintTick) {
    _rebuildColorLuts();
  }

  static const double _squareStep = _SquareCellAtlas.logicalCellStep;
  static const double _asciiStep = _AsciiGlyphAtlas.logicalTileW;
  static const int _squareLevels = _SquareCellAtlas.levelCount;

  // Virtual top-left directional light (unit vector) for 3D cylindrical relief.
  static const double _lightX = -0.55;
  static const double _lightY = -0.62;
  static const double _lightZ = 0.56;

  static const List<int> _bayer4 = <int>[
    0, 8, 2, 10,
    12, 4, 14, 6,
    3, 11, 1, 9,
    15, 7, 13, 5,
  ];

  static const List<double> _squareAlphaFactors = <double>[
    0.0,
    0.56,
    0.65,
    0.75,
    0.84,
    0.93,
    1.00,
  ];

  final KoiSchoolSimulation simulation;
  final ValueNotifier<int> paintTick;

  AmbientBackgroundStyle _style;
  Color _ink = WarmPaper.ink;
  bool _dark = false;
  double _dpr = 1.0;
  double _topSafe;
  bool _enableHeaderFade;
  bool _allowEntrance = false;

  _SquareCellAtlas? _squareAtlas;
  bool _squareAtlasAttempted = false;
  _AsciiGlyphAtlas? _asciiAtlas;
  bool _asciiAtlasAttempted = false;
  List<ui.Paragraph> _fallbackGlyphs = const <ui.Paragraph>[];

  // Precomputed 32-bit ARGB color LUTs (zero Color allocations inside paint()).
  final Int32List _squareColorLut = Int32List(_squareLevels + 1);
  final Int32List _asciiColorLut = Int32List(_AsciiGlyphAtlas.glyphs.length);

  // Sparse pre-dither continuous intensity buffer (0..255) with first-touch
  // dedup list so adjacent spine segments & overlapping fins never double-draw.
  Uint8List _cellVal = Uint8List(0);
  Int32List _touchedCells = Int32List(0);
  int _touchedCount = 0;

  // Pre-allocated zero-GC typed buffers for canvas.drawRawAtlas.
  int _atlasCapacity = 4096;
  Float32List _rawTransforms = Float32List(4096 * 4);
  Float32List _rawRects = Float32List(4096 * 4);
  Int32List _rawColors = Int32List(4096);

  final Paint _atlasPaint = Paint()..filterQuality = FilterQuality.low;
  final Paint _fallbackSquarePaint = Paint()..isAntiAlias = true;

  bool updateConfig({
    required AmbientBackgroundStyle style,
    required Color ink,
    required bool dark,
    required double dpr,
    required double topSafe,
    required bool enableHeaderFade,
    required bool allowEntrance,
  }) {
    var changed = false;
    _allowEntrance = allowEntrance;
    if (_style != style) {
      _style = style;
      changed = true;
    }
    if (_ink != ink || _dark != dark) {
      _ink = ink;
      _dark = dark;
      _rebuildColorLuts();
      _disposeFallbackGlyphs();
      changed = true;
    }
    if ((_dpr - dpr).abs() > 0.05) {
      _dpr = dpr;
      _disposeAtlases();
      changed = true;
    }
    if ((_topSafe - topSafe).abs() > 0.5 ||
        _enableHeaderFade != enableHeaderFade) {
      _topSafe = topSafe;
      _enableHeaderFade = enableHeaderFade;
      changed = true;
    }
    _ensureActiveAtlas();
    return changed;
  }

  bool updateStyleAndLayout({
    required AmbientBackgroundStyle style,
    required double topSafe,
    required bool enableHeaderFade,
    required bool allowEntrance,
  }) {
    var changed = false;
    _allowEntrance = allowEntrance;
    if (_style != style) {
      _style = style;
      _ensureActiveAtlas();
      changed = true;
    }
    if ((_topSafe - topSafe).abs() > 0.5 ||
        _enableHeaderFade != enableHeaderFade) {
      _topSafe = topSafe;
      _enableHeaderFade = enableHeaderFade;
      changed = true;
    }
    return changed;
  }

  void _rebuildColorLuts() {
    // Restrained crisp ceilings:
    // - Square matrix: light 0.56 / dark 0.52
    // - ASCII glyphs:  light 0.50 / dark 0.46
    final sqMax = _dark ? 0.52 : 0.56;
    _squareColorLut[0] = 0;
    for (var i = 1; i <= _squareLevels; i++) {
      _squareColorLut[i] =
          _ink.withValues(alpha: sqMax * _squareAlphaFactors[i]).toARGB32();
    }

    final asciiMax = _dark ? 0.46 : 0.50;
    final count = _AsciiGlyphAtlas.glyphs.length;
    _asciiColorLut[0] = 0;
    for (var i = 1; i < count; i++) {
      final t = i / (count - 1);
      _asciiColorLut[i] =
          _ink.withValues(alpha: asciiMax * (0.44 + 0.56 * t)).toARGB32();
    }
  }

  void _ensureActiveAtlas() {
    if (_style == AmbientBackgroundStyle.ascii) {
      _ensureAsciiAtlas();
    } else {
      _ensureSquareAtlas();
    }
  }

  void _ensureSquareAtlas() {
    if (_squareAtlas != null || _squareAtlasAttempted) return;
    _squareAtlasAttempted = true;
    _squareAtlas = _SquareCellAtlas.bake(_dpr);
  }

  void _ensureAsciiAtlas() {
    if (_asciiAtlas != null || _asciiAtlasAttempted) return;
    _asciiAtlasAttempted = true;
    _asciiAtlas = _AsciiGlyphAtlas.bake(_dpr);
    if (_asciiAtlas == null) {
      _ensureFallbackGlyphs();
    }
  }

  void _ensureFallbackGlyphs() {
    if (_fallbackGlyphs.isNotEmpty) return;
    final maxAlpha = _dark ? 0.46 : 0.50;
    final count = _AsciiGlyphAtlas.glyphs.length;
    _fallbackGlyphs = List<ui.Paragraph>.generate(count, (i) {
      final t = i / (count - 1);
      final color = _ink.withValues(alpha: maxAlpha * (0.44 + 0.56 * t));
      return (ui.ParagraphBuilder(
              ui.ParagraphStyle(
                fontFamily: 'monospace',
                fontSize: 7.0,
                height: 1.0,
                fontWeight: FontWeight.w600,
                textAlign: TextAlign.center,
              ),
            )
            ..pushStyle(ui.TextStyle(color: color))
            ..addText(_AsciiGlyphAtlas.glyphs[i]))
          .build()
        ..layout(const ui.ParagraphConstraints(width: _asciiStep));
    }, growable: false);
  }

  void _ensureAtlasCapacity(int needed) {
    if (needed <= _atlasCapacity) return;
    var next = _atlasCapacity;
    while (next < needed) {
      next *= 2;
    }
    _atlasCapacity = next;
    _rawTransforms = Float32List(next * 4);
    _rawRects = Float32List(next * 4);
    _rawColors = Int32List(next);
  }

  void _disposeAtlases() {
    _squareAtlas?.dispose();
    _squareAtlas = null;
    _squareAtlasAttempted = false;
    _asciiAtlas?.dispose();
    _asciiAtlas = null;
    _asciiAtlasAttempted = false;
  }

  void _disposeFallbackGlyphs() {
    for (final p in _fallbackGlyphs) {
      p.dispose();
    }
    _fallbackGlyphs = const <ui.Paragraph>[];
  }

  void dispose() {
    _disposeAtlases();
    _disposeFallbackGlyphs();
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width < 8 || size.height < 8) return;
    simulation.configure(
      size,
      topSafe: _enableHeaderFade ? _topSafe : 0.0,
      allowEntrance: _allowEntrance,
    );

    final isAscii = _style == AmbientBackgroundStyle.ascii;
    _ensureActiveAtlas();

    final step = isAscii ? _asciiStep : _squareStep;
    final cols = (size.width / step).ceil();
    final rows = (size.height / step).ceil();
    if (cols <= 0 || rows <= 0) return;

    final totalCells = cols * rows;
    if (_cellVal.length < totalCells) {
      _cellVal = Uint8List(totalCells);
    }
    if (_touchedCells.length < totalCells) {
      _touchedCells = Int32List(totalCells);
    }
    _touchedCount = 0;

    // 1. Optional cold-start / toggle-on organic sumi-ink drop bloom in the
    //    exact same square-cell / ASCII sparse dirty buffer (zero cost after
    //    ~1.6s when the bloom finishes dissolving).
    if (simulation.hasActiveInkDrops) {
      final tIntro = simulation.introElapsed;
      final dropCount = simulation.activeInkDropCount;
      for (var i = 0; i < dropCount; i++) {
        _rasterizeInkDrop(
          simulation.inkDrops[i],
          tIntro,
          cols,
          rows,
          step,
          size.height,
        );
      }
    }

    // 2. Per-segment & per-fin tight micro-AABB rasterization into sparse
    //    pre-dither buffer (first-touch dedup + strict [0..cols-1, 0..rows-1]
    //    clamping for pond-window overflow).
    final minBodyHalfW = isAscii ? 2.4 : 1.85;
    for (final koi in simulation.fish) {
      if (koi.entryWaiting) continue;
      _rasterizeBodySegments(koi, cols, rows, step, size.height, minBodyHalfW);
      for (var i = 0; i < koi.fins.length; i++) {
        _rasterizeFinBlade(koi, koi.fins[i], cols, rows, step, size.height);
      }
      _rasterizeFinBlade(koi, koi.tailUpper, cols, rows, step, size.height);
      _rasterizeFinBlade(koi, koi.tailLower, cols, rows, step, size.height);
      _rasterizeFinBlade(koi, koi.tailWeb, cols, rows, step, size.height);
    }

    if (_touchedCount == 0) return;

    // 2. Single post-merge Bayer dithering + zero-GC drawRawAtlas submission.
    if (isAscii) {
      _emitAsciiSprites(canvas, cols, step);
    } else {
      _emitSquareSprites(canvas, cols, step);
    }
  }

  /// Rasterizes a single organic sumi-ink drop blooming and dissolving on rice
  /// paper into the shared sparse pre-dither buffer (zero heap allocations).
  void _rasterizeInkDrop(
    InkBloomDrop drop,
    double introElapsed,
    int cols,
    int rows,
    double step,
    double viewHeight,
  ) {
    final localT = introElapsed - drop.delay;
    if (localT <= 0.0 || localT >= drop.duration || drop.maxRadius <= 4.0) {
      return;
    }

    final p = (localT / drop.duration).clamp(0.0, 1.0);
    // Smooth capillary wicking curve: brisk initial bloom slowing into paper.
    final eased = 1.0 - math.pow(1.0 - p, 2.65).toDouble();
    final radius = drop.maxRadius * (0.07 + 0.93 * eased);

    // Gentle fade-in (0..0.08) + long graceful ink dissolution (0.22..1.0).
    final fadeIn = (p / 0.08).clamp(0.0, 1.0);
    final fadeOut = p <= 0.22
        ? 1.0
        : math.pow(1.0 - ((p - 0.22) / 0.78).clamp(0.0, 1.0), 1.65).toDouble();
    final lifeEnv = fadeIn * fadeOut * drop.strength;
    if (lifeEnv <= 0.015) return;

    // Max possible lobe distortion is 1 + 0.13 + 0.08 + 0.05 = 1.26.
    final maxReach = radius * 1.28 + step;
    final rawMinCol = ((drop.cx - maxReach) / step).floor();
    final rawMaxCol = ((drop.cx + maxReach) / step).ceil();
    if (rawMaxCol < 0 || rawMinCol >= cols) return;
    final rawMinRow = ((drop.cy - maxReach) / step).floor();
    final rawMaxRow = ((drop.cy + maxReach) / step).ceil();
    if (rawMaxRow < 0 || rawMinRow >= rows) return;

    final minCol = rawMinCol < 0 ? 0 : rawMinCol;
    final maxCol = rawMaxCol >= cols ? cols - 1 : rawMaxCol;
    final minRow = rawMinRow < 0 ? 0 : rawMinRow;
    final maxRow = rawMaxRow >= rows ? rows - 1 : rawMaxRow;

    final maxReachSq = maxReach * maxReach;
    final coreFade = (1.0 - p / 0.50).clamp(0.0, 1.0);
    final coreWeight = coreFade * coreFade * 0.92;
    final ringWidth = 0.20 + 0.15 * p;
    final invRingWidth = 1.0 / ringWidth;
    final showEcho = p > 0.16;
    final cx = drop.cx;
    final cy = drop.cy;
    final phaseA = drop.phaseA;
    final phaseB = drop.phaseB;

    for (var row = minRow; row <= maxRow; row++) {
      final gy = (row + 0.5) * step;
      final env = _verticalEnvelope(gy, viewHeight);
      if (env <= 0.01) continue;
      final dy = gy - cy;
      final dySq = dy * dy;
      final rowOffset = row * cols;

      for (var col = minCol; col <= maxCol; col++) {
        final gx = (col + 0.5) * step;
        final dx = gx - cx;
        final distSq = dx * dx + dySq;
        if (distSq >= maxReachSq) continue;

        final dist = math.sqrt(distSq);
        final theta = dist > 1e-4 ? math.atan2(dy, dx) : 0.0;
        final lobe =
            1.0 +
            0.13 * math.sin(3.0 * theta + phaseA) +
            0.08 * math.sin(5.0 * theta + phaseB) +
            0.05 * math.sin(7.0 * theta - phaseA);
        final nr = dist / (radius * lobe);
        if (nr >= 1.12) continue;

        // 1. Early wet ink drop center absorbing quickly into rice paper.
        var ink = 0.0;
        if (coreWeight > 0.01 && nr < 1.0) {
          ink = (1.0 - nr * nr) * coreWeight;
        }

        // 2. Advancing capillary water-ink rim (sumi-e diffusion ring).
        final ringD = (nr - 0.84).abs() * invRingWidth;
        if (ringD < 1.0) {
          final u = 1.0 - ringD;
          final ringTone = u * u * 0.86;
          if (ringTone > ink) ink = ringTone;
        }

        // 3. Soft secondary inner water ripple echo.
        if (showEcho) {
          final echoD = (nr - 0.52).abs() * 6.25;
          if (echoD < 1.0) {
            final echoTone = (1.0 - echoD) * 0.36;
            if (echoTone > ink) ink = echoTone;
          }
        }

        final finalVal = (ink * lifeEnv * env * 255.0).round().clamp(0, 255);
        if (finalVal > 0) {
          _writeCell(rowOffset + col, finalVal);
        }
      }
    }
  }

  /// Writes continuous pre-dither intensity [val] (`1..255`) into `_cellVal`
  /// with first-touch dedup so every touched cell is emitted at most once.
  void _writeCell(int idx, int val) {
    if (val <= 0) return;
    final prev = _cellVal[idx];
    if (prev == 0) {
      _touchedCells[_touchedCount++] = idx;
      _cellVal[idx] = val;
    } else if (val > prev) {
      _cellVal[idx] = val;
    }
  }

  void _rasterizeBodySegments(
    KoiFish koi,
    int cols,
    int rows,
    double step,
    double viewHeight,
    double minHalfW,
  ) {
    final jx = koi.jointX;
    final jy = koi.jointY;
    final hw = koi.jointHalfW;
    final nxArr = koi.normalX;
    final nyArr = koi.normalY;
    final inkW = koi.inkWeight;
    final dorsalCenter = (-koi.turnCurvature * 0.28).clamp(-0.34, 0.34);
    const invSegs = 1.0 / (kKoiJointCount - 1);

    for (var j = 0; j < kKoiJointCount - 1; j++) {
      final ax = jx[j];
      final ay = jy[j];
      final bx = jx[j + 1];
      final by = jy[j + 1];
      final rA = math.max(minHalfW, hw[j]);
      final rB = math.max(minHalfW, hw[j + 1]);
      final pad = (rA > rB ? rA : rB) + step * 0.5;

      final minX = (ax < bx ? ax : bx) - pad;
      final maxX = (ax > bx ? ax : bx) + pad;
      final minY = (ay < by ? ay : by) - pad;
      final maxY = (ay > by ? ay : by) + pad;

      final rawMinCol = (minX / step).floor();
      final rawMaxCol = (maxX / step).ceil();
      if (rawMaxCol < 0 || rawMinCol >= cols) continue;
      final rawMinRow = (minY / step).floor();
      final rawMaxRow = (maxY / step).ceil();
      if (rawMaxRow < 0 || rawMinRow >= rows) continue;

      final minCol = rawMinCol < 0 ? 0 : rawMinCol;
      final maxCol = rawMaxCol >= cols ? cols - 1 : rawMaxCol;
      final minRow = rawMinRow < 0 ? 0 : rawMinRow;
      final maxRow = rawMaxRow >= rows ? rows - 1 : rawMaxRow;

      final abx = bx - ax;
      final aby = by - ay;
      final abLenSq = abx * abx + aby * aby;
      final invAbLenSq = abLenSq > 1e-5 ? (1.0 / abLenSq) : 0.0;

      final nAx = nxArr[j];
      final nAy = nyArr[j];
      final nBx = nxArr[j + 1];
      final nBy = nyArr[j + 1];

      for (var row = minRow; row <= maxRow; row++) {
        final gy = (row + 0.5) * step;
        final env = _verticalEnvelope(gy, viewHeight);
        if (env <= 0.01) continue;
        final rowOffset = row * cols;

        for (var col = minCol; col <= maxCol; col++) {
          final gx = (col + 0.5) * step;
          var t = ((gx - ax) * abx + (gy - ay) * aby) * invAbLenSq;
          if (t < 0.0) {
            t = 0.0;
          } else if (t > 1.0) {
            t = 1.0;
          }

          final cx = ax + abx * t;
          final cy = ay + aby * t;
          final r = rA + (rB - rA) * t;
          final dx = gx - cx;
          final dy = gy - cy;
          final distSq = dx * dx + dy * dy;
          final rSq = r * r;
          if (distSq >= rSq) continue;

          // Interpolated unit left normal for signed 3D cylindrical relief.
          var nx = nAx + (nBx - nAx) * t;
          var ny = nAy + (nBy - nAy) * t;
          final nLenSq = nx * nx + ny * ny;
          if (nLenSq > 1e-5) {
            final invN = 1.0 / math.sqrt(nLenSq);
            nx *= invN;
            ny *= invN;
          }

          final signedLat = dx * nx + dy * ny;
          final u = (signedLat / r).clamp(-1.0, 1.0);
          final absU = u.abs();
          final nz = math.sqrt(math.max(0.0, 1.0 - u * u));

          // 3D cylindrical normal dotted with top-left directional light.
          final ndotl = (nx * u * _lightX + ny * u * _lightY + nz * _lightZ)
              .clamp(0.0, 1.0);

          final s = (j + t) * invSegs;
          var tone = _shadeVarietyBody(
            variety: koi.variety,
            s: s,
            u: u,
            absU: absU,
            ndotl: ndotl,
            dorsalCenter: dorsalCenter,
          );

          final finalVal = (tone * inkW * env * 255.0).round().clamp(0, 255);
          if (finalVal > 0) {
            _writeCell(rowOffset + col, finalVal);
          }
        }
      }
    }
  }

  /// Variety-specific 3D top-down lit halftone body shading + monochrome sumi
  /// ink markings (zero heap allocations, evaluated in smooth body `(s, u)`).
  static double _shadeVarietyBody({
    required KoiVariety variety,
    required double s,
    required double u,
    required double absU,
    required double ndotl,
    required double dorsalCenter,
  }) {
    // Base cylindrical top-left 3D lighting.
    var tone = 0.94 - ndotl * 0.58;

    switch (variety) {
      case KoiVariety.classicKoi:
        // Lighter sunlit white-porcelain back so 3 organic sumi ink blotches
        // (Taisho/Shiro Utsuri character) pop crisply on the square matrix.
        tone *= 0.88;
        if (absU > 0.66) {
          final rimT = ((absU - 0.66) / 0.34).clamp(0.0, 1.0);
          final rimTarget = 0.88 + (1.0 - ndotl) * 0.12;
          tone += (rimTarget - tone) * (rimT * 0.74);
        }
        // 3 organic sumi blotches riding cleanly in body-local (s, u) space.
        final p1 = _blotchMask(s, u, 0.20, 0.24, 0.105, 0.56);
        final p2 = _blotchMask(s, u, 0.47, -0.22, 0.115, 0.60);
        final p3 = _blotchMask(s, u, 0.68, 0.18, 0.075, 0.48);
        final patch = math.max(p1, math.max(p2, p3));
        if (patch > 0.0) {
          tone += (0.99 - tone) * patch * 0.92;
        }
        if (s > 0.28 && s < 0.68) {
          final dDist = (u - dorsalCenter).abs();
          if (dDist < 0.20) {
            final crest =
                (1.0 - dDist / 0.20) * math.sin(((s - 0.28) / 0.40) * math.pi);
            if (0.90 > tone) tone += (0.90 - tone) * crest * 0.72;
          }
        }
        if (s < 0.08 && absU > 0.48) {
          tone = math.max(tone, 0.84);
        }
        return tone;

      case KoiVariety.butterflyKoi:
        // Pale luminous white-silk body with crisp dark sumi outline & fine
        // central spine ridge (ethereal ink-sketch veil-tail aesthetic).
        tone = 0.68 - ndotl * 0.38;
        if (absU > 0.60) {
          final rimT = ((absU - 0.60) / 0.40).clamp(0.0, 1.0);
          final rimTarget = 0.92 + (1.0 - ndotl) * 0.08;
          tone += (rimTarget - tone) * (rimT * 0.86);
        }
        if (s > 0.18 && s < 0.74) {
          final dDist = (u - dorsalCenter).abs();
          if (dDist < 0.17) {
            final crest =
                (1.0 - dDist / 0.17) * math.sin(((s - 0.18) / 0.56) * math.pi);
            if (0.86 > tone) tone += (0.86 - tone) * crest * 0.76;
          }
        }
        if (s < 0.09 && absU > 0.42) {
          tone = math.max(tone, 0.86);
        }
        return tone;

      case KoiVariety.ryukinGoldfish:
        // Plump luminous 3D goldfish belly with signature dark ink forehead
        // crown (Tancho / sumi crown) and crisp rim contour.
        tone = 0.86 - ndotl * 0.50;
        if (absU > 0.68) {
          final rimT = ((absU - 0.68) / 0.32).clamp(0.0, 1.0);
          final rimTarget = 0.88 + (1.0 - ndotl) * 0.12;
          tone += (rimTarget - tone) * (rimT * 0.72);
        }
        // Bold rounded ink crown on forehead (s ~ 0.04..0.24).
        final crown = _blotchMask(s, u, 0.13, 0.0, 0.095, 0.56);
        if (crown > 0.0) {
          tone += (0.99 - tone) * crown * 0.94;
        }
        if (s > 0.34 && s < 0.72) {
          final dDist = (u - dorsalCenter).abs();
          if (dDist < 0.18) {
            final crest =
                (1.0 - dDist / 0.18) * math.sin(((s - 0.34) / 0.38) * math.pi);
            if (0.86 > tone) tone += (0.86 - tone) * crest * 0.68;
          }
        }
        return tone;

      case KoiVariety.slenderMinnow:
        // Crisp dark sumi dorsal stripe running cleanly along slender willow back.
        tone = 0.92 - ndotl * 0.46;
        if (absU > 0.64) {
          final rimT = ((absU - 0.64) / 0.36).clamp(0.0, 1.0);
          tone += (0.90 - tone) * (rimT * 0.70);
        }
        if (s > 0.06 && s < 0.86 && absU < 0.48) {
          final stripe = (1.0 - absU / 0.48);
          final stripeTarget = 0.97;
          tone += (stripeTarget - tone) * (0.52 + 0.42 * stripe);
        }
        return tone;
    }
  }

  /// Smooth elliptical sumi-ink blotch mask in fish-local `(s, u)` coordinates.
  static double _blotchMask(
    double s,
    double u,
    double cs,
    double cu,
    double rs,
    double ru,
  ) {
    final ds = (s - cs) / rs;
    final du = (u - cu) / ru;
    final dSq = ds * ds + du * du;
    if (dSq >= 1.0) return 0.0;
    final t = 1.0 - dSq;
    return t * t;
  }

  void _rasterizeFinBlade(
    KoiFish koi,
    KoiFinBlade fin,
    int cols,
    int rows,
    double step,
    double viewHeight,
  ) {
    final maxR = fin.maxHalfW;
    if (maxR <= 0.2) return;

    // Two piecewise blade spans: root (A) -> mid (M) and mid (M) -> tip (B).
    _rasterizeFinSpan(
      ax: fin.ax,
      ay: fin.ay,
      bx: fin.mx,
      by: fin.my,
      rA: fin.baseHalfW,
      rB: fin.midHalfW,
      tOffset: 0.0,
      tSpan: 0.54,
      leadingSign: fin.leadingSign,
      toneScale: fin.toneScale * koi.inkWeight,
      cols: cols,
      rows: rows,
      step: step,
      viewHeight: viewHeight,
    );
    _rasterizeFinSpan(
      ax: fin.mx,
      ay: fin.my,
      bx: fin.bx,
      by: fin.by,
      rA: fin.midHalfW,
      rB: fin.tipHalfW,
      tOffset: 0.54,
      tSpan: 0.46,
      leadingSign: fin.leadingSign,
      toneScale: fin.toneScale * koi.inkWeight,
      cols: cols,
      rows: rows,
      step: step,
      viewHeight: viewHeight,
    );
  }

  void _rasterizeFinSpan({
    required double ax,
    required double ay,
    required double bx,
    required double by,
    required double rA,
    required double rB,
    required double tOffset,
    required double tSpan,
    required double leadingSign,
    required double toneScale,
    required int cols,
    required int rows,
    required double step,
    required double viewHeight,
  }) {
    final pad = math.max(rA, rB) + step * 0.5;
    final minX = (ax < bx ? ax : bx) - pad;
    final maxX = (ax > bx ? ax : bx) + pad;
    final minY = (ay < by ? ay : by) - pad;
    final maxY = (ay > by ? ay : by) + pad;

    final rawMinCol = (minX / step).floor();
    final rawMaxCol = (maxX / step).ceil();
    if (rawMaxCol < 0 || rawMinCol >= cols) return;
    final rawMinRow = (minY / step).floor();
    final rawMaxRow = (maxY / step).ceil();
    if (rawMaxRow < 0 || rawMinRow >= rows) return;

    final minCol = rawMinCol < 0 ? 0 : rawMinCol;
    final maxCol = rawMaxCol >= cols ? cols - 1 : rawMaxCol;
    final minRow = rawMinRow < 0 ? 0 : rawMinRow;
    final maxRow = rawMaxRow >= rows ? rows - 1 : rawMaxRow;

    final abx = bx - ax;
    final aby = by - ay;
    final abLenSq = abx * abx + aby * aby;
    if (abLenSq < 1e-5) return;
    final abLen = math.sqrt(abLenSq);
    final invAbLenSq = 1.0 / abLenSq;
    // Unit left normal of the fin span.
    final fnx = -aby / abLen;
    final fny = abx / abLen;

    for (var row = minRow; row <= maxRow; row++) {
      final gy = (row + 0.5) * step;
      final env = _verticalEnvelope(gy, viewHeight);
      if (env <= 0.01) continue;
      final rowOffset = row * cols;

      for (var col = minCol; col <= maxCol; col++) {
        final gx = (col + 0.5) * step;
        var localT = ((gx - ax) * abx + (gy - ay) * aby) * invAbLenSq;
        if (localT < 0.0) {
          localT = 0.0;
        } else if (localT > 1.0) {
          localT = 1.0;
        }

        final cx = ax + abx * localT;
        final cy = ay + aby * localT;
        final dx = gx - cx;
        final dy = gy - cy;

        // Asymmetric crescent contour: full crisp leading edge, subtly carved
        // trailing edge for clean negative space against the tapering body.
        final signedLat = (dx * fnx + dy * fny) * leadingSign;
        final baseR = math.max(1.45, rA + (rB - rA) * localT);
        final allowedR = signedLat >= 0.0 ? baseR * 1.08 : baseR * 0.72;
        final distSq = dx * dx + dy * dy;
        if (distSq >= allowedR * allowedR) continue;

        final normD = math.sqrt(distSq) / allowedR;
        final globalT = tOffset + localT * tSpan;

        // Crisp leading-ray highlight + delicate silk fade toward outer tip.
        final leadingBoost = signedLat >= 0.0 ? 0.16 * (1.0 - normD) : 0.0;
        final edgeProfile = (1.0 - normD * 0.52);
        final tipFade = 1.0 - globalT * 0.34;
        final tone = (edgeProfile * tipFade + leadingBoost) * toneScale;

        final finalVal = (tone * env * 255.0).round().clamp(0, 255);
        if (finalVal > 0) {
          _writeCell(rowOffset + col, finalVal);
        }
      }
    }
  }

  /// Post-merge Bayer dither + single zero-GC `canvas.drawRawAtlas` for crisp
  /// square-cell halftone mode.
  void _emitSquareSprites(Canvas canvas, int cols, double step) {
    final atlas = _squareAtlas;
    final touched = _touchedCount;
    if (atlas != null) {
      _ensureAtlasCapacity(touched);
      final srcFlat = atlas.srcRectsFlat;
      final invScale = atlas.invScale;
      final halfTile = atlas.logicalTileSize * 0.5;
      final transforms = _rawTransforms;
      final rects = _rawRects;
      final colors = _rawColors;
      final lut = _squareColorLut;

      var spriteCount = 0;
      for (var i = 0; i < touched; i++) {
        final idx = _touchedCells[i];
        final raw = _cellVal[idx];
        _cellVal[idx] = 0;
        if (raw <= 0) continue;

        final row = idx ~/ cols;
        final col = idx - row * cols;
        final density = raw * (1.0 / 255.0);
        final bayer = (_bayer4[(row & 3) * 4 + (col & 3)] + 0.5) / 16.0 - 0.5;
        final level = ((density + bayer * 0.15) * _squareLevels + 0.38)
            .floor()
            .clamp(0, _squareLevels);
        if (level <= 0) continue;

        final o = spriteCount * 4;
        final sOff = level * 4;
        rects[o] = srcFlat[sOff];
        rects[o + 1] = srcFlat[sOff + 1];
        rects[o + 2] = srcFlat[sOff + 2];
        rects[o + 3] = srcFlat[sOff + 3];

        transforms[o] = invScale;
        transforms[o + 1] = 0.0;
        transforms[o + 2] = (col + 0.5) * step - halfTile;
        transforms[o + 3] = (row + 0.5) * step - halfTile;

        colors[spriteCount] = lut[level];
        spriteCount++;
      }

      if (spriteCount > 0) {
        canvas.drawRawAtlas(
          atlas.image,
          Float32List.sublistView(transforms, 0, spriteCount * 4),
          Float32List.sublistView(rects, 0, spriteCount * 4),
          Int32List.sublistView(colors, 0, spriteCount),
          BlendMode.modulate,
          null,
          _atlasPaint,
        );
      }
      return;
    }

    // Headless test fallback if picture.toImageSync is unavailable.
    final lut = _squareColorLut;
    for (var i = 0; i < touched; i++) {
      final idx = _touchedCells[i];
      final raw = _cellVal[idx];
      _cellVal[idx] = 0;
      if (raw <= 0) continue;

      final row = idx ~/ cols;
      final col = idx - row * cols;
      final density = raw * (1.0 / 255.0);
      final bayer = (_bayer4[(row & 3) * 4 + (col & 3)] + 0.5) / 16.0 - 0.5;
      final level = ((density + bayer * 0.15) * _squareLevels + 0.38)
          .floor()
          .clamp(0, _squareLevels);
      if (level <= 0) continue;

      final side = step * _SquareCellAtlas.widthFractions[level];
      final cx = (col + 0.5) * step;
      final cy = (row + 0.5) * step;
      _fallbackSquarePaint.color = Color(lut[level] & 0xFFFFFFFF);
      canvas.drawRect(
        Rect.fromCenter(center: Offset(cx, cy), width: side, height: side),
        _fallbackSquarePaint,
      );
    }
  }

  /// Post-merge Bayer dither + single zero-GC `canvas.drawRawAtlas` for ASCII
  /// glyph mode.
  void _emitAsciiSprites(Canvas canvas, int cols, double step) {
    final atlas = _asciiAtlas;
    final touched = _touchedCount;
    final maxLevel = _AsciiGlyphAtlas.glyphs.length - 1;

    if (atlas != null) {
      _ensureAtlasCapacity(touched);
      final srcFlat = atlas.srcRectsFlat;
      final invScale = atlas.invScale;
      final halfW = atlas.tileWidth * 0.5;
      final halfH = atlas.tileHeight * 0.5;
      final transforms = _rawTransforms;
      final rects = _rawRects;
      final colors = _rawColors;
      final lut = _asciiColorLut;

      var spriteCount = 0;
      for (var i = 0; i < touched; i++) {
        final idx = _touchedCells[i];
        final raw = _cellVal[idx];
        _cellVal[idx] = 0;
        if (raw <= 0) continue;

        final row = idx ~/ cols;
        final col = idx - row * cols;
        final density = raw * (1.0 / 255.0);
        final bayer = (_bayer4[(row & 3) * 4 + (col & 3)] + 0.5) / 16.0 - 0.5;
        final level = ((density + bayer * 0.12) * maxLevel + 0.35)
            .floor()
            .clamp(0, maxLevel);
        if (level <= 0) continue;

        final o = spriteCount * 4;
        final sOff = level * 4;
        rects[o] = srcFlat[sOff];
        rects[o + 1] = srcFlat[sOff + 1];
        rects[o + 2] = srcFlat[sOff + 2];
        rects[o + 3] = srcFlat[sOff + 3];

        transforms[o] = invScale;
        transforms[o + 1] = 0.0;
        transforms[o + 2] = (col + 0.5) * step - halfW;
        transforms[o + 3] = (row + 0.5) * step - halfH;

        colors[spriteCount] = lut[level];
        spriteCount++;
      }

      if (spriteCount > 0) {
        canvas.drawRawAtlas(
          atlas.image,
          Float32List.sublistView(transforms, 0, spriteCount * 4),
          Float32List.sublistView(rects, 0, spriteCount * 4),
          Int32List.sublistView(colors, 0, spriteCount),
          BlendMode.modulate,
          null,
          _atlasPaint,
        );
      }
      return;
    }

    // Headless test fallback when toImageSync is unavailable.
    _ensureFallbackGlyphs();
    for (var i = 0; i < touched; i++) {
      final idx = _touchedCells[i];
      final raw = _cellVal[idx];
      _cellVal[idx] = 0;
      if (raw <= 0) continue;
      final row = idx ~/ cols;
      final col = idx - row * cols;
      final density = raw * (1.0 / 255.0);
      final bayer = (_bayer4[(row & 3) * 4 + (col & 3)] + 0.5) / 16.0 - 0.5;
      final level = ((density + bayer * 0.12) * maxLevel + 0.35)
          .floor()
          .clamp(0, maxLevel);
      if (level <= 0 || level >= _fallbackGlyphs.length) continue;
      canvas.drawParagraph(
        _fallbackGlyphs[level],
        Offset(col * step, row * step),
      );
    }
  }

  /// Vertical readability envelope:
  /// - Softly attenuates across the unbacked 32pt page header (`topSafe + 88dp`)
  ///   so ink squares never compete with top page titles.
  /// - Gently feathers the last 10dp at the bottom edge of the physically
  ///   isolated container above `PrismLiquidDock`.
  double _verticalEnvelope(double y, double height) {
    var factor = 1.0;
    if (_enableHeaderFade) {
      final statusFloor = _topSafe;
      final titleFloor = _topSafe + 88.0;
      if (y <= statusFloor) {
        return 0.0;
      } else if (y < statusFloor + 18.0) {
        final u = ((y - statusFloor) / 18.0).clamp(0.0, 1.0);
        factor *= u * u * (3.0 - 2.0 * u) * 0.38;
      } else if (y < titleFloor) {
        final u = ((y - (statusFloor + 18.0)) / 70.0).clamp(0.0, 1.0);
        factor *= 0.38 + 0.62 * (u * u * (3.0 - 2.0 * u));
      }
    }

    final bottomDist = height - y;
    if (bottomDist < 10.0) {
      final u = (bottomDist / 10.0).clamp(0.0, 1.0);
      factor *= u * u * (3.0 - 2.0 * u);
    }
    return factor;
  }

  @override
  bool shouldRepaint(_KoiSchoolPainter oldDelegate) =>
      oldDelegate.simulation != simulation || oldDelegate.paintTick != paintTick;
}

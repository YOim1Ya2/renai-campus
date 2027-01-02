import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Offset, Size;

/// Number of articulated spine vertebrae per fish from snout (0) to caudal root (13).
const int kKoiJointCount = 14;

/// Fixed-capacity ring buffer size for smooth historical head trail (~307dp span).
const int kKoiTrailCapacity = 96;

/// Four distinct traditional ink-pond silhouettes sharing one cohesive aesthetic:
/// - [classicKoi]: streamlined athletic koi with sumi ink blotches & swallowtail.
/// - [butterflyKoi]: pale porcelain-ink veil-tail koi with long billowing fins.
/// - [ryukinGoldfish]: plump short-bodied Ryukin goldfish with ink crown & fan skirt.
/// - [slenderMinnow]: willow-leaf slender minnow with crisp dark dorsal stripe.
enum KoiVariety {
  classicKoi,
  butterflyKoi,
  ryukinGoldfish,
  slenderMinnow,
}

/// Curved swept fin blade geometry (quadratic 3-point spine + asymmetric edge
/// contour) for pectoral fins, pelvic fins, and forked/fan caudal tail lobes.
class KoiFinBlade {
  double ax = 0.0;
  double ay = 0.0;
  double mx = 0.0;
  double my = 0.0;
  double bx = 0.0;
  double by = 0.0;
  double baseHalfW = 0.0;
  double midHalfW = 0.0;
  double tipHalfW = 0.0;
  double toneScale = 0.72;

  /// `+1.0` or `-1.0` indicating which local normal side is the convex leading
  /// edge; the opposite trailing edge carves gently inward for crisp negative
  /// space between fin and tapering torso.
  double leadingSign = 1.0;

  double get maxHalfW => math.max(baseHalfW, math.max(midHalfW, tipHalfW));
}

/// Single organic sumi-ink drop blooming into rice paper during startup intro.
class InkBloomDrop {
  double cx = 0.0;
  double cy = 0.0;
  double maxRadius = 0.0;
  double delay = 0.0;
  double duration = 1.4;
  double phaseA = 0.0;
  double phaseB = 0.0;
  double strength = 1.0;
}

/// Mutable articulated fish state with variety-specific anatomy, swimming
/// temperament, fixed-capacity historical trail buffer, and precomputed
/// zero-allocation spine/fin arrays for 120Hz rasterization.
class KoiFish {
  KoiFish({
    required this.id,
    required this.variety,
    required this.nominalLength,
    required this.nominalSpeed,
    required this.inkWeight,
    required this.phaseRate,
    required this.wanderFreqA,
    required this.wanderFreqB,
    required this.wanderPhaseA,
    required this.wanderPhaseB,
    required this.minTurnRadiusFactor,
    required this.waveHeadAmp,
    required this.waveTailAmp,
    required this.headYawAmp,
    required this.strokeSurgeAmp,
    required this.tailReachFactor,
  }) : bodyLength = nominalLength,
       baseSpeed = nominalSpeed,
       segLength = nominalLength / (kKoiJointCount - 1),
       jointX = Float32List(kKoiJointCount),
       jointY = Float32List(kKoiJointCount),
       jointHalfW = Float32List(kKoiJointCount),
       tangentX = Float32List(kKoiJointCount),
       tangentY = Float32List(kKoiJointCount),
       normalX = Float32List(kKoiJointCount),
       normalY = Float32List(kKoiJointCount),
       _baseX = Float32List(kKoiJointCount),
       _baseY = Float32List(kKoiJointCount),
       _rawX = Float32List(kKoiJointCount),
       _rawY = Float32List(kKoiJointCount),
       _trailX = Float32List(kKoiTrailCapacity),
       _trailY = Float32List(kKoiTrailCapacity) {
    applyScale(1.0);
  }

  final int id;
  final KoiVariety variety;
  final double nominalLength;
  final double nominalSpeed;
  final double inkWeight;
  final double phaseRate;
  final double wanderFreqA;
  final double wanderFreqB;
  double wanderPhaseA;
  double wanderPhaseB;
  final double minTurnRadiusFactor;
  final double waveHeadAmp;
  final double waveTailAmp;
  final double headYawAmp;
  final double strokeSurgeAmp;
  final double tailReachFactor;

  double bodyLength;
  double baseSpeed;
  double segLength;

  /// Continuous floating-point snout position (advances smoothly every 120Hz tick).
  double headX = 0.0;
  double headY = 0.0;
  double heading = 0.0;
  double angularVelocity = 0.0;
  double turnCurvature = 0.0;
  double swimPhase = 0.0;
  double startleBoost = 0.0;
  double startleCooldown = 0.0;
  double startleTargetHeading = 0.0;

  /// Staggered off-screen entrance schedule used during startup ink-bloom intro.
  double entryDelay = 0.0;
  double entryGuideRemaining = 0.0;
  double entryTargetX = 0.0;
  double entryTargetY = 0.0;
  bool entryWaiting = false;

  /// Final rendered spine vertebrae (exact fixed bone lengths & bounded bends).
  final Float32List jointX;
  final Float32List jointY;
  final Float32List jointHalfW;

  /// Unit snout-ward tangents and left-hand normals on final rendered joints.
  final Float32List tangentX;
  final Float32List tangentY;
  final Float32List normalX;
  final Float32List normalY;

  /// Pre-allocated per-frame scratch arrays (never written back into trail).
  final Float32List _baseX;
  final Float32List _baseY;
  final Float32List _rawX;
  final Float32List _rawY;

  /// Fixed-capacity ring buffer of smooth historical head positions.
  final Float32List _trailX;
  final Float32List _trailY;
  int _trailHeadIdx = 0;
  int _trailCount = 0;

  // 0: left pectoral, 1: right pectoral, 2: left pelvic, 3: right pelvic
  final List<KoiFinBlade> fins = List<KoiFinBlade>.generate(
    4,
    (_) => KoiFinBlade(),
    growable: false,
  );

  // Caudal tail: two curved outer lobes + central web/fan membrane.
  final KoiFinBlade tailUpper = KoiFinBlade();
  final KoiFinBlade tailLower = KoiFinBlade();
  final KoiFinBlade tailWeb = KoiFinBlade();

  Offset get head => Offset(jointX[0], jointY[0]);
  Offset get midBody => Offset(jointX[5], jointY[5]);
  Offset get tailTip =>
      Offset(jointX[kKoiJointCount - 1], jointY[kKoiJointCount - 1]);

  /// Minimum biological turning radius prevents pivoting on the spot or folding.
  double get minTurnRadius => bodyLength * minTurnRadiusFactor;

  /// Bottom turning sanctuary margin scaled to body + caudal veil reach so
  /// even long-tailed butterfly koi and fan-tailed Ryukin curve cleanly upward
  /// before nearing the bottom navigation dock boundary.
  double bottomFieldMargin({required bool compact}) {
    final reach = bodyLength * (0.72 + tailReachFactor * 0.48);
    return compact ? math.max(58.0, reach * 0.78) : math.max(118.0, reach);
  }

  void applyScale(double scale) {
    final s = scale.clamp(0.55, 1.0);
    bodyLength = nominalLength * s;
    baseSpeed = nominalSpeed * math.sqrt(s);
    segLength = bodyLength / (kKoiJointCount - 1);
    for (var i = 0; i < kKoiJointCount; i++) {
      final frac = i / (kKoiJointCount - 1);
      jointHalfW[i] = bodyLength * _profileHalfWidthRatio(variety, frac);
    }
  }

  void _resetTrail() {
    _trailHeadIdx = 0;
    _trailCount = 0;
  }

  void _pushTrail(double x, double y) {
    if (_trailCount == 0) {
      _trailHeadIdx = 0;
      _trailX[0] = x;
      _trailY[0] = y;
      _trailCount = 1;
      return;
    }
    _trailHeadIdx = (_trailHeadIdx + 1) % kKoiTrailCapacity;
    _trailX[_trailHeadIdx] = x;
    _trailY[_trailHeadIdx] = y;
    if (_trailCount < kKoiTrailCapacity) {
      _trailCount++;
    }
  }

  int _trailSlot(int backOffset) {
    var idx = _trailHeadIdx - backOffset;
    if (idx < 0) idx += kKoiTrailCapacity;
    return idx;
  }

  /// Variety-specific top-down half-width ratio along `s in [0, 1]`.
  static double _profileHalfWidthRatio(KoiVariety variety, double s) {
    switch (variety) {
      case KoiVariety.classicKoi:
        // Streamlined athletic koi: shoulder 0.092 -> slender peduncle 0.015.
        if (s <= 0.08) {
          final u = s / 0.08;
          return 0.018 + 0.050 * math.sin(u * math.pi * 0.5);
        }
        if (s <= 0.23) {
          final u = (s - 0.08) / 0.15;
          return 0.068 + 0.025 * math.sin(u * math.pi * 0.62);
        }
        if (s <= 0.78) {
          final u = (s - 0.23) / 0.55;
          final shoulder = 0.068 + 0.025 * math.sin(math.pi * 0.62);
          final eased = math.pow(1.0 - u, 1.48).toDouble();
          return 0.015 + (shoulder - 0.015) * eased;
        }
        final u = (s - 0.78) / 0.22;
        return 0.015 * (1.0 - u * 0.32);

      case KoiVariety.butterflyKoi:
        // Graceful slimmer veil-tail koi: shoulder 0.082 -> delicate waist 0.014.
        if (s <= 0.08) {
          final u = s / 0.08;
          return 0.016 + 0.044 * math.sin(u * math.pi * 0.5);
        }
        if (s <= 0.22) {
          final u = (s - 0.08) / 0.14;
          return 0.060 + 0.022 * math.sin(u * math.pi * 0.62);
        }
        if (s <= 0.79) {
          final u = (s - 0.22) / 0.57;
          final shoulder = 0.060 + 0.022 * math.sin(math.pi * 0.62);
          final eased = math.pow(1.0 - u, 1.55).toDouble();
          return 0.014 + (shoulder - 0.014) * eased;
        }
        final u = (s - 0.79) / 0.21;
        return 0.014 * (1.0 - u * 0.28);

      case KoiVariety.ryukinGoldfish:
        // Plump oval short-bodied Ryukin goldfish: wide belly 0.155 at s ~ 0.32
        // (31% total width!), abruptly tucking into compact peduncle 0.024.
        if (s <= 0.11) {
          final u = s / 0.11;
          return 0.028 + 0.072 * math.sin(u * math.pi * 0.5);
        }
        if (s <= 0.42) {
          final u = (s - 0.11) / 0.31;
          return 0.100 + 0.055 * math.sin(u * math.pi * 0.76);
        }
        if (s <= 0.80) {
          final u = (s - 0.42) / 0.38;
          final belly = 0.100 + 0.055 * math.sin(math.pi * 0.76);
          final eased = math.pow(1.0 - u, 1.32).toDouble();
          return 0.024 + (belly - 0.024) * eased;
        }
        final u = (s - 0.80) / 0.20;
        return 0.024 * (1.0 - u * 0.26);

      case KoiVariety.slenderMinnow:
        // Needle-slim willow-leaf minnow: shoulder only 0.064 (12.8% width!).
        if (s <= 0.10) {
          final u = s / 0.10;
          return 0.014 + 0.036 * math.sin(u * math.pi * 0.5);
        }
        if (s <= 0.28) {
          final u = (s - 0.10) / 0.18;
          return 0.050 + 0.014 * math.sin(u * math.pi * 0.65);
        }
        if (s <= 0.82) {
          final u = (s - 0.28) / 0.54;
          final shoulder = 0.050 + 0.014 * math.sin(math.pi * 0.65);
          final eased = math.pow(1.0 - u, 1.35).toDouble();
          return 0.013 + (shoulder - 0.013) * eased;
        }
        final u = (s - 0.82) / 0.18;
        return 0.013 * (1.0 - u * 0.25);
    }
  }
}

/// Pure-Dart procedural pond simulation featuring 4 distinct ink-pond varieties
/// with continuous `liveHead` arc-length trail resampling, non-accumulating
/// analytical Carangiform S-wave propulsion, output-only fixed-length /
/// max-bend projection, open pond-window margins on left/right/top, and a
/// strict rigid-translated sanctuary above the bottom dock.
class KoiSchoolSimulation {
  KoiSchoolSimulation({
    this.compactPreview = false,
    this.playEntrance = false,
    math.Random? random,
  }) : _rng = random ?? math.Random(),
       fish = _createSchool(),
       inkDrops = List<InkBloomDrop>.generate(
         _maxInkDrops,
         (_) => InkBloomDrop(),
         growable: false,
       );

  static const int _maxInkDrops = 3;
  static const double _maxDt = 0.05;
  static const double _trailStep = 3.2;
  static const double _tapTriggerRadius = 118.0;
  static const double _tapTriggerRadiusSq =
      _tapTriggerRadius * _tapTriggerRadius;
  static const double _startleCooldownSec = 1.2;
  static const double _bottomHardMargin = 2.0;

  /// Biological maximum inter-vertebra bend angles (all strictly < 24 deg).
  static const List<double> _maxBendRad = <double>[
    0.0, // joint 0 (snout)
    0.14, // 1: skull -> neck (~8.0 deg)
    0.20, // 2: anterior shoulder (~11.5 deg)
    0.22, // 3: shoulder (~12.6 deg)
    0.24, // 4: upper trunk (~13.8 deg)
    0.27, // 5: mid trunk (~15.5 deg)
    0.29, // 6: mid trunk (~16.6 deg)
    0.31, // 7: lower trunk (~17.8 deg)
    0.33, // 8: rear taper (~18.9 deg)
    0.35, // 9: rear taper (~20.1 deg)
    0.37, // 10: peduncle (~21.2 deg)
    0.38, // 11: peduncle (~21.8 deg)
    0.39, // 12: tail base (~22.3 deg)
    0.40, // 13: caudal root (~22.9 deg, strictly < 24 deg)
  ];

  final math.Random _rng;
  final bool compactPreview;
  final bool playEntrance;
  final List<KoiFish> fish;
  final List<InkBloomDrop> inkDrops;

  Size _viewport = Size.zero;
  double _topSafe = 0.0;
  double _elapsed = 0.0;
  double _appliedScale = 1.0;
  bool _seeded = false;
  bool _introActive = false;
  double _introElapsed = 0.0;
  double _inkEndTime = 0.0;
  int _activeInkDropCount = 0;

  Size get viewport => _viewport;
  double get elapsed => _elapsed;
  bool get isSeeded => _seeded;
  bool get isIntroActive => _introActive;
  double get introElapsed => _introElapsed;
  int get activeInkDropCount => _activeInkDropCount;
  bool get hasActiveInkDrops =>
      _introActive &&
      _activeInkDropCount > 0 &&
      _inkEndTime > 0.0 &&
      _introElapsed < _inkEndTime;

  static List<KoiFish> _createSchool() => <KoiFish>[
    // 0: Leader classic sumi-marked koi (stately wide-arc cruiser).
    KoiFish(
      id: 0,
      variety: KoiVariety.classicKoi,
      nominalLength: 160.0,
      nominalSpeed: 32.0,
      inkWeight: 1.00,
      phaseRate: 3.5,
      wanderFreqA: 0.24,
      wanderFreqB: 0.55,
      wanderPhaseA: 0.5,
      wanderPhaseB: 1.9,
      minTurnRadiusFactor: 0.46,
      waveHeadAmp: 0.004,
      waveTailAmp: 0.056,
      headYawAmp: 0.024,
      strokeSurgeAmp: 0.13,
      tailReachFactor: 0.28,
    ),
    // 1: Pale porcelain butterfly koi (slowest serene silk-veil drifter).
    KoiFish(
      id: 1,
      variety: KoiVariety.butterflyKoi,
      nominalLength: 128.0,
      nominalSpeed: 28.5,
      inkWeight: 0.96,
      phaseRate: 3.0,
      wanderFreqA: 0.21,
      wanderFreqB: 0.49,
      wanderPhaseA: 2.4,
      wanderPhaseB: 4.1,
      minTurnRadiusFactor: 0.48,
      waveHeadAmp: 0.004,
      waveTailAmp: 0.064,
      headYawAmp: 0.020,
      strokeSurgeAmp: 0.11,
      tailReachFactor: 0.42,
    ),
    // 2: Plump ink-crown Ryukin goldfish (short-bodied playful sway & fan skirt).
    KoiFish(
      id: 2,
      variety: KoiVariety.ryukinGoldfish,
      nominalLength: 94.0,
      nominalSpeed: 31.5,
      inkWeight: 0.98,
      phaseRate: 4.5,
      wanderFreqA: 0.36,
      wanderFreqB: 0.79,
      wanderPhaseA: 4.3,
      wanderPhaseB: 0.8,
      minTurnRadiusFactor: 0.42,
      waveHeadAmp: 0.013,
      waveTailAmp: 0.062,
      headYawAmp: 0.062,
      strokeSurgeAmp: 0.16,
      tailReachFactor: 0.40,
    ),
    // 3: Slender ink-back willow minnow (agile nimble companion darting smoothly).
    KoiFish(
      id: 3,
      variety: KoiVariety.slenderMinnow,
      nominalLength: 86.0,
      nominalSpeed: 44.0,
      inkWeight: 0.94,
      phaseRate: 5.4,
      wanderFreqA: 0.48,
      wanderFreqB: 1.03,
      wanderPhaseA: 1.4,
      wanderPhaseB: 3.3,
      minTurnRadiusFactor: 0.40,
      waveHeadAmp: 0.003,
      waveTailAmp: 0.052,
      headYawAmp: 0.022,
      strokeSurgeAmp: 0.15,
      tailReachFactor: 0.23,
    ),
  ];

  bool get _isCompact =>
      compactPreview || (_viewport.height > 0 && _viewport.height < 260.0);

  double _computeScale(Size viewport) {
    final minDim = math.min(viewport.width, viewport.height);
    if (compactPreview || minDim < 260.0) {
      return (minDim / 270.0).clamp(0.58, 0.78);
    }
    return 1.0;
  }

  /// Configures viewport dimensions and seeds an aesthetically balanced initial
  /// pose on first layout or major viewport resize (also used under
  /// `disableAnimations`).
  void configure(
    Size viewport, {
    double topSafe = 0.0,
    bool? allowEntrance,
  }) {
    if (viewport.width < 8 || viewport.height < 8) return;
    final previous = _viewport;
    _viewport = viewport;
    _topSafe = topSafe.clamp(0.0, viewport.height * 0.35);

    final nextScale = _computeScale(viewport);
    final majorResize =
        !_seeded ||
        (nextScale - _appliedScale).abs() > 0.06 ||
        (previous.width > 0 &&
            ((viewport.width - previous.width).abs() > previous.width * 0.28 ||
                (viewport.height - previous.height).abs() >
                    previous.height * 0.28));

    if (majorResize) {
      final initialSeed = !_seeded;
      final useEntrance = allowEntrance ?? playEntrance;
      _appliedScale = nextScale;
      for (final koi in fish) {
        koi.applyScale(nextScale);
      }
      if (initialSeed && useEntrance) {
        seedEntrancePose(viewport, topSafe: _topSafe);
      } else {
        seedBalancedPose(viewport, topSafe: _topSafe);
      }
      return;
    }

    if ((previous.width - viewport.width).abs() > 0.5 ||
        (previous.height - viewport.height).abs() > 0.5) {
      for (final koi in fish) {
        _rebuildSpineAndFins(koi);
        _enforceBottomRigidShift(koi);
      }
    }
  }

  /// Places the 4 distinct varieties into a balanced composition and pre-fills
  /// `>= 1.45 L` of smooth curved historical trail behind each head so frame 0
  /// and major resizes never bunch up the tail.
  void seedBalancedPose(Size viewport, {double topSafe = 0.0}) {
    if (viewport.width < 8 || viewport.height < 8) return;
    _viewport = viewport;
    _topSafe = topSafe.clamp(0.0, viewport.height * 0.35);
    _seeded = true;
    _introActive = false;
    _introElapsed = 0.0;
    _inkEndTime = 0.0;
    _activeInkDropCount = 0;

    final scale = _computeScale(viewport);
    _appliedScale = scale;
    for (final koi in fish) {
      koi.applyScale(scale);
    }

    final w = viewport.width;
    final h = viewport.height;
    final compact = _isCompact;
    final usableTop = compact
        ? h * 0.20
        : math.min(_topSafe + 84.0, h * 0.28);
    final usableBottom = compact
        ? h * 0.70
        : math.max(usableTop + 60.0, h - math.min(144.0, h * 0.30));
    final spanH = math.max(24.0, usableBottom - usableTop);

    final anchors =
        <({double x, double y, double heading, double curveRate, double phase})>[
          (
            x: w * 0.62,
            y: usableTop + spanH * 0.34,
            heading: -0.60,
            curveRate: 0.0046,
            phase: 0.6,
          ),
          (
            x: w * 0.28,
            y: usableTop + spanH * 0.56,
            heading: -0.26,
            curveRate: -0.0052,
            phase: 2.2,
          ),
          (
            x: w * 0.72,
            y: usableTop + spanH * 0.66,
            heading: -2.40,
            curveRate: 0.0056,
            phase: 3.9,
          ),
          (
            x: w * 0.38,
            y: usableTop + spanH * 0.22,
            heading: 0.38,
            curveRate: -0.0064,
            phase: 5.1,
          ),
        ];

    for (var i = 0; i < fish.length; i++) {
      final koi = fish[i];
      final a = anchors[i];
      koi.headX = a.x.clamp(20.0, math.max(20.0, w - 20.0));
      koi.headY = a.y.clamp(usableTop, math.max(usableTop, usableBottom));
      koi.heading = _wrapAngle(a.heading);
      koi.angularVelocity = 0.0;
      koi.turnCurvature = 0.0;
      koi.swimPhase = a.phase;
      koi.startleBoost = 0.0;
      koi.startleCooldown = 0.0;
      koi.entryDelay = 0.0;
      koi.entryGuideRemaining = 0.0;
      koi.entryWaiting = false;

      _prefillTrailBehindHead(koi, a.curveRate);
      _rebuildSpineAndFins(koi);
      _enforceBottomRigidShift(koi);
    }
  }

  /// Replays the startup ink-wash opening drop bloom and staggered off-screen
  /// fish entrance (e.g., when toggling the feature ON in Settings preview).
  void triggerEntrance() {
    if (_viewport.width < 8 || _viewport.height < 8) return;
    seedEntrancePose(_viewport, topSafe: _topSafe);
  }

  /// Immediately exits any intro animation and places all 4 fish in their calm
  /// mid-pond static pose (used under `disableAnimations` or disabled preview).
  void snapToBalancedPose() {
    if (_viewport.width < 8 || _viewport.height < 8) return;
    seedBalancedPose(_viewport, topSafe: _topSafe);
  }

  /// Initializes a fresh, aesthetically constrained random cold-start intro:
  /// - 1..3 organic rice-paper sumi ink drops placed with minimum spacing so
  ///   they never clump into a blob, each with random size, lobe shape & delay.
  /// - Shuffled relay entrance order across all 4 fish, dispersed across
  ///   left / right / top edges (same-edge pairs strictly separated into upper
  ///   and lower bands; bottom navigation dock edge strictly forbidden), with
  ///   fresh random wander phases so no two launches ever repeat.
  void seedEntrancePose(Size viewport, {double topSafe = 0.0}) {
    if (viewport.width < 8 || viewport.height < 8) return;
    _viewport = viewport;
    _topSafe = topSafe.clamp(0.0, viewport.height * 0.35);
    _seeded = true;
    _introActive = true;
    _introElapsed = 0.0;

    final scale = _computeScale(viewport);
    _appliedScale = scale;
    for (final koi in fish) {
      koi.applyScale(scale);
    }

    final w = viewport.width;
    final h = viewport.height;
    final compact = _isCompact;
    final usableTop = compact
        ? h * 0.16
        : math.min(_topSafe + 76.0, h * 0.26);
    final usableBottom = compact
        ? h * 0.72
        : math.max(usableTop + 60.0, h - math.min(148.0, h * 0.32));
    final spanH = math.max(24.0, usableBottom - usableTop);
    final minDim = math.min(w, h);

    // 1. Randomize 1..3 organic sumi ink drops with Poisson-style spacing.
    final countRoll = _rng.nextDouble();
    final dropCount = countRoll < 0.24 ? 1 : (countRoll < 0.74 ? 2 : 3);
    _activeInkDropCount = dropCount;

    final minDropX = w * 0.17;
    final maxDropX = w * 0.83;
    final minDropY = usableTop + spanH * 0.08;
    final maxDropY = math.max(minDropY + 4.0, usableBottom - spanH * 0.08);
    final minDropSep = minDim * (dropCount == 3 ? 0.27 : 0.34);
    final minDropSepSq = minDropSep * minDropSep;

    var cumulativeDelay = 0.0;
    var maxEndTime = 0.0;
    for (var i = 0; i < dropCount; i++) {
      final drop = inkDrops[i];
      var bestX = _randRange(minDropX, maxDropX);
      var bestY = _randRange(minDropY, maxDropY);
      var bestMinDistSq = -1.0;

      for (var attempt = 0; attempt < 18; attempt++) {
        final cx = _randRange(minDropX, maxDropX);
        final cy = _randRange(minDropY, maxDropY);
        var nearestSq = double.infinity;
        for (var prev = 0; prev < i; prev++) {
          final dSq = _distSq(cx, cy, inkDrops[prev].cx, inkDrops[prev].cy);
          if (dSq < nearestSq) nearestSq = dSq;
        }
        if (i == 0 || nearestSq >= minDropSepSq) {
          bestX = cx;
          bestY = cy;
          break;
        }
        if (nearestSq > bestMinDistSq) {
          bestMinDistSq = nearestSq;
          bestX = cx;
          bestY = cy;
        }
      }

      if (i > 0) {
        cumulativeDelay += _randRange(
          compact ? 0.14 : 0.18,
          compact ? 0.28 : 0.34,
        );
      }

      final radiusFactor = dropCount == 1
          ? _randRange(compact ? 0.50 : 0.46, compact ? 0.60 : 0.56)
          : (i == 0
                ? _randRange(compact ? 0.44 : 0.38, compact ? 0.55 : 0.49)
                : _randRange(compact ? 0.30 : 0.26, compact ? 0.44 : 0.39));

      drop.cx = bestX;
      drop.cy = bestY;
      drop.maxRadius = minDim * radiusFactor;
      drop.delay = cumulativeDelay;
      drop.duration = _randRange(compact ? 1.05 : 1.22, compact ? 1.35 : 1.56);
      drop.phaseA = _randRange(0.0, math.pi * 2);
      drop.phaseB = _randRange(0.0, math.pi * 2);
      drop.strength = i == 0
          ? _randRange(0.94, 1.04)
          : _randRange(0.74, 0.92);

      final endT = drop.delay + drop.duration;
      if (endT > maxEndTime) maxEndTime = endT;
    }
    _inkEndTime = maxEndTime;

    // 2. Shuffle entrance order across all 4 varieties & disperse across
    //    left (0), right (1), and top (2) edges (bottom dock strictly excluded).
    final order = <int>[0, 1, 2, 3];
    _shuffleInts(order);

    // Guarantee all 3 edges are represented; 4th slot prefers left/right on
    // portrait phones (or any of the 3 on wide preview cards).
    final extraEdge = w > h * 1.15 ? _rng.nextInt(3) : _rng.nextInt(2);
    final edgePool = <int>[0, 1, 2, extraEdge];
    _shuffleInts(edgePool);

    // Track per-edge slot usage so two fish sharing an edge split cleanly into
    // upper vs lower (or left vs right) bands without colliding.
    final edgeTotal = <int>[0, 0, 0];
    for (final e in edgePool) {
      edgeTotal[e]++;
    }
    final edgeBandStart = <int>[
      _rng.nextInt(2),
      _rng.nextInt(2),
      _rng.nextInt(2),
    ];
    final edgeSeen = <int>[0, 0, 0];

    final off = compact ? 10.0 : 16.0;
    for (var rank = 0; rank < fish.length; rank++) {
      final fishIdx = order[rank];
      final koi = fish[fishIdx];
      final edge = edgePool[rank];
      final slot = edgeSeen[edge]++;
      final band = (edgeBandStart[edge] + slot) & 1;
      final split = edgeTotal[edge] > 1;

      final double startX;
      final double startY;
      final double targetX;
      final double targetY;
      double heading;

      if (edge == 0) {
        // Left edge -> gliding smoothly rightward into the pond.
        final fracY = split
            ? (band == 0 ? _randRange(0.10, 0.38) : _randRange(0.56, 0.84))
            : _randRange(0.14, 0.78);
        startX = -off;
        startY = usableTop + spanH * fracY;
        targetX = w * _randRange(0.38, 0.72);
        targetY = usableTop + spanH * _randRange(0.20, 0.74);
        heading =
            (math.atan2(targetY - startY, targetX - startX) +
                    _randRange(-0.16, 0.16))
                .clamp(-0.78, 0.78);
      } else if (edge == 1) {
        // Right edge -> gliding smoothly leftward into the pond.
        final fracY = split
            ? (band == 0 ? _randRange(0.10, 0.38) : _randRange(0.56, 0.84))
            : _randRange(0.14, 0.78);
        startX = w + off;
        startY = usableTop + spanH * fracY;
        targetX = w * _randRange(0.28, 0.62);
        targetY = usableTop + spanH * _randRange(0.20, 0.74);
        final raw =
            math.atan2(targetY - startY, targetX - startX) +
            _randRange(-0.16, 0.16);
        final dev = _wrapAngle(raw - math.pi).clamp(-0.78, 0.78);
        heading = _wrapAngle(math.pi + dev);
      } else {
        // Top edge -> descending gracefully from above status bar into pond.
        final fracX = split
            ? (band == 0 ? _randRange(0.18, 0.42) : _randRange(0.58, 0.82))
            : _randRange(0.20, 0.80);
        startX = w * fracX;
        startY = -off;
        targetX = w * _randRange(0.24, 0.76);
        targetY = usableTop + spanH * _randRange(0.32, 0.62);
        final raw =
            math.atan2(targetY - startY, targetX - startX) +
            _randRange(-0.14, 0.14);
        final dev = _wrapAngle(raw - math.pi * 0.5).clamp(-0.72, 0.72);
        heading = _wrapAngle(math.pi * 0.5 + dev);
      }

      final baseDelay = compact
          ? (0.14 + rank * 0.22 + _randRange(0.0, 0.08))
          : (0.20 + rank * 0.28 + _randRange(0.0, 0.12));

      koi.headX = startX;
      koi.headY = math.min(startY, math.max(usableTop, usableBottom));
      koi.heading = _wrapAngle(heading);
      koi.angularVelocity = 0.0;
      koi.turnCurvature = 0.0;
      koi.swimPhase = _randRange(0.0, math.pi * 2);
      koi.wanderPhaseA = _randRange(0.0, math.pi * 2);
      koi.wanderPhaseB = _randRange(0.0, math.pi * 2);
      koi.startleBoost = 0.0;
      koi.startleCooldown = 0.0;
      koi.entryDelay = baseDelay;
      koi.entryGuideRemaining = compact ? 1.55 : 2.25;
      koi.entryTargetX = targetX;
      koi.entryTargetY = targetY;
      koi.entryWaiting = baseDelay > 0.0;

      final curveSign = _rng.nextBool() ? 1.0 : -1.0;
      final curveRate = curveSign * _randRange(0.0032, 0.0062);
      _prefillTrailBehindHead(koi, curveRate);
      _rebuildSpineAndFins(koi);
      _enforceBottomRigidShift(koi);
    }
  }

  double _randRange(double min, double max) =>
      min + _rng.nextDouble() * (max - min);

  void _shuffleInts(List<int> list) {
    for (var i = list.length - 1; i > 0; i--) {
      final j = _rng.nextInt(i + 1);
      final tmp = list[i];
      list[i] = list[j];
      list[j] = tmp;
    }
  }

  /// Gently startles any fish within 118dp of [point], respecting per-fish 1.2s
  /// cooldown. Fish inside the bottom turning sanctuary never receive a downward
  /// escape component.
  int notifyTap(Offset point) {
    if (!_seeded) return 0;
    final h = _viewport.height;
    final compact = _isCompact;
    var reacted = 0;

    for (final koi in fish) {
      if (koi.entryWaiting || koi.startleCooldown > 0.001) continue;
      final dHead = _distSq(point.dx, point.dy, koi.jointX[0], koi.jointY[0]);
      final dMid = _distSq(point.dx, point.dy, koi.jointX[5], koi.jointY[5]);
      final dRear = _distSq(point.dx, point.dy, koi.jointX[9], koi.jointY[9]);
      final minSq = math.min(dHead, math.min(dMid, dRear));
      if (minSq > _tapTriggerRadiusSq) continue;

      final cx = koi.jointX[3];
      final cy = koi.jointY[3];
      var awayAngle = math.atan2(cy - point.dy, cx - point.dx);

      final bMargin = koi.bottomFieldMargin(compact: compact);
      if (koi.headY > h - bMargin || cy > h - bMargin) {
        if (math.sin(awayAngle) > -0.30) {
          awayAngle = math.cos(awayAngle) >= 0
              ? -math.pi * 0.30
              : -math.pi * 0.70;
        }
      }

      koi.startleBoost = 1.0;
      koi.startleCooldown = _startleCooldownSec;
      koi.startleTargetHeading = _wrapAngle(awayAngle);
      reacted++;
    }
    return reacted;
  }

  /// Advances the school simulation by [dtSeconds] (clamped to <= 0.05s) with
  /// native 60-120Hz smooth continuous progression.
  void step(double dtSeconds) {
    if (!_seeded || _viewport.width < 8 || _viewport.height < 8) return;
    final dt = dtSeconds.isFinite ? dtSeconds.clamp(0.0, _maxDt) : 0.0;
    if (dt <= 0.0) return;
    _elapsed += dt;
    if (_introActive) {
      _introElapsed += dt;
    }

    final w = _viewport.width;
    final h = _viewport.height;
    final compact = _isCompact;
    final leader = fish.first;
    var anyEntryPending = false;

    // Gentle school centroid for loose organic grouping.
    var avgX = 0.0;
    var avgY = 0.0;
    var sumCos = 0.0;
    var sumSin = 0.0;
    for (final koi in fish) {
      avgX += koi.headX;
      avgY += koi.headY;
      sumCos += math.cos(koi.heading);
      sumSin += math.sin(koi.heading);
    }
    avgX /= fish.length;
    avgY /= fish.length;
    final schoolHeading = math.atan2(sumSin, sumCos);

    for (var i = 0; i < fish.length; i++) {
      final koi = fish[i];
      if (koi.entryWaiting) {
        if (_introElapsed < koi.entryDelay) {
          anyEntryPending = true;
          continue;
        }
        koi.entryWaiting = false;
      }
      if (koi.entryGuideRemaining > 0.0) {
        koi.entryGuideRemaining = math.max(0.0, koi.entryGuideRemaining - dt);
        if (koi.entryGuideRemaining > 0.0) {
          anyEntryPending = true;
        }
      }
      if (koi.startleCooldown > 0.0) {
        koi.startleCooldown = math.max(0.0, koi.startleCooldown - dt);
      }
      if (koi.startleBoost > 0.001) {
        koi.startleBoost *= math.exp(-dt * 2.2);
        if (koi.startleBoost < 0.004) koi.startleBoost = 0.0;
      }

      // Variety-specific tail-stroke burst-and-glide cadence.
      final phaseSpeed = koi.phaseRate * (1.0 + 0.48 * koi.startleBoost);
      koi.swimPhase += phaseSpeed * dt;
      final strokeSurge =
          1.0 + koi.strokeSurgeAmp * math.sin(koi.swimPhase * 2.0 - 0.55);
      final speed =
          koi.baseSpeed * strokeSurge * (1.0 + 0.55 * koi.startleBoost);

      // Biological minimum turning radius cap prevents folding into a lump.
      final maxOmega = speed / koi.minTurnRadius;

      // 1. Variety-tuned organic wander torque.
      final wanderScale = switch (koi.variety) {
        KoiVariety.classicKoi => 0.38,
        KoiVariety.butterflyKoi => 0.34,
        KoiVariety.ryukinGoldfish => 0.50,
        KoiVariety.slenderMinnow => 0.56,
      };
      var desiredTurn =
          (math.sin(_elapsed * koi.wanderFreqA + koi.wanderPhaseA) * 0.65 +
              math.sin(_elapsed * koi.wanderFreqB + koi.wanderPhaseB) * 0.35) *
          wanderScale;

      // 2. Loose alignment + personal-space separation + minnow curiosity.
      final alignDiff = _wrapAngle(schoolHeading - koi.heading);
      desiredTurn += alignDiff * 0.13;

      final toCenterX = avgX - koi.headX;
      final toCenterY = avgY - koi.headY;
      final cohesionThresh = compact ? 150.0 : 280.0;
      if (toCenterX * toCenterX + toCenterY * toCenterY >
          cohesionThresh * cohesionThresh) {
        final toCenterAngle = math.atan2(toCenterY, toCenterX);
        desiredTurn += _wrapAngle(toCenterAngle - koi.heading) * 0.18;
      }

      // The slender minnow occasionally drifts back toward the stately leader
      // from a respectful distance, adding natural pond companionship.
      if (koi.variety == KoiVariety.slenderMinnow && !compact) {
        final lx = leader.headX - koi.headX;
        final ly = leader.headY - koi.headY;
        final lDistSq = lx * lx + ly * ly;
        if (lDistSq > 190.0 * 190.0 && lDistSq < 460.0 * 460.0) {
          final towardLeader = math.atan2(ly, lx);
          desiredTurn += _wrapAngle(towardLeader - koi.heading) * 0.16;
        }
      }

      for (var j = 0; j < fish.length; j++) {
        if (i == j) continue;
        final other = fish[j];
        final dx = koi.headX - other.headX;
        final dy = koi.headY - other.headY;
        final sepDist = (koi.bodyLength + other.bodyLength) * 0.60;
        final dSq = dx * dx + dy * dy;
        if (dSq > 0.01 && dSq < sepDist * sepDist) {
          final d = math.sqrt(dSq);
          final push = 1.0 - d / sepDist;
          final awayAngle = math.atan2(dy, dx);
          desiredTurn += _wrapAngle(awayAngle - koi.heading) * push * 1.15;
        }
      }

      // 3. Startle glide steering (still bounded by biological maxOmega).
      if (koi.startleBoost > 0.04) {
        final diff = _wrapAngle(koi.startleTargetHeading - koi.heading);
        desiredTurn += diff * koi.startleBoost * 2.4;
      }

      // 4. Inward guidance during staggered entrance (smoothly pulls fish into
      //    the heart of the pond before handing off to open pond wandering),
      //    plus open pond-window return steering and bottom sanctuary guard.
      if (koi.entryGuideRemaining > 0.0) {
        final gx = koi.entryTargetX - koi.headX;
        final gy = koi.entryTargetY - koi.headY;
        final gDistSq = gx * gx + gy * gy;
        if (gDistSq > 40.0 * 40.0) {
          final targetAngle = math.atan2(gy, gx);
          final guideWeight = (koi.entryGuideRemaining / 1.8).clamp(0.0, 1.0);
          desiredTurn +=
              _wrapAngle(targetAngle - koi.heading) * guideWeight * maxOmega * 1.15;
        } else {
          koi.entryGuideRemaining = 0.0;
        }
      }

      desiredTurn += _boundarySteeringTorque(
        koi,
        w,
        h,
        maxOmega: maxOmega,
        compact: compact,
      );

      // Damped angular integration strictly capped to +/- maxOmega.
      final clampedTarget = desiredTurn.clamp(-maxOmega, maxOmega);
      final response = (dt * 6.5).clamp(0.0, 1.0);
      koi.angularVelocity += (clampedTarget - koi.angularVelocity) * response;
      koi.angularVelocity = koi.angularVelocity.clamp(-maxOmega, maxOmega);

      final instCurv = maxOmega > 1e-4 ? (koi.angularVelocity / maxOmega) : 0.0;
      koi.turnCurvature +=
          (instCurv - koi.turnCurvature) * (dt * 5.0).clamp(0.0, 1.0);

      koi.heading = _wrapAngle(koi.heading + koi.angularVelocity * dt);

      // Advance continuous liveHead along heading (variety-specific head yaw).
      final headYaw = math.sin(koi.swimPhase) * koi.headYawAmp;
      final moveAngle = koi.heading + headYaw;
      koi.headX += math.cos(moveAngle) * speed * dt;
      koi.headY += math.sin(moveAngle) * speed * dt;

      // Generous outer safety clamp for pond-window left/right/top edges.
      final outerPadX = compact
          ? math.max(24.0, koi.bodyLength * 0.24)
          : koi.bodyLength * 0.85;
      final outerPadTop = compact
          ? math.max(20.0, koi.bodyLength * 0.20)
          : koi.bodyLength * 0.72;
      if (koi.headX < -outerPadX) {
        koi.headX = -outerPadX;
      } else if (koi.headX > w + outerPadX) {
        koi.headX = w + outerPadX;
      }
      if (koi.headY < -outerPadTop) {
        koi.headY = -outerPadTop;
      }

      _recordTrailTowardHead(koi);
      _rebuildSpineAndFins(koi);
      _enforceBottomRigidShift(koi);
    }

    if (_introActive && !anyEntryPending && _introElapsed >= _inkEndTime) {
      _introActive = false;
    }
  }

  /// Pre-fills `>= 1.45 L` of smooth curved historical trail behind `koi.head`.
  void _prefillTrailBehindHead(KoiFish koi, double curveRate) {
    koi._resetTrail();
    final neededLen = math.max(koi.bodyLength * 1.45, _trailStep * 18.0);
    final count = (neededLen / _trailStep)
        .ceil()
        .clamp(16, kKoiTrailCapacity - 2);
    final maxCurv = 0.65 / koi.minTurnRadius;
    final k = curveRate.clamp(-maxCurv, maxCurv);

    final tempX = Float32List(count);
    final tempY = Float32List(count);
    var x = koi.headX;
    var y = koi.headY;
    var dir = koi.heading;
    for (var i = 0; i < count; i++) {
      dir = _wrapAngle(dir - k * _trailStep);
      x -= math.cos(dir) * _trailStep;
      y -= math.sin(dir) * _trailStep;
      tempX[i] = x;
      tempY[i] = y;
    }
    for (var i = count - 1; i >= 0; i--) {
      koi._pushTrail(tempX[i], tempY[i]);
    }
  }

  void _recordTrailTowardHead(KoiFish koi) {
    if (koi._trailCount == 0) {
      koi._pushTrail(koi.headX, koi.headY);
      return;
    }
    var guard = 0;
    while (guard++ < 12) {
      final slot = koi._trailSlot(0);
      final lx = koi._trailX[slot];
      final ly = koi._trailY[slot];
      final dx = koi.headX - lx;
      final dy = koi.headY - ly;
      final distSq = dx * dx + dy * dy;
      if (distSq < _trailStep * _trailStep) break;
      final inv = _trailStep / math.sqrt(distSq);
      koi._pushTrail(lx + dx * inv, ly + dy * inv);
    }
  }

  double _boundarySteeringTorque(
    KoiFish koi,
    double w,
    double h, {
    required double maxOmega,
    required bool compact,
  }) {
    final x = koi.headX;
    final y = koi.headY;
    final vy = math.sin(koi.heading);
    final vx = math.cos(koi.heading);

    // 1. High-priority anti-skimming bottom sanctuary above PrismLiquidDock.
    final bottomMargin = koi.bottomFieldMargin(compact: compact);
    final distBottom = h - y;
    if (distBottom < bottomMargin) {
      final urgentZone = koi.minTurnRadius + (compact ? 18.0 : 36.0);
      final escapeAngle = vx >= 0 ? -math.pi * 0.28 : -math.pi * 0.72;
      final diff = _wrapAngle(escapeAngle - koi.heading);

      if (vy > 0.0 && distBottom < urgentZone) {
        final dirSign = diff.abs() > 1e-3 ? diff.sign : (vx >= 0 ? -1.0 : 1.0);
        return dirSign * maxOmega * 1.45;
      }

      final u = ((bottomMargin - distBottom) / math.max(1.0, bottomMargin))
          .clamp(0.0, 1.0);
      final downwardBoost = vy > 0.0 ? (1.0 + vy * 2.2) : 0.72;
      return diff * (0.45 + 3.2 * u * u) * downwardBoost * maxOmega;
    }

    // 2. Open pond-window return steering for left / right / top edges.
    final sideOverflow = compact ? -w * 0.14 : koi.bodyLength * 0.52;
    final topOverflow = compact ? -h * 0.16 : koi.bodyLength * 0.36;
    final sideSpan = compact ? math.max(28.0, w * 0.22) : koi.bodyLength * 0.68;
    final topSpan = compact
        ? math.max(24.0, h * 0.22)
        : math.max(64.0, _topSafe + koi.bodyLength * 0.55);

    var pushX = 0.0;
    var pushY = 0.0;

    final leftTrigger = -sideOverflow + sideSpan;
    if (x < leftTrigger) {
      final u = ((leftTrigger - x) / math.max(1.0, sideSpan)).clamp(0.0, 1.4);
      pushX += u * u * 1.35;
    }
    final rightTrigger = w + sideOverflow - sideSpan;
    if (x > rightTrigger) {
      final u = ((x - rightTrigger) / math.max(1.0, sideSpan)).clamp(0.0, 1.4);
      pushX -= u * u * 1.35;
    }
    final topTrigger = -topOverflow + topSpan;
    if (y < topTrigger) {
      final u = ((topTrigger - y) / math.max(1.0, topSpan)).clamp(0.0, 1.4);
      pushY += u * u * 1.25;
    }

    final magSq = pushX * pushX + pushY * pushY;
    if (magSq < 1e-6) return 0.0;
    final escapeAngle = math.atan2(pushY, pushX);
    final diff = _wrapAngle(escapeAngle - koi.heading);
    final strength = math.sqrt(magSq).clamp(0.0, 2.2);
    return diff * strength * maxOmega * 0.95;
  }

  /// Reconstructs the 14 rendered spine joints from continuous `liveHead` +
  /// historical trail, applies non-accumulating analytical Carangiform S-wave,
  /// then projects ONLY the output joints to exact `segLength` and `< 24 deg`
  /// maximum inter-segment bend. Finally updates tangents, normals, and fins.
  void _rebuildSpineAndFins(KoiFish koi) {
    final baseX = koi._baseX;
    final baseY = koi._baseY;
    final rawX = koi._rawX;
    final rawY = koi._rawY;

    // 1. Continuous arc-length resampling starting directly from liveHead.
    baseX[0] = koi.headX;
    baseY[0] = koi.headY;

    var curX = koi.headX;
    var curY = koi.headY;
    var nextBackIdx = 0;
    var accumDist = 0.0;
    var lastDirX = -math.cos(koi.heading);
    var lastDirY = -math.sin(koi.heading);

    for (var j = 1; j < kKoiJointCount; j++) {
      final targetDist = j * koi.segLength;
      var placed = false;

      while (nextBackIdx < koi._trailCount) {
        final slot = koi._trailSlot(nextBackIdx);
        final nx = koi._trailX[slot];
        final ny = koi._trailY[slot];
        final dx = nx - curX;
        final dy = ny - curY;
        final segD = math.sqrt(dx * dx + dy * dy);
        if (segD > 1e-5) {
          lastDirX = dx / segD;
          lastDirY = dy / segD;
        }
        if (accumDist + segD >= targetDist && segD > 1e-5) {
          final frac = ((targetDist - accumDist) / segD).clamp(0.0, 1.0);
          baseX[j] = curX + dx * frac;
          baseY[j] = curY + dy * frac;
          placed = true;
          break;
        }
        accumDist += segD;
        curX = nx;
        curY = ny;
        nextBackIdx++;
      }

      if (!placed) {
        final rem = targetDist - accumDist;
        baseX[j] = curX + lastDirX * rem;
        baseY[j] = curY + lastDirY * rem;
      }
    }

    // 2. Apply non-accumulating analytical Carangiform S-wave onto scratch
    //    arrays ONLY (historical _trailX/_trailY stays completely pure).
    rawX[0] = baseX[0];
    rawY[0] = baseY[0];
    final waveBoost = 1.0 + 0.36 * koi.startleBoost;
    final waveFreq = koi.variety == KoiVariety.ryukinGoldfish ? 4.85 : 5.45;
    for (var j = 1; j < kKoiJointCount; j++) {
      final prevIdx = j - 1;
      final nextIdx = j + 1 < kKoiJointCount ? j + 1 : j;
      var tx = baseX[prevIdx] - baseX[nextIdx];
      var ty = baseY[prevIdx] - baseY[nextIdx];
      final tLen = math.sqrt(tx * tx + ty * ty);
      if (tLen > 1e-5) {
        tx /= tLen;
        ty /= tLen;
      } else {
        tx = math.cos(koi.heading);
        ty = math.sin(koi.heading);
      }
      final nx = -ty;
      final ny = tx;

      final s = j / (kKoiJointCount - 1);
      final amp =
          koi.bodyLength *
          (koi.waveHeadAmp * s + koi.waveTailAmp * s * s) *
          waveBoost;
      final sway = math.sin(koi.swimPhase - s * waveFreq) * amp;
      rawX[j] = baseX[j] + nx * sway;
      rawY[j] = baseY[j] + ny * sway;
    }

    // 3. Output-only head -> tail exact-length & max-bend (< 24 deg) projection.
    final jx = koi.jointX;
    final jy = koi.jointY;
    jx[0] = rawX[0];
    jy[0] = rawY[0];

    var prevTailAngle = _wrapAngle(koi.heading + math.pi);
    final segLen = koi.segLength;
    for (var j = 1; j < kKoiJointCount; j++) {
      final dx = rawX[j] - jx[j - 1];
      final dy = rawY[j] - jy[j - 1];
      final rawAngle = (dx * dx + dy * dy) > 1e-6
          ? math.atan2(dy, dx)
          : prevTailAngle;
      final limit = _maxBendRad[j];
      final delta = _wrapAngle(rawAngle - prevTailAngle).clamp(-limit, limit);
      final segAngle = _wrapAngle(prevTailAngle + delta);
      jx[j] = jx[j - 1] + math.cos(segAngle) * segLen;
      jy[j] = jy[j - 1] + math.sin(segAngle) * segLen;
      prevTailAngle = segAngle;
    }

    // 4. Precompute smooth snout-ward tangents & left normals on output joints.
    for (var j = 0; j < kKoiJointCount; j++) {
      final a = j > 0 ? j - 1 : 0;
      final b = j + 1 < kKoiJointCount ? j + 1 : kKoiJointCount - 1;
      var tx = jx[a] - jx[b];
      var ty = jy[a] - jy[b];
      final len = math.sqrt(tx * tx + ty * ty);
      if (len > 1e-5) {
        tx /= len;
        ty /= len;
      } else {
        tx = math.cos(koi.heading);
        ty = math.sin(koi.heading);
      }
      koi.tangentX[j] = tx;
      koi.tangentY[j] = ty;
      koi.normalX[j] = -ty;
      koi.normalY[j] = tx;
    }

    // 5. Build variety-specific pectoral, pelvic, and caudal tail fins.
    _updateFins(koi);
  }

  void _updateFins(KoiFish koi) {
    final l = koi.bodyLength;

    // Pectoral anchor joint (Ryukin attaches slightly further back on plump belly).
    final pecJoint = koi.variety == KoiVariety.ryukinGoldfish ? 4 : 3;
    final pecForward = math.atan2(koi.tangentY[pecJoint], koi.tangentX[pecJoint]);
    final turnFlare = koi.turnCurvature * 0.14;
    final shOff = koi.jointHalfW[pecJoint] * 0.72;
    final shX = koi.jointX[pecJoint];
    final shY = koi.jointY[pecJoint];
    final shNx = koi.normalX[pecJoint];
    final shNy = koi.normalY[pecJoint];

    final pelvJoint = koi.variety == KoiVariety.ryukinGoldfish ? 8 : 7;
    final pelvForward = math.atan2(
      koi.tangentY[pelvJoint],
      koi.tangentX[pelvJoint],
    );
    final pelvOff = koi.jointHalfW[pelvJoint] * 0.65;
    final pX = koi.jointX[pelvJoint];
    final pY = koi.jointY[pelvJoint];
    final pNx = koi.normalX[pelvJoint];
    final pNy = koi.normalY[pelvJoint];

    final tailBackX =
        koi.jointX[kKoiJointCount - 1] - koi.jointX[kKoiJointCount - 3];
    final tailBackY =
        koi.jointY[kKoiJointCount - 1] - koi.jointY[kKoiJointCount - 3];
    final tailBackAngle = (tailBackX * tailBackX + tailBackY * tailBackY) > 1e-4
        ? math.atan2(tailBackY, tailBackX)
        : _wrapAngle(koi.heading + math.pi);
    final rootX = koi.jointX[kKoiJointCount - 2];
    final rootY = koi.jointY[kKoiJointCount - 2];

    switch (koi.variety) {
      case KoiVariety.classicKoi:
        final pecRow = math.sin(koi.swimPhase - 0.85) * 0.12;
        _setSweptFin(
          koi.fins[0],
          rootX: shX + shNx * shOff,
          rootY: shY + shNy * shOff,
          baseAngle: pecForward + 2.02 + pecRow - turnFlare,
          sweepCurve: 0.24,
          length: l * 0.235,
          baseHalfW: l * 0.022,
          midHalfW: l * 0.043,
          tipHalfW: l * 0.011,
          toneScale: 0.76,
          leadingSign: -1.0,
        );
        _setSweptFin(
          koi.fins[1],
          rootX: shX - shNx * shOff,
          rootY: shY - shNy * shOff,
          baseAngle: pecForward - 2.02 + pecRow - turnFlare,
          sweepCurve: -0.24,
          length: l * 0.235,
          baseHalfW: l * 0.022,
          midHalfW: l * 0.043,
          tipHalfW: l * 0.011,
          toneScale: 0.76,
          leadingSign: 1.0,
        );
        _setSweptFin(
          koi.fins[2],
          rootX: pX + pNx * pelvOff,
          rootY: pY + pNy * pelvOff,
          baseAngle: pelvForward + 2.18,
          sweepCurve: 0.18,
          length: l * 0.125,
          baseHalfW: l * 0.014,
          midHalfW: l * 0.024,
          tipHalfW: l * 0.007,
          toneScale: 0.64,
          leadingSign: -1.0,
        );
        _setSweptFin(
          koi.fins[3],
          rootX: pX - pNx * pelvOff,
          rootY: pY - pNy * pelvOff,
          baseAngle: pelvForward - 2.18,
          sweepCurve: -0.18,
          length: l * 0.125,
          baseHalfW: l * 0.014,
          midHalfW: l * 0.024,
          tipHalfW: l * 0.007,
          toneScale: 0.64,
          leadingSign: 1.0,
        );
        final tailAxis = _wrapAngle(
          tailBackAngle + math.sin(koi.swimPhase - 6.15) * 0.16,
        );
        _setSweptFin(
          koi.tailUpper,
          rootX: rootX,
          rootY: rootY,
          baseAngle: tailAxis + 0.56,
          sweepCurve: -0.18,
          length: l * 0.275,
          baseHalfW: l * 0.018,
          midHalfW: l * 0.032,
          tipHalfW: l * 0.009,
          toneScale: 0.80,
          leadingSign: 1.0,
        );
        _setSweptFin(
          koi.tailLower,
          rootX: rootX,
          rootY: rootY,
          baseAngle: tailAxis - 0.56,
          sweepCurve: 0.18,
          length: l * 0.275,
          baseHalfW: l * 0.018,
          midHalfW: l * 0.032,
          tipHalfW: l * 0.009,
          toneScale: 0.80,
          leadingSign: -1.0,
        );
        _setSweptFin(
          koi.tailWeb,
          rootX: rootX,
          rootY: rootY,
          baseAngle: tailAxis,
          sweepCurve: 0.0,
          length: l * 0.125,
          baseHalfW: l * 0.015,
          midHalfW: l * 0.032,
          tipHalfW: l * 0.012,
          toneScale: 0.52,
          leadingSign: 1.0,
        );

      case KoiVariety.butterflyKoi:
        // Long sweeping butterfly wing pectorals + flowing elongated veil ribbons.
        final pecRow = math.sin(koi.swimPhase - 0.95) * 0.16;
        _setSweptFin(
          koi.fins[0],
          rootX: shX + shNx * shOff,
          rootY: shY + shNy * shOff,
          baseAngle: pecForward + 1.88 + pecRow - turnFlare,
          sweepCurve: 0.36,
          length: l * 0.34,
          baseHalfW: l * 0.025,
          midHalfW: l * 0.056,
          tipHalfW: l * 0.013,
          toneScale: 0.68,
          leadingSign: -1.0,
        );
        _setSweptFin(
          koi.fins[1],
          rootX: shX - shNx * shOff,
          rootY: shY - shNy * shOff,
          baseAngle: pecForward - 1.88 + pecRow - turnFlare,
          sweepCurve: -0.36,
          length: l * 0.34,
          baseHalfW: l * 0.025,
          midHalfW: l * 0.056,
          tipHalfW: l * 0.013,
          toneScale: 0.68,
          leadingSign: 1.0,
        );
        _setSweptFin(
          koi.fins[2],
          rootX: pX + pNx * pelvOff,
          rootY: pY + pNy * pelvOff,
          baseAngle: pelvForward + 2.08,
          sweepCurve: 0.28,
          length: l * 0.19,
          baseHalfW: l * 0.016,
          midHalfW: l * 0.032,
          tipHalfW: l * 0.008,
          toneScale: 0.58,
          leadingSign: -1.0,
        );
        _setSweptFin(
          koi.fins[3],
          rootX: pX - pNx * pelvOff,
          rootY: pY - pNy * pelvOff,
          baseAngle: pelvForward - 2.08,
          sweepCurve: -0.28,
          length: l * 0.19,
          baseHalfW: l * 0.016,
          midHalfW: l * 0.032,
          tipHalfW: l * 0.008,
          toneScale: 0.58,
          leadingSign: 1.0,
        );
        final veilWhip = math.sin(koi.swimPhase - 6.35) * 0.26;
        final tailAxis = _wrapAngle(tailBackAngle + veilWhip);
        _setSweptFin(
          koi.tailUpper,
          rootX: rootX,
          rootY: rootY,
          baseAngle: tailAxis + 0.62,
          sweepCurve: -0.28 + veilWhip * 0.45,
          length: l * 0.42,
          baseHalfW: l * 0.020,
          midHalfW: l * 0.044,
          tipHalfW: l * 0.011,
          toneScale: 0.72,
          leadingSign: 1.0,
        );
        _setSweptFin(
          koi.tailLower,
          rootX: rootX,
          rootY: rootY,
          baseAngle: tailAxis - 0.62,
          sweepCurve: 0.28 + veilWhip * 0.45,
          length: l * 0.42,
          baseHalfW: l * 0.020,
          midHalfW: l * 0.044,
          tipHalfW: l * 0.011,
          toneScale: 0.72,
          leadingSign: -1.0,
        );
        _setSweptFin(
          koi.tailWeb,
          rootX: rootX,
          rootY: rootY,
          baseAngle: tailAxis,
          sweepCurve: veilWhip * 0.35,
          length: l * 0.23,
          baseHalfW: l * 0.018,
          midHalfW: l * 0.048,
          tipHalfW: l * 0.018,
          toneScale: 0.46,
          leadingSign: 1.0,
        );

      case KoiVariety.ryukinGoldfish:
        // Rounded fan pectorals + lush wide pleated fan-skirt tail.
        final pecRow = math.sin(koi.swimPhase - 0.65) * 0.18;
        _setSweptFin(
          koi.fins[0],
          rootX: shX + shNx * shOff,
          rootY: shY + shNy * shOff,
          baseAngle: pecForward + 1.84 + pecRow - turnFlare,
          sweepCurve: 0.28,
          length: l * 0.255,
          baseHalfW: l * 0.030,
          midHalfW: l * 0.056,
          tipHalfW: l * 0.018,
          toneScale: 0.66,
          leadingSign: -1.0,
        );
        _setSweptFin(
          koi.fins[1],
          rootX: shX - shNx * shOff,
          rootY: shY - shNy * shOff,
          baseAngle: pecForward - 1.84 + pecRow - turnFlare,
          sweepCurve: -0.28,
          length: l * 0.255,
          baseHalfW: l * 0.030,
          midHalfW: l * 0.056,
          tipHalfW: l * 0.018,
          toneScale: 0.66,
          leadingSign: 1.0,
        );
        _setSweptFin(
          koi.fins[2],
          rootX: pX + pNx * pelvOff,
          rootY: pY + pNy * pelvOff,
          baseAngle: pelvForward + 2.02,
          sweepCurve: 0.22,
          length: l * 0.165,
          baseHalfW: l * 0.018,
          midHalfW: l * 0.034,
          tipHalfW: l * 0.012,
          toneScale: 0.56,
          leadingSign: -1.0,
        );
        _setSweptFin(
          koi.fins[3],
          rootX: pX - pNx * pelvOff,
          rootY: pY - pNy * pelvOff,
          baseAngle: pelvForward - 2.02,
          sweepCurve: -0.22,
          length: l * 0.165,
          baseHalfW: l * 0.018,
          midHalfW: l * 0.034,
          tipHalfW: l * 0.012,
          toneScale: 0.56,
          leadingSign: 1.0,
        );
        final skirtWhip = math.sin(koi.swimPhase - 5.45) * 0.22;
        final tailAxis = _wrapAngle(tailBackAngle + skirtWhip);
        _setSweptFin(
          koi.tailUpper,
          rootX: rootX,
          rootY: rootY,
          baseAngle: tailAxis + 0.76,
          sweepCurve: -0.14,
          length: l * 0.39,
          baseHalfW: l * 0.026,
          midHalfW: l * 0.068,
          tipHalfW: l * 0.022,
          toneScale: 0.68,
          leadingSign: 1.0,
        );
        _setSweptFin(
          koi.tailLower,
          rootX: rootX,
          rootY: rootY,
          baseAngle: tailAxis - 0.76,
          sweepCurve: 0.14,
          length: l * 0.39,
          baseHalfW: l * 0.026,
          midHalfW: l * 0.068,
          tipHalfW: l * 0.022,
          toneScale: 0.68,
          leadingSign: -1.0,
        );
        _setSweptFin(
          koi.tailWeb,
          rootX: rootX,
          rootY: rootY,
          baseAngle: tailAxis,
          sweepCurve: skirtWhip * 0.3,
          length: l * 0.30,
          baseHalfW: l * 0.026,
          midHalfW: l * 0.074,
          tipHalfW: l * 0.032,
          toneScale: 0.48,
          leadingSign: 1.0,
        );

      case KoiVariety.slenderMinnow:
        // Petite tight swept fins + sharp crisp V-fork minnow tail.
        final pecRow = math.sin(koi.swimPhase - 0.75) * 0.10;
        _setSweptFin(
          koi.fins[0],
          rootX: shX + shNx * shOff,
          rootY: shY + shNy * shOff,
          baseAngle: pecForward + 2.18 + pecRow - turnFlare,
          sweepCurve: 0.16,
          length: l * 0.185,
          baseHalfW: l * 0.014,
          midHalfW: l * 0.026,
          tipHalfW: l * 0.007,
          toneScale: 0.78,
          leadingSign: -1.0,
        );
        _setSweptFin(
          koi.fins[1],
          rootX: shX - shNx * shOff,
          rootY: shY - shNy * shOff,
          baseAngle: pecForward - 2.18 + pecRow - turnFlare,
          sweepCurve: -0.16,
          length: l * 0.185,
          baseHalfW: l * 0.014,
          midHalfW: l * 0.026,
          tipHalfW: l * 0.007,
          toneScale: 0.78,
          leadingSign: 1.0,
        );
        _setSweptFin(
          koi.fins[2],
          rootX: pX + pNx * pelvOff,
          rootY: pY + pNy * pelvOff,
          baseAngle: pelvForward + 2.26,
          sweepCurve: 0.12,
          length: l * 0.105,
          baseHalfW: l * 0.010,
          midHalfW: l * 0.017,
          tipHalfW: l * 0.005,
          toneScale: 0.66,
          leadingSign: -1.0,
        );
        _setSweptFin(
          koi.fins[3],
          rootX: pX - pNx * pelvOff,
          rootY: pY - pNy * pelvOff,
          baseAngle: pelvForward - 2.26,
          sweepCurve: -0.12,
          length: l * 0.105,
          baseHalfW: l * 0.010,
          midHalfW: l * 0.017,
          tipHalfW: l * 0.005,
          toneScale: 0.66,
          leadingSign: 1.0,
        );
        final tailAxis = _wrapAngle(
          tailBackAngle + math.sin(koi.swimPhase - 6.0) * 0.15,
        );
        _setSweptFin(
          koi.tailUpper,
          rootX: rootX,
          rootY: rootY,
          baseAngle: tailAxis + 0.48,
          sweepCurve: -0.10,
          length: l * 0.23,
          baseHalfW: l * 0.013,
          midHalfW: l * 0.022,
          tipHalfW: l * 0.006,
          toneScale: 0.84,
          leadingSign: 1.0,
        );
        _setSweptFin(
          koi.tailLower,
          rootX: rootX,
          rootY: rootY,
          baseAngle: tailAxis - 0.48,
          sweepCurve: 0.10,
          length: l * 0.23,
          baseHalfW: l * 0.013,
          midHalfW: l * 0.022,
          tipHalfW: l * 0.006,
          toneScale: 0.84,
          leadingSign: -1.0,
        );
        _setSweptFin(
          koi.tailWeb,
          rootX: rootX,
          rootY: rootY,
          baseAngle: tailAxis,
          sweepCurve: 0.0,
          length: l * 0.09,
          baseHalfW: l * 0.012,
          midHalfW: l * 0.020,
          tipHalfW: l * 0.008,
          toneScale: 0.56,
          leadingSign: 1.0,
        );
    }
  }

  static void _setSweptFin(
    KoiFinBlade fin, {
    required double rootX,
    required double rootY,
    required double baseAngle,
    required double sweepCurve,
    required double length,
    required double baseHalfW,
    required double midHalfW,
    required double tipHalfW,
    required double toneScale,
    required double leadingSign,
  }) {
    final midLen = length * 0.54;
    final tipAngle = baseAngle + sweepCurve;
    fin.ax = rootX;
    fin.ay = rootY;
    fin.mx = rootX + math.cos(baseAngle) * midLen;
    fin.my = rootY + math.sin(baseAngle) * midLen;
    fin.bx = fin.mx + math.cos(tipAngle) * (length - midLen);
    fin.by = fin.my + math.sin(tipAngle) * (length - midLen);
    fin.baseHalfW = baseHalfW;
    fin.midHalfW = midHalfW;
    fin.tipHalfW = tipHalfW;
    fin.toneScale = toneScale;
    fin.leadingSign = leadingSign;
  }

  /// Rigidly shifts an entire fish (head, historical trail, spine joints, and
  /// all fin vertices) upward if any part reaches the bottom dock exclusion
  /// line, preserving 100% of bone lengths and inter-segment angles.
  void _enforceBottomRigidShift(KoiFish koi) {
    final h = _viewport.height;
    if (h <= _bottomHardMargin * 2) return;
    final limitY = h - _bottomHardMargin;

    var maxY = koi.headY;
    for (var j = 0; j < kKoiJointCount; j++) {
      final y = koi.jointY[j] + koi.jointHalfW[j];
      if (y > maxY) maxY = y;
    }

    void checkFin(KoiFinBlade fin) {
      final r = fin.maxHalfW;
      if (fin.ay + r > maxY) maxY = fin.ay + r;
      if (fin.my + r > maxY) maxY = fin.my + r;
      if (fin.by + r > maxY) maxY = fin.by + r;
    }

    for (final fin in koi.fins) {
      checkFin(fin);
    }
    checkFin(koi.tailUpper);
    checkFin(koi.tailLower);
    checkFin(koi.tailWeb);

    final excess = maxY - limitY;
    if (excess <= 0.0) return;

    koi.headY -= excess;
    for (var i = 0; i < kKoiTrailCapacity; i++) {
      koi._trailY[i] -= excess;
    }
    for (var j = 0; j < kKoiJointCount; j++) {
      koi.jointY[j] -= excess;
    }

    void shiftFin(KoiFinBlade fin) {
      fin.ay -= excess;
      fin.my -= excess;
      fin.by -= excess;
    }

    for (final fin in koi.fins) {
      shiftFin(fin);
    }
    shiftFin(koi.tailUpper);
    shiftFin(koi.tailLower);
    shiftFin(koi.tailWeb);

    if (math.sin(koi.heading) > -0.18) {
      koi.heading = math.cos(koi.heading) >= 0
          ? -math.pi * 0.28
          : -math.pi * 0.72;
    }
  }

  static double _distSq(double ax, double ay, double bx, double by) {
    final dx = ax - bx;
    final dy = ay - by;
    return dx * dx + dy * dy;
  }

  static double _wrapAngle(double angle) {
    var a = angle;
    while (a > math.pi) {
      a -= math.pi * 2;
    }
    while (a < -math.pi) {
      a += math.pi * 2;
    }
    return a;
  }
}

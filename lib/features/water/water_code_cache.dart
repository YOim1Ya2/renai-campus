import 'dart:async';

// This project uses the SDK Material library and has no material_ui dependency.
// ignore: deprecated_member_use
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'water_code.dart';

/// Process-lifetime, memory-only snapshot of the water-code UI state.
///
/// Strictly never persisted to disk, SharedPreferences, or logs.
class WaterCodeSnapshot {
  const WaterCodeSnapshot({
    required this.state,
    required this.lastSyncedAt,
    this.cooldownUntil,
  });

  final WaterCodeState state;
  final DateTime lastSyncedAt;
  final DateTime? cooldownUntil;

  bool get isDisplayable =>
      state.status == WaterStatus.active ||
      state.status == WaterStatus.ready ||
      state.status == WaterStatus.ended;

  int remainingCooldownSeconds(DateTime now) {
    final until = cooldownUntil;
    if (until == null) return 0;
    final ms = until.difference(now).inMilliseconds;
    return ms <= 0 ? 0 : (ms + 999) ~/ 1000;
  }

  bool isWithinHotWindow(DateTime now, Duration window) =>
      isDisplayable && now.difference(lastSyncedAt) < window;
}

/// Process-level in-memory water-code snapshot cache, generation guard,
/// single-flight deduplicator, and cold-start silent warmup coordinator.
class WaterCodeSessionCache {
  WaterCodeSessionCache._();

  static final WaterCodeSessionCache instance = WaterCodeSessionCache._();

  /// Hot reuse window: reopening within 15s serves the memory snapshot directly
  /// without triggering another background sync.
  static const Duration hotWindow = Duration(seconds: 15);

  /// Maximum age for showing a cached snapshot on frame 0 during SWR.
  /// Snapshots older than 15 minutes are treated as expired cold opens so
  /// hours-old or overnight codes are never presented as active.
  static const Duration maxSnapshotAge = Duration(minutes: 15);

  /// Delay after TodayScreen first frame before running single silent warmup,
  /// safely clearing ColdStartReveal (280ms) and initial layout.
  static const Duration coldStartWarmupDelay = Duration(milliseconds: 800);

  static const Duration _warmupTimeoutDuration = Duration(seconds: 12);

  DateTime Function() _clock = DateTime.now;

  /// Current clock reading (overridable via [resetForTest] in tests).
  DateTime currentTime() => _clock();

  /// Drives the temporary full-screen AndroidView mounted behind HomeShell
  /// strictly during an active cold-start warmup (or while adopted by an open
  /// floating card). Always `false` when idle.
  final ValueNotifier<bool> warmupHostActive = ValueNotifier<bool>(false);

  WaterCodeSnapshot? _snapshot;
  int _generation = 0;
  bool _coldStartWarmupAttempted = false;
  bool _hasEverOpenedCard = false;
  int _openCards = 0;
  int _warmupHostMounts = 0;

  bool _warmupInFlight = false;
  bool _warmupAdoptedByCard = false;
  bool _warmupHostReady = false;
  int _warmupGeneration = 0;
  StreamSubscription<WaterCodeState>? _warmupSub;
  Timer? _warmupTimeout;
  void Function(WaterCodeState state)? _adoptedListener;

  WaterCodeSnapshot? get snapshot => _snapshot;
  int get generation => _generation;
  bool get coldStartWarmupAttempted => _coldStartWarmupAttempted;
  bool get hasInFlightWarmup => _warmupInFlight;
  bool get isCardOpen => _openCards > 0;
  bool get isWarmupHostReady => _warmupHostReady;

  bool get isHot =>
      _snapshot?.isWithinHotWindow(_clock(), hotWindow) ?? false;

  bool get hasUsableSnapshot =>
      _snapshot?.isWithinHotWindow(_clock(), maxSnapshotAge) ?? false;

  void _registerWarmupHost() => _warmupHostMounts++;

  void _unregisterWarmupHost() {
    _warmupHostMounts = (_warmupHostMounts - 1).clamp(0, 999);
    if (_warmupHostMounts == 0 && _warmupInFlight && !_warmupAdoptedByCard) {
      _teardownWarmupHost(stopNativeSession: true, deferHostHide: true);
    }
  }

  int bumpGeneration() => ++_generation;

  /// Clears all in-memory snapshot state and advances [generation] so any
  /// in-flight read-only warmup or SWR response is discarded.
  void clearAndBumpGeneration() {
    _snapshot = null;
    _generation++;
    if (_warmupInFlight && !_warmupAdoptedByCard) {
      _teardownWarmupHost(stopNativeSession: true);
    }
  }

  /// Stores a displayable sync/action result if [generation] still matches.
  /// Returns `true` when accepted, `false` when dropped due to stale generation
  /// or non-displayable state.
  bool recordSyncResult(
    WaterCodeState state, {
    required int generation,
    int? overrideCooldownSeconds,
  }) {
    if (generation != _generation) return false;
    final isDisplayable =
        state.status == WaterStatus.active ||
        state.status == WaterStatus.ready ||
        state.status == WaterStatus.ended;
    if (!isDisplayable) return false;
    final t = _clock();
    final cooldown = overrideCooldownSeconds ?? state.cooldownSeconds;
    final until = cooldown > 0 ? t.add(Duration(seconds: cooldown)) : null;
    _snapshot = WaterCodeSnapshot(
      state: state,
      lastSyncedAt: t,
      cooldownUntil: until,
    );
    return true;
  }

  /// Called when the unified floating card opens. Returns `true` when an
  /// in-flight cold-start warmup is active and has been adopted by this card
  /// (single-flight dedupe: caller must NOT mount a second AndroidView or call
  /// `startSession` again).
  bool beginCardOpen() {
    _openCards++;
    _hasEverOpenedCard = true;
    if (_warmupInFlight && !_warmupAdoptedByCard) {
      _warmupAdoptedByCard = true;
      return true;
    }
    return false;
  }

  void attachAdoptedListener(void Function(WaterCodeState state) listener) {
    _adoptedListener = listener;
  }

  void detachAdoptedListener() {
    _adoptedListener = null;
  }

  /// Called when the unified floating card disposes. Keeps [_snapshot] intact
  /// in memory while tearing down any adopted warmup host.
  void endCardOpen({required bool wasAdopted}) {
    _openCards = (_openCards - 1).clamp(0, 999);
    if (wasAdopted) {
      _adoptedListener = null;
      _teardownWarmupHost(stopNativeSession: true, deferHostHide: true);
    }
  }

  /// Runs a single silent, read-only cold-start warmup per process if and only
  /// if all preconditions hold:
  /// 1. Not attempted yet in this process;
  /// 2. User has not manually opened the water card and no sync is in-flight;
  /// 3. A valid saved water URL exists.
  Future<void> runColdStartWarmupIfEligible() async {
    if (_coldStartWarmupAttempted ||
        _hasEverOpenedCard ||
        _openCards > 0 ||
        _warmupInFlight ||
        _warmupHostMounts <= 0) {
      return;
    }
    _coldStartWarmupAttempted = true;
    String? saved;
    try {
      saved = await WaterCodeBridge.getSavedUrl();
    } on MissingPluginException {
      return;
    } on PlatformException {
      return;
    }
    if (!isWaterUrl(saved)) return;
    if (_hasEverOpenedCard || _openCards > 0 || _warmupInFlight) return;

    _warmupInFlight = true;
    _warmupAdoptedByCard = false;
    _warmupHostReady = false;
    _warmupGeneration = _generation;

    _warmupSub = WaterCodeBridge.states.listen(
      _onWarmupEvent,
      onError: (_) => _onWarmupFailure(),
    );
    _warmupTimeout = Timer(_warmupTimeoutDuration, _onWarmupFailure);
    warmupHostActive.value = true;
  }

  /// Invoked by [WaterWarmupHost] when its temporary AndroidView is created.
  Future<void> onWarmupPlatformViewCreated() async {
    if (!_warmupInFlight || _warmupHostReady) return;
    _warmupHostReady = true;
    final ok = await WaterCodeBridge.startSession();
    if (!ok) {
      _onWarmupFailure();
    }
  }

  void _onWarmupEvent(WaterCodeState state) {
    final adopted = _warmupAdoptedByCard;
    final listener = _adoptedListener;
    if (state.status == WaterStatus.loading) {
      if (adopted) listener?.call(state);
      return;
    }

    _warmupTimeout?.cancel();
    _warmupTimeout = null;
    _warmupInFlight = false;

    if (state.status == WaterStatus.active ||
        state.status == WaterStatus.ready ||
        state.status == WaterStatus.ended) {
      recordSyncResult(state, generation: _warmupGeneration);
      if (adopted) {
        listener?.call(state);
      } else {
        _teardownWarmupHost(stopNativeSession: true);
      }
      return;
    }

    // Failure/manual state: stay completely silent if running in background;
    // forward only if the user has already opened and adopted this session.
    if (adopted) {
      listener?.call(state);
    } else {
      _teardownWarmupHost(stopNativeSession: true);
    }
  }

  void _onWarmupFailure() {
    _warmupTimeout?.cancel();
    _warmupTimeout = null;
    _warmupInFlight = false;
    if (_warmupAdoptedByCard) {
      _adoptedListener?.call(const WaterCodeState(WaterStatus.error));
    } else {
      _teardownWarmupHost(stopNativeSession: true);
    }
  }

  void _teardownWarmupHost({
    required bool stopNativeSession,
    bool deferHostHide = false,
  }) {
    _warmupTimeout?.cancel();
    _warmupTimeout = null;
    final sub = _warmupSub;
    _warmupSub = null;
    unawaited(sub?.cancel());
    final hadHost =
        _warmupHostReady || warmupHostActive.value || _warmupInFlight;
    _warmupInFlight = false;
    _warmupAdoptedByCard = false;
    _warmupHostReady = false;
    _adoptedListener = null;
    if (deferHostHide) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_warmupInFlight && !_warmupAdoptedByCard) {
          warmupHostActive.value = false;
        }
      });
    } else {
      warmupHostActive.value = false;
    }
    if (stopNativeSession && hadHost) {
      unawaited(WaterCodeBridge.stopSession());
    }
  }

  @visibleForTesting
  void resetForTest({DateTime Function()? clock}) {
    _teardownWarmupHost(stopNativeSession: false);
    _snapshot = null;
    _generation = 0;
    _coldStartWarmupAttempted = false;
    _hasEverOpenedCard = false;
    _openCards = 0;
    _warmupHostMounts = 0;
    _clock = clock ?? DateTime.now;
  }
}

/// Lightweight host mounted behind [HomeShell]'s opaque Scaffold.
///
/// Renders `SizedBox.shrink()` at rest (zero PlatformView overhead on 120Hz
/// scrolling) and mounts the single invisible `AndroidView` strictly while
/// [WaterCodeSessionCache.warmupHostActive] is `true`.
class WaterWarmupHost extends StatefulWidget {
  const WaterWarmupHost({super.key});

  @override
  State<WaterWarmupHost> createState() => _WaterWarmupHostState();
}

class _WaterWarmupHostState extends State<WaterWarmupHost> {
  @override
  void initState() {
    super.initState();
    WaterCodeSessionCache.instance._registerWarmupHost();
  }

  @override
  void dispose() {
    WaterCodeSessionCache.instance._unregisterWarmupHost();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return const SizedBox.shrink();
    }
    final cache = WaterCodeSessionCache.instance;
    return ValueListenableBuilder<bool>(
      valueListenable: cache.warmupHostActive,
      builder: (_, active, _) {
        if (!active) return const SizedBox.shrink();
        return ExcludeSemantics(
          child: IgnorePointer(
            child: Opacity(
              opacity: 0.01,
              child: AndroidView(
                key: const ValueKey('water-warmup-host'),
                viewType: 'renai_campus/water_background',
                onPlatformViewCreated: (_) =>
                    cache.onWarmupPlatformViewCreated(),
              ),
            ),
          ),
        );
      },
    );
  }
}

part of 'water_code_page.dart';

enum _WaterCardMode { setup, code }

/// Coordinates route-level layers (placement, out-of-clip AndroidView host,
/// dropdown menu, and toast pill) for [WaterCodeUnifiedCard].
class _WaterUnifiedHostController {
  _WaterUnifiedHostController({
    required _WaterCardMode initialMode,
    required bool initialMountHost,
  }) : placement = ValueNotifier<WarmMorphPlacement>(
         initialMode == _WaterCardMode.code
             ? WarmMorphPlacement.centered
             : WarmMorphPlacement.keyboardSafe,
       ),
       mountHost = ValueNotifier<bool>(initialMountHost),
       menuOpen = ValueNotifier<bool>(false),
       toast = ValueNotifier<String?>(null);

  final ValueNotifier<WarmMorphPlacement> placement;
  final ValueNotifier<bool> mountHost;
  final ValueNotifier<bool> menuOpen;
  final ValueNotifier<String?> toast;

  bool _disposed = false;
  bool _hostReady = false;
  VoidCallback? _onHostReady;
  VoidCallback? onRefresh;
  VoidCallback? onRawWebView;
  VoidCallback? onEditLink;
  VoidCallback? onCaptureLink;
  VoidCallback? onOpenCampus;

  bool get hostReady => _hostReady;
  bool get isDisposed => _disposed;

  void attachHostReadyListener(VoidCallback callback) {
    _onHostReady = callback;
    if (_hostReady && !_disposed) {
      callback();
    }
  }

  void markHostReady() {
    if (_disposed) return;
    _hostReady = true;
    _onHostReady?.call();
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _onHostReady = null;
    onRefresh = null;
    onRawWebView = null;
    onEditLink = null;
    onCaptureLink = null;
    onOpenCampus = null;
    placement.dispose();
    mountHost.dispose();
    menuOpen.dispose();
    toast.dispose();
  }
}

Future<void> _openUnifiedWaterCard(
  BuildContext context, {
  required bool initialHasUrl,
  WarmMorphSource? origin,
}) {
  final initialMode = initialHasUrl
      ? _WaterCardMode.code
      : _WaterCardMode.setup;
  final cache = WaterCodeSessionCache.instance;
  // Mount the out-of-clip AndroidView on frame 0 only when a sync is actually
  // needed now (cold open or stale SWR). Skip mounting when reusing a hot (<15s)
  // snapshot or adopting an in-flight cold-start warmup host.
  final initialMountHost =
      initialHasUrl && !cache.hasInFlightWarmup && !cache.isHot;
  final controller = _WaterUnifiedHostController(
    initialMode: initialMode,
    initialMountHost: initialMountHost,
  );
  // Note: controller is owned and disposed by _WaterCodeUnifiedCardState.dispose()
  // once the route's reverse transition finishes and all route layers unmount.
  return showWarmMorphCardDialog<void>(
    context: context,
    barrierLabel: '关闭用水码弹窗',
    semanticLabel: '用水码',
    source: origin,
    initialPlacement: controller.placement.value,
    placementListenable: controller.placement,
    sharedHeader: WarmMorphSharedHeader(
      iconBuilder: _waterDropBadge,
      title: '用水码',
      titleStyle: _waterHeaderTitleStyle(context),
      sourceIconDimensions: const Size(22, 22),
      targetIconDimensions: const Size(24, 24),
      defaultSourceTitleFontSize: 15.0,
    ),
    estimatedHeight: initialHasUrl ? 378.0 : 340.0,
    containerKey: const ValueKey('water-morph-container'),
    mediaQueryWrapper: (child) => _WaterRemoveBottomInsets(child: child),
    backgroundBuilder: (_) => _WaterBackgroundHost(controller: controller),
    overlayBuilder: (ctx, cardRect) =>
        _WaterUnifiedOverlay(controller: controller, cardRect: cardRect),
    builder: (_) => WaterCodeUnifiedCard._(initialMode, controller),
  );
}

/// Static full-screen non-interactive AndroidView mounted strictly OUTSIDE the
/// morphing card's ClipPath/Positioned.fromRect so it never blocks 120Hz flight.
class _WaterBackgroundHost extends StatelessWidget {
  const _WaterBackgroundHost({required this.controller});

  final _WaterUnifiedHostController controller;

  @override
  Widget build(BuildContext context) {
    if (controller.isDisposed ||
        kIsWeb ||
        defaultTargetPlatform != TargetPlatform.android) {
      return const SizedBox.shrink();
    }
    return ValueListenableBuilder<bool>(
      valueListenable: controller.mountHost,
      builder: (_, mounted, _) {
        if (!mounted) return const SizedBox.shrink();
        return ExcludeSemantics(
          child: IgnorePointer(
            child: Opacity(
              opacity: 0.01,
              child: AndroidView(
                key: const ValueKey('water-background-host'),
                viewType: 'renai_campus/water_background',
                onPlatformViewCreated: (_) => controller.markHostReady(),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _WaterUnifiedOverlay extends StatelessWidget {
  const _WaterUnifiedOverlay({
    required this.controller,
    required this.cardRect,
  });

  final _WaterUnifiedHostController controller;
  final Rect cardRect;

  @override
  Widget build(BuildContext context) {
    if (controller.isDisposed) return const SizedBox.shrink();
    final wc = _WaterColors.of(context);
    final screenSize = MediaQuery.sizeOf(context);
    final viewPadding = MediaQuery.viewPaddingOf(context);
    final reducedGlass = ReducedGlassScope.of(context);

    return Stack(
      children: [
        ValueListenableBuilder<bool>(
          valueListenable: controller.menuOpen,
          builder: (_, open, _) {
            if (!open) return const SizedBox.shrink();
            final menuTop = (cardRect.top + 58.0)
                .clamp(
                  viewPadding.top + 8.0,
                  math.max(viewPadding.top + 8.0, screenSize.height - 220.0),
                )
                .toDouble();
            final menuRight = (screenSize.width - cardRect.right + 18.0)
                .clamp(12.0, math.max(12.0, screenSize.width - 176.0))
                .toDouble();
            final menuBg = reducedGlass
                ? (wc.dark ? const Color(0xF5222220) : const Color(0xF8FCFBF8))
                : (wc.dark ? const Color(0xF2242422) : const Color(0xF5FAF8F2));
            final menuBorder = wc.dark
                ? const Color(0x24FFFFFF)
                : const Color(0x1A181816);
            Widget option(String title, VoidCallback? run) => TextButton(
              style: TextButton.styleFrom(
                foregroundColor: wc.ink,
                alignment: Alignment.centerLeft,
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 12,
                ),
                textStyle: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                ),
              ),
              onPressed: () {
                PaperHaptics.tick();
                controller.menuOpen.value = false;
                run?.call();
              },
              child: Text(title),
            );
            return Stack(
              children: [
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => controller.menuOpen.value = false,
                  ),
                ),
                Positioned(
                  top: menuTop,
                  right: menuRight,
                  bottom: viewPadding.bottom + 8,
                  child: Align(
                    alignment: Alignment.topRight,
                    child: Material(
                      type: MaterialType.transparency,
                      child: DecoratedBox(
                        key: const ValueKey('water-unified-menu'),
                        decoration: ShapeDecoration(
                          color: menuBg,
                          shape: RoundedSuperellipseBorder(
                            borderRadius: BorderRadius.circular(18),
                            side: BorderSide(color: menuBorder, width: 0.8),
                          ),
                          shadows: [
                            BoxShadow(
                              color: wc.dark
                                  ? const Color(0x52000000)
                                  : const Color(0x1C181816),
                              blurRadius: 20,
                              offset: const Offset(0, 8),
                            ),
                          ],
                        ),
                        child: SizedBox(
                          width: 164,
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                option('刷新页面', controller.onRefresh),
                                option('查看原网页', controller.onRawWebView),
                                option('更换链接', controller.onEditLink),
                                option('无障碍一键获取', controller.onCaptureLink),
                                option('打开易校园', controller.onOpenCampus),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
        ValueListenableBuilder<String?>(
          valueListenable: controller.toast,
          builder: (_, text, _) {
            if (text == null) return const SizedBox.shrink();
            return Positioned(
              left: 20,
              right: 20,
              bottom: viewPadding.bottom + 76,
              child: IgnorePointer(
                child: Center(
                  child: Material(
                    type: MaterialType.transparency,
                    child: DecoratedBox(
                      decoration: ShapeDecoration(
                        color: reducedGlass
                            ? const Color(0xF01C1C1A)
                            : wc.toastBg,
                        shape: RoundedSuperellipseBorder(
                          borderRadius: BorderRadius.circular(20),
                          side: BorderSide(color: wc.toastBorder, width: 0.8),
                        ),
                        shadows: [
                          BoxShadow(
                            color: wc.glassShadow,
                            blurRadius: 16,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 10,
                        ),
                        child: Text(
                          text,
                          style: TextStyle(fontSize: 14, color: wc.toastFg),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

/// Unified floating morph card handling the complete water-code lifecycle
/// (URL setup, daily code acquisition, re-acquire, end, and link replacement)
/// inside a single continuous floating card with a shared `[icon] 用水码` header.
class WaterCodeUnifiedCard extends StatefulWidget {
  const WaterCodeUnifiedCard._(this._initialMode, this._controller);

  final _WaterCardMode _initialMode;
  final _WaterUnifiedHostController _controller;

  @override
  State<WaterCodeUnifiedCard> createState() => _WaterCodeUnifiedCardState();
}

class _WaterCodeUnifiedCardState extends State<WaterCodeUnifiedCard>
    with WidgetsBindingObserver, TickerProviderStateMixin {
  static const _syncGrace = Duration(milliseconds: 300);
  static const _acquireGrace = Duration(milliseconds: 250);
  static const _endGrace = Duration(milliseconds: 300);
  static const _swrTimeoutDuration = Duration(seconds: 12);

  final _assist = const AssistBridge();
  final _cache = WaterCodeSessionCache.instance;

  late _WaterCardMode _mode = widget._initialMode;
  _WaterUnifiedHostController get _controller => widget._controller;

  bool _editingFromCode = false;
  bool _adoptedWarmup = false;
  bool _sessionStartedLocally = false;
  bool _nativeSessionReady = false;
  bool _nativeStartInFlight = false;
  bool _swrInFlight = false;
  int _swrGeneration = 0;
  int _syncGeneration = 0;
  String? _queuedAction;

  WaterCodeState _state = const WaterCodeState(WaterStatus.loading);
  bool _animateDigits = true;
  int _decodeSeq = 0;
  StreamSubscription<WaterCodeState>? _subscription;

  Timer? _toastTimer;
  Timer? _actionTimer;
  Timer? _cooldownTimer;
  Timer? _syncGraceTimer;
  Timer? _acquireGraceTimer;
  Timer? _endGraceTimer;
  Timer? _swrTimeoutTimer;

  String? _pendingAction;
  int _seconds = 0;
  bool _showSyncPulse = false;
  bool _showAcquireLoader = false;
  bool _showEndBreathing = false;
  bool _waitingCapture = false;
  bool _waitingAssistSettings = false;
  bool _openedRawWebView = false;
  bool _pendingManualRefresh = false;

  WarmMorphScope? _morphScope;
  bool _routeSettled = false;
  bool _awaitingSettledForSyncGrace = false;

  late final AnimationController _pulseController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );
  late final AnimationController _shimmerController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1050),
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controller.onRefresh = _handleManualRefresh;
    _controller.onRawWebView = _raw;
    _controller.onEditLink = _enterEditMode;
    _controller.onCaptureLink = _captureWaterLink;
    _controller.onOpenCampus = _openCampus;

    _adoptedWarmup = _cache.beginCardOpen();
    _syncGeneration = _cache.generation;

    if (_mode == _WaterCardMode.code) {
      final snap = _cache.hasUsableSnapshot ? _cache.snapshot : null;
      if (_adoptedWarmup) {
        // Reuse the in-flight cold-start warmup host & stream without spawning
        // a second AndroidView or duplicate startSession call.
        _nativeStartInFlight = true;
        if (snap != null && snap.isDisplayable) {
          _applySnapshotOnFrameZero(snap);
          _swrInFlight = true;
          _swrGeneration = _cache.generation;
        } else {
          _awaitingSettledForSyncGrace = true;
        }
        _cache.attachAdoptedListener(_onNativeEvent);
      } else if (snap != null && snap.isDisplayable) {
        _applySnapshotOnFrameZero(snap);
        if (!_cache.isHot) {
          // Stale (>15s): show cached snapshot at frame 0 and silently
          // revalidate in background without reverting to placeholders.
          _swrInFlight = true;
          _swrGeneration = _cache.generation;
          _syncGeneration = _swrGeneration;
          _ensureSubscribed();
          _swrTimeoutTimer = Timer(_swrTimeoutDuration, _onSwrTimeout);
          _controller.mountHost.value = true;
        }
      } else {
        // Cold open with no cached snapshot: frame-0 full skeleton + pre-start.
        _ensureSubscribed();
        _controller.mountHost.value = true;
      }
    }

    _controller.attachHostReadyListener(_onHostReady);
  }

  void _applySnapshotOnFrameZero(WaterCodeSnapshot snap) {
    _state = snap.state;
    _seconds = snap.remainingCooldownSeconds(_cache.currentTime());
    _animateDigits = false;
    _startCooldownTimerIfNeeded();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final nextScope = WarmMorphScope.maybeOf(context);
    if (nextScope != _morphScope) {
      _morphScope?.frameListenable.removeListener(_onMorphFrameChanged);
      _morphScope = nextScope;
      _morphScope?.frameListenable.addListener(_onMorphFrameChanged);
    }
    _onMorphFrameChanged();
  }

  @override
  void dispose() {
    _morphScope?.frameListenable.removeListener(_onMorphFrameChanged);
    WidgetsBinding.instance.removeObserver(this);
    _cancelAllTimers();
    _pulseController.dispose();
    _shimmerController.dispose();
    _subscription?.cancel();
    if (_adoptedWarmup) {
      _cache.detachAdoptedListener();
    }
    if (_sessionStartedLocally || _controller.hostReady) {
      WaterCodeBridge.stopSession();
    }
    // Preserves in-memory snapshot across card closes while cleaning up any
    // adopted warmup host.
    _cache.endCardOpen(wasAdopted: _adoptedWarmup);
    _controller.dispose();
    super.dispose();
  }

  void _cancelAllTimers() {
    _toastTimer?.cancel();
    _toastTimer = null;
    _actionTimer?.cancel();
    _actionTimer = null;
    _cooldownTimer?.cancel();
    _cooldownTimer = null;
    _syncGraceTimer?.cancel();
    _syncGraceTimer = null;
    _acquireGraceTimer?.cancel();
    _acquireGraceTimer = null;
    _endGraceTimer?.cancel();
    _endGraceTimer = null;
    _swrTimeoutTimer?.cancel();
    _swrTimeoutTimer = null;
  }

  void _startCooldownTimerIfNeeded() {
    _cooldownTimer?.cancel();
    _cooldownTimer = null;
    if (_seconds <= 0) return;
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() => _seconds--);
      if (_seconds <= 0) timer.cancel();
    });
  }

  void _onMorphFrameChanged() {
    final frame = _morphScope?.frameListenable.value;
    final settled = frame?.isSettled ?? true;
    if (!settled && _controller.menuOpen.value) {
      _controller.menuOpen.value = false;
    }
    if (settled && !_routeSettled) {
      _routeSettled = true;
      if (_awaitingSettledForSyncGrace &&
          _mode == _WaterCardMode.code &&
          _state.status == WaterStatus.loading) {
        _awaitingSettledForSyncGrace = false;
        _armSyncGraceTimer();
      }
    }
  }

  void _ensureSubscribed() {
    if (_adoptedWarmup || _subscription != null) return;
    _subscription = WaterCodeBridge.states.listen(
      _onNativeEvent,
      onError: (_) => _onNativeEvent(const WaterCodeState(WaterStatus.error)),
    );
  }

  void _onHostReady() {
    if (!mounted || _mode != _WaterCardMode.code) return;
    if (_pendingManualRefresh) {
      _pendingManualRefresh = false;
      _load(refresh: true);
      return;
    }
    if (_queuedAction != null && !_nativeStartInFlight) {
      _startNativeSessionSilent(forAction: true);
      return;
    }
    if (_swrInFlight && !_nativeStartInFlight) {
      _startNativeSessionSilent(forAction: false);
      return;
    }
    if (!_sessionStartedLocally &&
        !_adoptedWarmup &&
        _state.status == WaterStatus.loading) {
      _load();
    }
  }

  void _onSwrTimeout() {
    _swrTimeoutTimer = null;
    if (!mounted || !_swrInFlight) return;
    _swrInFlight = false;
    _nativeStartInFlight = false;
    // 主动停止底层会话，避免原生 15s 超时事件在 3 秒后打断用户后续操作或清空界面。
    WaterCodeBridge.stopSession();
  }

  Future<void> _startNativeSessionSilent({required bool forAction}) async {
    if (_nativeStartInFlight) return;
    _nativeStartInFlight = true;
    _sessionStartedLocally = true;
    _ensureSubscribed();
    final ok = await WaterCodeBridge.startSession();
    if (!mounted) return;
    if (!ok) {
      _nativeStartInFlight = false;
      if (forAction && _queuedAction != null) {
        _queuedAction = null;
        _receive(const WaterCodeState(WaterStatus.needManual));
      } else if (_swrInFlight) {
        _swrTimeoutTimer?.cancel();
        _swrTimeoutTimer = null;
        _swrInFlight = false;
      }
    }
  }

  void _syncAmbientAnimations() {
    final reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final needsPulse =
        _mode == _WaterCardMode.code &&
        ((_state.status == WaterStatus.loading && _showSyncPulse) ||
            (_pendingAction == 'end' && _showEndBreathing));
    if (needsPulse && !reduced) {
      if (!_pulseController.isAnimating) {
        _pulseController.repeat(reverse: true);
      }
    } else if (_pulseController.isAnimating) {
      _pulseController.stop();
      _pulseController.value = 0.0;
    }

    final needsShimmer =
        _mode == _WaterCardMode.code &&
        _pendingAction == 'acquire' &&
        _state.status != WaterStatus.active;
    if (needsShimmer && !reduced) {
      if (!_shimmerController.isAnimating) {
        _shimmerController.repeat();
      }
    } else if (_shimmerController.isAnimating) {
      _shimmerController.stop();
      _shimmerController.value = 0.0;
    }
  }

  void _armSyncGraceTimer() {
    _syncGraceTimer?.cancel();
    _syncGraceTimer = Timer(_syncGrace, () {
      if (!mounted ||
          _mode != _WaterCardMode.code ||
          _state.status != WaterStatus.loading) {
        return;
      }
      setState(() => _showSyncPulse = true);
      _syncAmbientAnimations();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed || _mode != _WaterCardMode.code) {
      return;
    }
    if (_waitingAssistSettings) {
      _waitingAssistSettings = false;
      _notify('返回后可再次点击“无障碍一键获取”');
      return;
    }
    if (_waitingCapture) {
      _waitingCapture = false;
      _consumeCapturedLink();
      return;
    }
    if (_openedRawWebView) {
      _openedRawWebView = false;
      _cache.clearAndBumpGeneration();
      unawaited(_handleManualRefresh());
    }
  }

  Future<void> _consumeCapturedLink() async {
    await Future<void>.delayed(const Duration(milliseconds: 180));
    if (!mounted) return;
    try {
      final result = await _assist.consumeCapturedWaterLink(
        onlyIfPending: true,
      );
      if (!mounted) return;
      final msg = waterLinkCaptureMessage(result);
      if (msg != null) _notify(msg);
      if (result.saved) {
        _cache.clearAndBumpGeneration();
        await _handleManualRefresh();
      }
    } on AssistException catch (e) {
      if (mounted) _notify(e.message);
    }
  }

  Future<void> _captureWaterLink() async {
    try {
      final status = await _assist.getStatus();
      if (!mounted) return;
      if (!status.accessibilityEnabled || !status.serviceConnected) {
        _waitingAssistSettings = true;
        final opened = await _assist.openAccessibilitySettings();
        if (!mounted) return;
        _notify(
          opened
              ? (status.accessibilityEnabled ? '无障碍服务未连接，请重新开启' : '请开启无障碍服务后返回')
              : '无法打开系统无障碍设置',
        );
        return;
      }
      final started = await _assist.startWaterLinkCapture();
      if (!mounted) return;
      if (started.status == 'started') {
        _waitingCapture = true;
        return;
      }
      if (started.status == 'accessibility_required' ||
          started.status == 'service_disconnected') {
        _waitingAssistSettings = true;
        await _assist.openAccessibilitySettings();
      }
      if (mounted) _notify(waterLinkStartErrorMessage(started.status));
    } on AssistException catch (e) {
      if (mounted) _notify(e.message);
    }
  }

  void _onNativeEvent(WaterCodeState state) {
    if (!mounted || _mode != _WaterCardMode.code) return;

    // 1) Lazy/in-flight action handshake: execute queued user action as soon
    // as the WebView lands on its live state.
    if (_queuedAction != null) {
      if (state.status == WaterStatus.loading) return;
      _nativeStartInFlight = false;
      final action = _queuedAction!;
      _queuedAction = null;

      final isFailure =
          state.status == WaterStatus.error ||
          state.status == WaterStatus.needManual ||
          state.status == WaterStatus.missingAuth;
      if (isFailure) {
        _nativeSessionReady = false;
        _receive(state);
        return;
      }

      _nativeSessionReady = true;
      final String? dispatch;
      if (action == 'acquire' &&
          (state.status == WaterStatus.ready ||
              state.status == WaterStatus.ended)) {
        dispatch = 'acquire';
      } else if (action == 'reacquire' && state.status == WaterStatus.active) {
        dispatch = 'reacquire';
      } else if (action == 'reacquire' &&
          (state.status == WaterStatus.ready ||
              state.status == WaterStatus.ended)) {
        dispatch = 'acquire';
      } else if (action == 'end' && state.status == WaterStatus.active) {
        dispatch = 'end';
      } else {
        dispatch = null;
      }

      if (dispatch != null) {
        unawaited(_dispatchNativeTrigger(dispatch));
        return;
      }

      // Server already transitioned to the target state (e.g. code already
      // ended elsewhere when user tapped 'end', or already active on acquire).
      _receive(state);
      return;
    }

    // 2) Silent SWR background revalidation.
    if (_swrInFlight) {
      if (state.status == WaterStatus.loading) return;
      _swrTimeoutTimer?.cancel();
      _swrTimeoutTimer = null;
      _swrInFlight = false;
      _nativeStartInFlight = false;

      // Generation guard: discard stale read-only result if user acted.
      if (_swrGeneration != _cache.generation) return;

      final isFailure =
          state.status == WaterStatus.error ||
          state.status == WaterStatus.needManual ||
          state.status == WaterStatus.missingAuth;
      if (isFailure) {
        // Silent SWR failure: do not interrupt or wipe the cached snapshot.
        _nativeSessionReady = false;
        return;
      }

      _nativeSessionReady = true;
      _cache.recordSyncResult(state, generation: _swrGeneration);

      final sameActiveCode =
          state.status == WaterStatus.active &&
          _state.status == WaterStatus.active &&
          state.code == _state.code;
      final newActiveCode =
          state.status == WaterStatus.active && !sameActiveCode;

      _cooldownTimer?.cancel();
      setState(() {
        if (newActiveCode) {
          _animateDigits = true;
          _decodeSeq++;
        } else {
          _animateDigits = false;
        }
        _state = state;
        _seconds = state.cooldownSeconds;
      });
      _startCooldownTimerIfNeeded();
      _syncAmbientAnimations();
      return;
    }

    // 3) Standard sync or active user action result.
    // Ignore transient loading emissions while a user action (acquire/reacquire/end)
    // is in flight (e.g. during on-demand token exchange or soft reset) so the
    // 13s action timer and button state machine remain intact.
    if (_pendingAction != null && state.status == WaterStatus.loading) {
      return;
    }
    _receive(state);
  }

  Future<void> _dispatchNativeTrigger(String action) async {
    final ok = await WaterCodeBridge.triggerAction(action);
    if (!mounted) return;
    if (!ok && _actionTimer != null) {
      _receive(const WaterCodeState(WaterStatus.needManual));
    }
  }

  void _receive(WaterCodeState state) {
    if (!mounted) return;
    if (state.status != WaterStatus.loading) {
      _nativeStartInFlight = false;
      if (state.status == WaterStatus.active ||
          state.status == WaterStatus.ready ||
          state.status == WaterStatus.ended) {
        _nativeSessionReady = true;
      } else {
        _nativeSessionReady = false;
      }
    }

    _actionTimer?.cancel();
    _cooldownTimer?.cancel();
    _acquireGraceTimer?.cancel();
    _endGraceTimer?.cancel();
    if (state.status != WaterStatus.loading) {
      _syncGraceTimer?.cancel();
      _syncGraceTimer = null;
      _awaitingSettledForSyncGrace = false;
    }

    final endedJustNow =
        (_pendingAction == 'end' || _state.status == WaterStatus.active) &&
        (state.status == WaterStatus.ready ||
            state.status == WaterStatus.ended);
    final cooldown = endedJustNow
        ? (state.cooldownSeconds > 3 ? state.cooldownSeconds : 3)
        : state.cooldownSeconds;

    if (state.status == WaterStatus.active ||
        state.status == WaterStatus.ready ||
        state.status == WaterStatus.ended) {
      _cache.recordSyncResult(
        state,
        generation: _syncGeneration,
        overrideCooldownSeconds: cooldown,
      );
    }

    final wasActiveAction =
        _pendingAction == 'acquire' || _pendingAction == 'reacquire';
    final codeChanged =
        state.status == WaterStatus.active &&
        (_state.status != WaterStatus.active || state.code != _state.code);

    setState(() {
      if (state.status == WaterStatus.active) {
        if (wasActiveAction || codeChanged) {
          _animateDigits = true;
          if (_pendingAction == 'reacquire' && state.code == _state.code) {
            _decodeSeq++;
          }
        }
      }
      _actionTimer = null;
      _acquireGraceTimer = null;
      _endGraceTimer = null;
      _pendingAction = null;
      _showAcquireLoader = false;
      _showEndBreathing = false;
      if (state.status != WaterStatus.loading) {
        _showSyncPulse = false;
      }
      _state = state;
      _seconds = cooldown;
    });
    _syncAmbientAnimations();
    _startCooldownTimerIfNeeded();
  }

  Future<void> _handleManualRefresh() async {
    _swrTimeoutTimer?.cancel();
    _swrTimeoutTimer = null;
    _swrInFlight = false;
    _queuedAction = null;
    _syncGeneration = _cache.bumpGeneration();
    final hostAlreadyReady =
        (_adoptedWarmup && _cache.isWarmupHostReady) || _controller.hostReady;
    if (hostAlreadyReady) {
      // 手动刷新/重试必须透传 refresh: true（manualRetry = true），以清除 WAF 熔断。
      await _load(refresh: true);
    } else {
      _pendingManualRefresh = true;
      _ensureSubscribed();
      _receive(const WaterCodeState(WaterStatus.loading));
      if (_routeSettled) {
        _armSyncGraceTimer();
      } else {
        _awaitingSettledForSyncGrace = true;
      }
      _controller.mountHost.value = true;
    }
  }

  Future<void> _load({bool refresh = false}) async {
    _sessionStartedLocally = true;
    _nativeStartInFlight = true;
    _syncGeneration = _cache.generation;
    _ensureSubscribed();
    _syncGraceTimer?.cancel();
    _syncGraceTimer = null;
    _showSyncPulse = false;
    _receive(const WaterCodeState(WaterStatus.loading));
    if (_routeSettled) {
      _awaitingSettledForSyncGrace = false;
      _armSyncGraceTimer();
    } else {
      _awaitingSettledForSyncGrace = true;
    }
    final ok = refresh
        ? await WaterCodeBridge.refresh()
        : await WaterCodeBridge.startSession();
    if (!ok) _receive(const WaterCodeState(WaterStatus.error));
  }

  Future<void> _act(String action) async {
    if (_actionTimer != null) return;
    if (action == 'acquire' &&
        (_seconds > 0 || _state.status == WaterStatus.loading)) {
      return;
    }
    if (action == 'reacquire' && _seconds > 0) return;

    // Supersede any in-flight read-only SWR/warmup immediately via generation.
    _swrTimeoutTimer?.cancel();
    _swrTimeoutTimer = null;
    _swrInFlight = false;
    _syncGeneration = _cache.bumpGeneration();

    _acquireGraceTimer?.cancel();
    _endGraceTimer?.cancel();
    setState(() {
      _pendingAction = action;
      _showAcquireLoader = false;
      _showEndBreathing = false;
      _actionTimer = Timer(const Duration(seconds: 13), () {
        _queuedAction = null;
        _receive(const WaterCodeState(WaterStatus.needManual));
      });
    });

    if (action == 'acquire' || action == 'reacquire') {
      _acquireGraceTimer = Timer(_acquireGrace, () {
        if (!mounted || _pendingAction != action) return;
        setState(() => _showAcquireLoader = true);
      });
    } else if (action == 'end') {
      _endGraceTimer = Timer(_endGrace, () {
        if (!mounted || _pendingAction != 'end') return;
        setState(() => _showEndBreathing = true);
        _syncAmbientAnimations();
      });
    }
    _syncAmbientAnimations();

    if (_nativeSessionReady) {
      await _dispatchNativeTrigger(action);
      return;
    }

    // Hot-window or mid-SWR click: lazily start (or reuse in-flight) session
    // and dispatch the user's action automatically once live state lands.
    _queuedAction = action;
    if (_nativeStartInFlight) return;
    _ensureSubscribed();
    final hostAlreadyReady =
        (_adoptedWarmup && _cache.isWarmupHostReady) || _controller.hostReady;
    if (hostAlreadyReady) {
      await _startNativeSessionSilent(forAction: true);
    } else {
      _controller.mountHost.value = true;
    }
  }

  void _notify(String text) {
    if (!mounted || _controller.isDisposed) return;
    _toastTimer?.cancel();
    _controller.toast.value = text;
    _toastTimer = Timer(const Duration(milliseconds: 1600), () {
      if (!_controller.isDisposed) {
        _controller.toast.value = null;
      }
    });
  }

  Future<void> _copy() async {
    final code = _state.code;
    if (code == null) return;
    try {
      await Clipboard.setData(ClipboardData(text: code));
      PaperHaptics.tick();
      _notify('已复制');
    } on PlatformException {
      _notify('复制失败');
    }
  }

  Future<void> _copyDiagnostics() async {
    final text = await WaterCodeBridge.getDiagnostics();
    if (!mounted) return;
    if (text.isEmpty) {
      _notify('暂无脱敏诊断');
      return;
    }
    try {
      await Clipboard.setData(ClipboardData(text: text));
      _notify('已复制脱敏诊断');
    } on PlatformException {
      _notify('复制失败');
    }
  }

  Future<void> _raw() async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final opened = await WaterCodeBridge.openRawWebView(isDark: isDark);
    if (!mounted) return;
    if (opened) {
      _openedRawWebView = true;
    } else {
      _notify('暂时无法打开原网页');
    }
  }

  Future<void> _openCampus() async {
    if (!await _launchCampus()) _notify('暂时无法打开易校园');
  }

  void _enterEditMode() {
    if (!mounted) return;
    _controller.menuOpen.value = false;
    _actionTimer?.cancel();
    _actionTimer = null;
    _syncGraceTimer?.cancel();
    _syncGraceTimer = null;
    _acquireGraceTimer?.cancel();
    _acquireGraceTimer = null;
    _endGraceTimer?.cancel();
    _endGraceTimer = null;
    _swrTimeoutTimer?.cancel();
    _swrTimeoutTimer = null;
    _swrInFlight = false;
    _queuedAction = null;
    _pendingManualRefresh = false;
    if (_sessionStartedLocally || _nativeStartInFlight) {
      WaterCodeBridge.stopSession();
    }
    _nativeStartInFlight = false;
    _nativeSessionReady = false;
    _sessionStartedLocally = false;
    _syncGeneration = _cache.bumpGeneration();
    setState(() {
      _pendingAction = null;
      _showSyncPulse = false;
      _showAcquireLoader = false;
      _showEndBreathing = false;
      _editingFromCode = true;
      _mode = _WaterCardMode.setup;
    });
    _syncAmbientAnimations();
    _controller.placement.value = WarmMorphPlacement.keyboardSafe;
  }

  void _onSetupSaved() {
    if (!mounted) return;
    FocusManager.instance.primaryFocus?.unfocus();
    _ensureSubscribed();
    _swrTimeoutTimer?.cancel();
    _swrTimeoutTimer = null;
    _swrInFlight = false;
    _queuedAction = null;
    _nativeSessionReady = false;
    _nativeStartInFlight = false;
    _syncGeneration = _cache.generation;
    setState(() {
      _mode = _WaterCardMode.code;
      _editingFromCode = false;
      _pendingAction = null;
      _showSyncPulse = false;
      _showAcquireLoader = false;
      _showEndBreathing = false;
      _animateDigits = true;
      _state = const WaterCodeState(WaterStatus.loading);
      _seconds = 0;
    });
    _syncAmbientAnimations();
    _controller.placement.value = WarmMorphPlacement.centered;
    final hostAlreadyReady =
        (_adoptedWarmup && _cache.isWarmupHostReady) || _controller.hostReady;
    if (hostAlreadyReady) {
      _load();
    } else {
      _sessionStartedLocally = false;
      _controller.mountHost.value = true;
    }
  }

  void _onSetupCleared() {
    if (!mounted) return;
    FocusManager.instance.primaryFocus?.unfocus();
    Navigator.of(context).pop();
  }

  void _returnToCodeFromEdit() {
    if (!mounted) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _mode = _WaterCardMode.code;
      _editingFromCode = false;
    });
    _syncAmbientAnimations();
    _controller.placement.value = WarmMorphPlacement.centered;
    if (_state.status == WaterStatus.loading ||
        (!_nativeSessionReady && !_cache.isHot)) {
      unawaited(_handleManualRefresh());
    }
  }

  Widget _buildActions(BuildContext context) {
    final wc = _WaterColors.of(context);
    final reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final busy = _actionTimer != null;
    final seconds = _seconds;
    final acquiring = _pendingAction == 'acquire';
    final reacquiring = _pendingAction == 'reacquire';
    final ending = _pendingAction == 'end';

    final Widget child;
    switch (_state.status) {
      case WaterStatus.loading:
        // Frame 0 full skeleton lock: show full primary button immediately;
        // gently dim to 0.78 only after 300ms silent grace expires.
        child = _WaterActionButton(
          key: const ValueKey('water-action-primary-standby'),
          label: '获取用水码',
          onTap: null,
          haptic: false,
          dimOpacity: _showSyncPulse ? 0.78 : 1.0,
        );
      case WaterStatus.ready:
      case WaterStatus.ended:
        child = _WaterActionButton(
          key: const ValueKey('water-action-primary-standby'),
          label: seconds > 0 ? '获取用水码 ${seconds}s' : '获取用水码',
          onTap: busy || seconds > 0 ? null : () => _act('acquire'),
          showLoader: acquiring && _showAcquireLoader,
          dimOpacity: !acquiring && seconds > 0 ? 0.68 : 1.0,
        );
      case WaterStatus.active:
        child = Row(
          key: const ValueKey('water-action-active-pair'),
          children: [
            Expanded(
              flex: 125,
              child: _WaterActionButton(
                label: seconds > 0 ? '重新获取 ${seconds}s' : '重新获取',
                onTap: busy || seconds > 0 ? null : () => _act('reacquire'),
                showLoader: reacquiring && _showAcquireLoader,
                dimOpacity: !reacquiring && seconds > 0 ? 0.68 : 1.0,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 100,
              child: _WaterActionButton(
                label: '立即结束',
                secondary: true,
                onTap: busy ? null : () => _act('end'),
                breathing: ending && _showEndBreathing
                    ? _pulseController
                    : null,
              ),
            ),
          ],
        );
      case WaterStatus.missingAuth:
        child = _WaterActionButton(
          key: const ValueKey('water-action-missing-auth'),
          label: '更换链接',
          onTap: _enterEditMode,
        );
      case WaterStatus.needManual:
      case WaterStatus.error:
        child = Column(
          key: const ValueKey('water-action-failure'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            _WaterActionButton(label: '重试', onTap: _handleManualRefresh),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _WaterActionButton(
                    label: '查看原网页',
                    secondary: true,
                    onTap: _raw,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _WaterActionButton(
                    label: '更换链接',
                    secondary: true,
                    onTap: _enterEditMode,
                  ),
                ),
              ],
            ),
            TextButton(
              onPressed: _copyDiagnostics,
              style: TextButton.styleFrom(
                foregroundColor: wc.sub,
                textStyle: const TextStyle(fontSize: 12),
              ),
              child: const Text('复制脱敏诊断'),
            ),
          ],
        );
    }

    return AnimatedSwitcher(
      duration: reduced ? Duration.zero : const Duration(milliseconds: 220),
      switchInCurve: Curves.easeOut,
      switchOutCurve: Curves.easeIn,
      layoutBuilder: (currentChild, previousChildren) => Stack(
        alignment: Alignment.topCenter,
        children: [...previousChildren, ?currentChild],
      ),
      child: child,
    );
  }

  Widget _buildCodeBody(BuildContext context) {
    final wc = _WaterColors.of(context);
    return SingleChildScrollView(
      key: const ValueKey('water-unified-code-body'),
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          _WaterCard(
            state: _state,
            copy: _copy,
            recessed: true,
            quietLoading: !_showSyncPulse,
            pulseAnimation:
                _state.status == WaterStatus.loading && _showSyncPulse
                ? _pulseController
                : null,
            shimmerAnimation: _pendingAction == 'acquire'
                ? _shimmerController
                : null,
            ending: _pendingAction == 'end',
            animateDigits: _animateDigits,
            decodeSeq: _decodeSeq,
          ),
          const SizedBox(height: 18),
          _buildActions(context),
          const SizedBox(height: 14),
          Text(
            '水机输入 6 位码后按 # 确认',
            textAlign: TextAlign.center,
            style: TextStyle(color: wc.footer, fontSize: 12),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(BuildContext context, WarmMorphScope? morphScope) {
    final wc = _WaterColors.of(context);
    final reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final showMenuButton = _mode == _WaterCardMode.code;

    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 22, 20, 16),
      child: SizedBox(
        height: 30,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: WarmMorphHeaderSlot(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    SizedBox.square(
                      key: morphScope?.headerIconKey,
                      dimension: 24,
                      child: FittedBox(
                        fit: BoxFit.contain,
                        child: _waterDropBadge(context),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Flexible(
                      child: Text(
                        '用水码',
                        key: morphScope?.headerTitleKey,
                        style: _waterHeaderTitleStyle(context),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            IgnorePointer(
              ignoring: !showMenuButton,
              child: AnimatedOpacity(
                opacity: showMenuButton ? 1.0 : 0.0,
                duration: reduced
                    ? Duration.zero
                    : const Duration(milliseconds: 200),
                child: WarmMorphBodySlot(
                  child: Semantics(
                    button: true,
                    label: '更多',
                    child: PaperPressable(
                      weight: PressWeight.light,
                      borderRadius: BorderRadius.circular(12),
                      onTap: () {
                        _controller.menuOpen.value =
                            !_controller.menuOpen.value;
                      },
                      child: SizedBox(
                        key: const ValueKey('water-more-button'),
                        width: 34,
                        height: 30,
                        child: Center(
                          child: Icon(
                            CupertinoIcons.ellipsis,
                            color: wc.sub,
                            size: 22,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_controller.isDisposed) return const SizedBox.shrink();
    final wc = _WaterColors.of(context);
    final reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final morphScope = WarmMorphScope.maybeOf(context);
    final shouldDecorateSurface = morphScope?.decorateSurface ?? true;
    final managesHeight = morphScope?.managesHeight ?? false;

    final Widget switcher = AnimatedSwitcher(
      duration: reduced ? Duration.zero : const Duration(milliseconds: 240),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      layoutBuilder: (currentChild, previousChildren) => Stack(
        alignment: Alignment.topCenter,
        children: [...previousChildren, ?currentChild],
      ),
      child: _mode == _WaterCardMode.setup
          ? _WaterEntryForm(
              key: ValueKey('water-unified-setup-$_editingFromCode'),
              editing: _editingFromCode,
              onSaved: _onSetupSaved,
              onCleared: _onSetupCleared,
            )
          : _buildCodeBody(context),
    );

    final Widget body = managesHeight || reduced
        ? switcher
        : AnimatedSize(
            duration: const Duration(milliseconds: 280),
            curve: const Cubic(0.22, 1.0, 0.36, 1.0),
            alignment: Alignment.topCenter,
            child: switcher,
          );

    final content = ValueListenableBuilder<bool>(
      valueListenable: _controller.menuOpen,
      builder: (_, menuOpen, child) => PopScope(
        canPop:
            !menuOpen && !(_mode == _WaterCardMode.setup && _editingFromCode),
        onPopInvokedWithResult: (popped, _) {
          if (popped) return;
          if (menuOpen) {
            _controller.menuOpen.value = false;
          } else if (_mode == _WaterCardMode.setup && _editingFromCode) {
            _returnToCodeFromEdit();
          }
        },
        child: child!,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildHeader(context, morphScope),
          Flexible(child: WarmMorphBodySlot(child: body)),
        ],
      ),
    );

    if (!shouldDecorateSurface) {
      return GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
        child: Material(type: MaterialType.transparency, child: content),
      );
    }

    return _waterFloatingSurface(context, wc, content);
  }
}

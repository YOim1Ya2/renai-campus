part of 'water_code_page.dart';

enum _EntryResult { saved, cleared }

/// Origin geometry and visual snapshot used to drive the iOS/OriginOS-style
/// Container Transform transition for the water-code entry dialog.
class WaterCodeMorphOrigin {
  const WaterCodeMorphOrigin({
    required this.sourceRect,
    this.sourceRadius = 22.0,
    this.sourcePreview,
    this.sourceSurfaceColor,
    this.sourceBorderSide,
    this.sourceShadow,
    this.onMorphingChanged,
  });

  final Rect sourceRect;
  final double sourceRadius;
  final Widget? sourcePreview;
  final Color? sourceSurfaceColor;
  final BorderSide? sourceBorderSide;
  final BoxShadow? sourceShadow;
  final ValueChanged<bool>? onMorphingChanged;

  bool get hasValidRect =>
      sourceRect.isFinite &&
      sourceRect.width > 1.0 &&
      sourceRect.height > 1.0;

  WaterCodeMorphOrigin copyWith({
    ValueChanged<bool>? onMorphingChanged,
  }) => WaterCodeMorphOrigin(
    sourceRect: sourceRect,
    sourceRadius: sourceRadius,
    sourcePreview: sourcePreview,
    sourceSurfaceColor: sourceSurfaceColor,
    sourceBorderSide: sourceBorderSide,
    sourceShadow: sourceShadow,
    onMorphingChanged: onMorphingChanged ?? this.onMorphingChanged,
  );
}

Future<_EntryResult?> _entry(
  BuildContext context, {
  bool editing = false,
  WaterCodeMorphOrigin? origin,
}) {
  final reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
  return Navigator.of(context, rootNavigator: true).push<_EntryResult>(
    _WaterCodeEntryRoute(
      editing: editing,
      disableMotion: reduced,
      origin: origin,
    ),
  );
}

class _WaterCodeEntryRoute extends PopupRoute<_EntryResult> {
  _WaterCodeEntryRoute({
    required this.editing,
    required this.disableMotion,
    this.origin,
  });

  static const _openDuration = Duration(milliseconds: 340);
  static const _closeDuration = Duration(milliseconds: 270);
  static const _fallbackOpenDuration = Duration(milliseconds: 200);
  static const _fallbackCloseDuration = Duration(milliseconds: 180);
  static const _openCurve = Cubic(0.22, 1.0, 0.36, 1.0);
  static const _closeCurve = Cubic(0.32, 0.0, 0.24, 1.0);

  final bool editing;
  final bool disableMotion;
  final WaterCodeMorphOrigin? origin;

  bool _morphHidden = false;
  bool _morphReleased = false;
  AnimationStatus? _lastStatus;
  double _lastCurvedT = 0.0;
  double _reverseStartRawT = 1.0;
  double _reverseStartCurvedT = 1.0;

  bool get _useMorph =>
      !disableMotion && origin != null && origin!.hasValidRect;

  @override
  bool get opaque => false;

  @override
  bool get barrierDismissible => true;

  @override
  Color? get barrierColor => Colors.transparent;

  @override
  String? get barrierLabel => '关闭用水码链接输入';

  @override
  Duration get transitionDuration => disableMotion
      ? Duration.zero
      : (_useMorph ? _openDuration : _fallbackOpenDuration);

  @override
  Duration get reverseTransitionDuration => disableMotion
      ? Duration.zero
      : (_useMorph ? _closeDuration : _fallbackCloseDuration);

  @override
  TickerFuture didPush() {
    if (_useMorph && !_morphHidden) {
      _morphHidden = true;
      origin!.onMorphingChanged?.call(true);
    }
    animation?.addStatusListener(_handleAnimationStatus);
    return super.didPush();
  }

  void _handleAnimationStatus(AnimationStatus status) {
    if (status == AnimationStatus.reverse &&
        _lastStatus != AnimationStatus.reverse) {
      final rawT = (animation?.value ?? 1.0).clamp(0.0, 1.0);
      _reverseStartRawT = rawT > 0.001 ? rawT : 1.0;
      _reverseStartCurvedT = _lastStatus == AnimationStatus.completed
          ? 1.0
          : _lastCurvedT;
    }
    _lastStatus = status;
    if (status == AnimationStatus.dismissed) {
      _releaseMorphOrigin();
    }
  }

  void _releaseMorphOrigin() {
    if (_morphHidden && !_morphReleased) {
      _morphReleased = true;
      origin?.onMorphingChanged?.call(false);
    }
  }

  @override
  void dispose() {
    animation?.removeStatusListener(_handleAnimationStatus);
    _releaseMorphOrigin();
    super.dispose();
  }

  double _resolveCurvedProgress(Animation<double> animation) {
    final rawT = animation.value.clamp(0.0, 1.0);
    if (animation.status == AnimationStatus.reverse) {
      final span = _reverseStartRawT > 0.001 ? _reverseStartRawT : 1.0;
      final closeElapsed = ((span - rawT) / span).clamp(0.0, 1.0);
      final curved =
          (_reverseStartCurvedT * (1.0 - _closeCurve.transform(closeElapsed)))
              .clamp(0.0, 1.0);
      _lastCurvedT = curved;
      return curved;
    }
    final curved = _openCurve.transform(rawT).clamp(0.0, 1.0);
    _lastCurvedT = curved;
    return curved;
  }

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    return Semantics(
      container: true,
      scopesRoute: true,
      explicitChildNodes: true,
      namesRoute: true,
      label: '用水码',
      child: WaterCodeEntrySheet(
        editing: editing,
        decorateSurface: !_useMorph,
      ),
    );
  }

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final effectiveDisableMotion =
        disableMotion || (MediaQuery.maybeDisableAnimationsOf(context) ?? false);
    final activeOrigin = !effectiveDisableMotion && _useMorph ? origin : null;
    // Strip bottom viewInsets and restore viewPadding.bottom so the
    // floating card stays rock-solid above the keyboard with zero
    // displacement or relayout.
    return _WaterRemoveBottomInsets(
      child: _WaterEntryTransitionStage(
        animation: animation,
        disableMotion: effectiveDisableMotion,
        origin: activeOrigin,
        editing: editing,
        onBackdropTap: () {
          if (isCurrent) {
            Navigator.of(context).pop();
          }
        },
        curvedProgressResolver: _resolveCurvedProgress,
        child: child,
      ),
    );
  }
}

class _WaterEntryTransitionStage extends StatefulWidget {
  const _WaterEntryTransitionStage({
    required this.animation,
    required this.disableMotion,
    required this.origin,
    required this.editing,
    required this.onBackdropTap,
    required this.curvedProgressResolver,
    required this.child,
  });

  final Animation<double> animation;
  final bool disableMotion;
  final WaterCodeMorphOrigin? origin;
  final bool editing;
  final VoidCallback onBackdropTap;
  final double Function(Animation<double>) curvedProgressResolver;
  final Widget child;

  @override
  State<_WaterEntryTransitionStage> createState() =>
      _WaterEntryTransitionStageState();
}

class _WaterEntryTransitionStageState
    extends State<_WaterEntryTransitionStage> {
  double? _lockedBaseHeight;
  double? _measuredHeight;
  double? _fallbackLockedTop;
  Size? _lastScreenSize;
  double? _lastTopSafe;
  double? _lastBottomSafe;

  void _onContentSizeChanged(Size size) {
    final h = size.height;
    if (h <= 0 || !h.isFinite) return;
    final needsBase = _lockedBaseHeight == null;
    final heightChanged =
        _measuredHeight == null || (h - _measuredHeight!).abs() > 0.5;
    if (!needsBase && !heightChanged) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() {
        _lockedBaseHeight ??= h;
        _measuredHeight = h;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final screenSize = MediaQuery.sizeOf(context);
    final viewPadding = MediaQuery.viewPaddingOf(context);
    if (_lastScreenSize != screenSize ||
        _lastTopSafe != viewPadding.top ||
        _lastBottomSafe != viewPadding.bottom) {
      _lastScreenSize = screenSize;
      _lastTopSafe = viewPadding.top;
      _lastBottomSafe = viewPadding.bottom;
      _lockedBaseHeight = null;
      _fallbackLockedTop = null;
    }

    final maxAllowedWidth = max(0.0, screenSize.width - 40.0);
    final targetWidth = min(400.0, maxAllowedWidth);

    final origin = widget.origin;
    if (origin == null) {
      final double t;
      if (widget.disableMotion) {
        t = 1.0;
      } else if (widget.animation.status == AnimationStatus.reverse) {
        t = Curves.easeInCubic.transform(widget.animation.value);
      } else {
        t = Curves.easeOutCubic.transform(widget.animation.value);
      }
      final scale = widget.disableMotion ? 1.0 : 0.94 + 0.06 * t;
      final opacity = widget.disableMotion ? 1.0 : t.clamp(0.0, 1.0);
      return Stack(
        children: [
          Positioned.fill(
            child: WarmGlassBackdrop(
              progress: t,
              skipBlur: true,
              onTap: widget.onBackdropTap,
            ),
          ),
          CustomSingleChildLayout(
            delegate: _GoldenCardLayoutDelegate(
              targetWidth: targetWidth,
              topSafe: viewPadding.top,
              bottomSafe: viewPadding.bottom,
              lockedTop: _fallbackLockedTop,
              onFirstTop: (top) => _fallbackLockedTop ??= top,
            ),
            child: Opacity(
              opacity: opacity,
              child: Transform.scale(
                scale: scale,
                child: widget.child,
              ),
            ),
          ),
        ],
      );
    }

    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final estimatedBase =
        (widget.editing ? 394.0 : 344.0) *
        (1.0 + max(0.0, textScale - 1.0) * 0.45);
    final minTop = viewPadding.top + 76.0;
    final maxTop = viewPadding.top + 150.0;
    final baseHeight = _lockedBaseHeight ?? _measuredHeight ?? estimatedBase;
    final targetTop = ((screenSize.height - baseHeight) * 0.34).clamp(
      minTop,
      maxTop,
    );
    final maxCardHeight =
        (screenSize.height - targetTop - viewPadding.bottom - 16.0).clamp(
          180.0,
          screenSize.height,
        );
    final targetHeight = (_measuredHeight ?? baseHeight).clamp(
      120.0,
      maxCardHeight,
    );
    final targetLeft = (screenSize.width - targetWidth) / 2.0;
    final targetRect = Rect.fromLTWH(
      targetLeft,
      targetTop,
      targetWidth,
      targetHeight,
    );

    final rawT = widget.animation.value.clamp(0.0, 1.0);
    final curvedT = widget.curvedProgressResolver(widget.animation);
    final sourceRect = origin.sourceRect;
    final currentRect = Rect.lerp(sourceRect, targetRect, curvedT)!;

    final currentRadius = lerpDouble(
      origin.sourceRadius,
      WarmGlassTokens.topRadius,
      curvedT,
    )!;
    final borderRadius = BorderRadius.circular(currentRadius);

    final wc = _WaterColors.of(context);
    final reducedGlass = ReducedGlassScope.of(context);
    final colors = Theme.of(context).colorScheme;
    final targetFill = reducedGlass
        ? (wc.dark ? const Color(0xF51F1F1D) : const Color(0xF7FCFBF8))
        : (wc.dark
              ? WarmGlassTokens.keyboardDarkSurface
              : WarmGlassTokens.keyboardLightSurface);
    final sourceFill =
        origin.sourceSurfaceColor ??
        (wc.dark ? colors.surfaceContainerLowest : const Color(0xFFFAF8F3));
    final currentFill = Color.lerp(sourceFill, targetFill, curvedT)!;

    final targetSide = BorderSide(
      color: wc.dark ? const Color(0x1FFFFFFF) : const Color(0xCCFFFFFF),
      width: 0.8,
    );
    final sourceSide =
        origin.sourceBorderSide ??
        BorderSide(
          color: wc.dark ? const Color(0x1AFFFFFF) : const Color(0x12181816),
          width: 0.8,
        );
    final currentSide = BorderSide.lerp(sourceSide, targetSide, curvedT);

    final targetShadow = BoxShadow(
      color: wc.dark ? const Color(0x4D000000) : const Color(0x1A181816),
      blurRadius: 28,
      offset: const Offset(0, 12),
    );
    final sourceShadow =
        origin.sourceShadow ??
        BoxShadow(
          color: wc.dark ? Colors.transparent : const Color(0x08181816),
          blurRadius: wc.dark ? 0 : 8,
          offset: wc.dark ? Offset.zero : const Offset(0, 2),
        );
    final currentShadow = BoxShadow.lerp(sourceShadow, targetShadow, curvedT)!;

    // Two-phase zero-reflow crossfade:
    // 1) Source tile snapshot fades out across t in [0.00, 0.30] (reverses on close).
    // 2) Form content scales 0.92 -> 1.0 and fades 0 -> 1 across t in [0.22, 0.78].
    final sourceFadeRaw = (rawT / 0.30).clamp(0.0, 1.0);
    final sourceOpacity = (1.0 - Curves.easeOut.transform(sourceFadeRaw)).clamp(
      0.0,
      1.0,
    );
    final formPhaseRaw = ((rawT - 0.22) / (0.78 - 0.22)).clamp(0.0, 1.0);
    final formCurve = Curves.easeOut.transform(formPhaseRaw);
    final formOpacity = formCurve.clamp(0.0, 1.0);
    final formScale = 0.92 + 0.08 * formCurve;

    final baseShape = RoundedSuperellipseBorder(borderRadius: borderRadius);
    final rimShape = RoundedSuperellipseBorder(
      borderRadius: borderRadius,
      side: currentSide,
    );
    final isReversing = widget.animation.status == AnimationStatus.reverse;

    return Stack(
      children: [
        Positioned.fill(
          child: WarmGlassBackdrop(
            progress: curvedT,
            skipBlur: true,
            onTap: widget.onBackdropTap,
          ),
        ),
        Positioned.fromRect(
          rect: currentRect,
          child: DecoratedBox(
            key: const ValueKey('water-morph-container'),
            decoration: ShapeDecoration(
              color: currentFill,
              shape: baseShape,
              shadows: [currentShadow],
            ),
            child: DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: ShapeDecoration(shape: rimShape),
              child: ClipPath(
                clipper: ShapeBorderClipper(shape: baseShape),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    IgnorePointer(
                      ignoring: isReversing || formOpacity < 0.5,
                      child: Opacity(
                        opacity: formOpacity,
                        child: Transform.scale(
                          scale: formScale,
                          alignment: Alignment.topCenter,
                          child: OverflowBox(
                            alignment: Alignment.topCenter,
                            minWidth: targetWidth,
                            maxWidth: targetWidth,
                            minHeight: 0,
                            maxHeight: maxCardHeight,
                            child: RepaintBoundary(
                              child: _MeasureSize(
                                onChange: _onContentSizeChanged,
                                child: widget.child,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (origin.sourcePreview != null && sourceOpacity > 0.001)
                      IgnorePointer(
                        child: ExcludeSemantics(
                          child: Opacity(
                            opacity: sourceOpacity,
                            child: OverflowBox(
                              alignment: Alignment.topLeft,
                              minWidth: sourceRect.width,
                              maxWidth: sourceRect.width,
                              minHeight: sourceRect.height,
                              maxHeight: sourceRect.height,
                              child: Material(
                                type: MaterialType.transparency,
                                child: origin.sourcePreview!,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _GoldenCardLayoutDelegate extends SingleChildLayoutDelegate {
  _GoldenCardLayoutDelegate({
    required this.targetWidth,
    required this.topSafe,
    required this.bottomSafe,
    required this.lockedTop,
    required this.onFirstTop,
  });

  final double targetWidth;
  final double topSafe;
  final double bottomSafe;
  final double? lockedTop;
  final ValueChanged<double> onFirstTop;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    final effectiveTop = lockedTop ?? (topSafe + 76.0);
    final maxCardHeight =
        (constraints.maxHeight - effectiveTop - bottomSafe - 16.0).clamp(
          180.0,
          constraints.maxHeight,
        );
    return BoxConstraints(
      minWidth: targetWidth,
      maxWidth: targetWidth,
      minHeight: 0,
      maxHeight: maxCardHeight,
    );
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final top =
        lockedTop ??
        ((size.height - childSize.height) * 0.34).clamp(
          topSafe + 76.0,
          topSafe + 150.0,
        );
    onFirstTop(top);
    final left = (size.width - childSize.width) / 2.0;
    return Offset(left, top);
  }

  @override
  bool shouldRelayout(_GoldenCardLayoutDelegate oldDelegate) =>
      targetWidth != oldDelegate.targetWidth ||
      topSafe != oldDelegate.topSafe ||
      bottomSafe != oldDelegate.bottomSafe ||
      lockedTop != oldDelegate.lockedTop;
}

class _MeasureSize extends SingleChildRenderObjectWidget {
  const _MeasureSize({
    required this.onChange,
    required super.child,
  });

  final ValueChanged<Size> onChange;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderMeasureSize(onChange);

  @override
  void updateRenderObject(
    BuildContext context,
    covariant _RenderMeasureSize renderObject,
  ) {
    renderObject.onChange = onChange;
  }
}

class _RenderMeasureSize extends RenderProxyBox {
  _RenderMeasureSize(this.onChange);

  ValueChanged<Size> onChange;
  Size? _lastSize;

  @override
  void performLayout() {
    super.performLayout();
    final newSize = child?.size ?? size;
    if (_lastSize != newSize) {
      _lastSize = newSize;
      onChange(newSize);
    }
  }
}

class _WaterRemoveBottomInsets extends StatelessWidget {
  const _WaterRemoveBottomInsets({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final data = MediaQuery.of(context);
    return MediaQuery(
      data: data.copyWith(
        viewInsets: data.viewInsets.copyWith(bottom: 0),
        padding: data.padding.copyWith(bottom: data.viewPadding.bottom),
      ),
      child: child,
    );
  }
}

class WaterCodeEntrySheet extends StatefulWidget {
  const WaterCodeEntrySheet({
    super.key,
    this.editing = false,
    this.decorateSurface = true,
  });

  final bool editing;
  final bool decorateSurface;

  @override
  State<WaterCodeEntrySheet> createState() => _WaterCodeEntrySheetState();
}

class _WaterCodeEntrySheetState extends State<WaterCodeEntrySheet>
    with WidgetsBindingObserver {
  final _controller = TextEditingController();
  final _pasteFocus = FocusNode(canRequestFocus: false, skipTraversal: true);
  final _assist = const AssistBridge();
  bool _busy = false;
  bool _waitingSettings = false;
  bool _waitingCapture = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pasteFocus.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    if (_waitingSettings) {
      _waitingSettings = false;
      _refreshAssistStatus();
      return;
    }
    if (_waitingCapture) {
      _waitingCapture = false;
      _consumeCapturedLink();
    }
  }

  Future<void> _refreshAssistStatus() async {
    try {
      final status = await _assist.getStatus();
      if (!mounted) return;
      if (status.accessibilityEnabled && status.serviceConnected) {
        setState(() => _error = null);
      } else {
        setState(
          () => _error = status.accessibilityEnabled
              ? '无障碍服务未连接，请在设置中重新开启'
              : '尚未开启无障碍服务',
        );
      }
    } on AssistException catch (e) {
      if (mounted) setState(() => _error = e.message);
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
      if (result.saved) {
        Navigator.pop(context, _EntryResult.saved);
        return;
      }
      final msg = waterLinkCaptureMessage(result);
      if (msg != null) setState(() => _error = msg);
    } on AssistException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _startCapture() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final status = await _assist.getStatus();
      if (!mounted) return;
      if (!status.accessibilityEnabled || !status.serviceConnected) {
        _waitingSettings = true;
        final opened = await _assist.openAccessibilitySettings();
        if (!mounted) return;
        setState(() {
          _busy = false;
          _error = opened
              ? (status.accessibilityEnabled
                    ? '无障碍服务未连接，请在系统设置中重新开启'
                    : '请开启无障碍服务后返回重试')
              : '无法打开系统无障碍设置';
        });
        return;
      }
      final started = await _assist.startWaterLinkCapture();
      if (!mounted) return;
      if (started.status == 'started') {
        _waitingCapture = true;
        setState(() => _busy = false);
        return;
      }
      if (started.status == 'accessibility_required' ||
          started.status == 'service_disconnected') {
        _waitingSettings = true;
        await _assist.openAccessibilitySettings();
      }
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = waterLinkStartErrorMessage(started.status);
      });
    } on AssistException catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e.message;
        });
      }
    }
  }

  Future<void> _paste() async {
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      if (!mounted) return;
      final text = data?.text?.trim() ?? '';
      _controller.value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      );
      setState(() => _error = text.isEmpty ? '剪贴板中没有链接' : null);
    } on PlatformException {
      if (mounted) setState(() => _error = '请手动粘贴链接');
    }
  }

  Future<void> _submit({bool clear = false}) async {
    if (_busy) return;
    if (!clear && !isWaterUrl(_controller.text)) {
      setState(() => _error = '请输入有效的 HTTP 或 HTTPS 链接');
      return;
    }
    setState(() => _busy = true);
    final ok = clear
        ? await WaterCodeBridge.clearUrl()
        : await WaterCodeBridge.saveUrl(_controller.text);
    if (!mounted) return;
    if (ok) {
      Navigator.pop(context, clear ? _EntryResult.cleared : _EntryResult.saved);
    } else {
      setState(() {
        _busy = false;
        _error = clear ? '清除失败，请重试' : '保存失败，请重试';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final wc = _WaterColors.of(context);
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        // No drag handle on floating card; title stays fixed outside
        // SingleChildScrollView as an overflow-only fallback.
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 18),
          child: Text(
            '用水码',
            style: TextStyle(
              color: wc.ink,
              fontWeight: FontWeight.w700,
              fontSize: 22,
            ),
          ),
        ),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                DecoratedBox(
                  decoration: ShapeDecoration(
                    color: wc.groove,
                    shape: RoundedSuperellipseBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: wc.dark
                          ? const BorderSide(
                              color: Color(0x14FFFFFF),
                              width: 0.8,
                            )
                          : BorderSide.none,
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _controller,
                          keyboardType: TextInputType.url,
                          autocorrect: false,
                          enableSuggestions: false,
                          enableIMEPersonalizedLearning: false,
                          scrollPadding: const EdgeInsets.only(bottom: 12),
                          style: TextStyle(color: wc.ink, fontSize: 15),
                          onChanged: (_) {
                            if (_error != null) {
                              setState(() => _error = null);
                            }
                          },
                          onSubmitted: (_) => _submit(),
                          decoration: InputDecoration(
                            filled: false,
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 16,
                            ),
                            hintText: '粘贴水控链接',
                            hintStyle: TextStyle(color: wc.soft),
                          ),
                        ),
                      ),
                      TextButton(
                        focusNode: _pasteFocus,
                        onPressed: _paste,
                        child: Text(
                          '粘贴',
                          style: TextStyle(color: wc.accent),
                        ),
                      ),
                    ],
                  ),
                ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      _error!,
                      style: TextStyle(color: wc.warning, fontSize: 13),
                    ),
                  ),
                const SizedBox(height: 20),
                _button(context, '保存并打开', _busy ? null : _submit),
                const SizedBox(height: 10),
                _button(context, '去易校园获取', () async {
                  if (!await _launchCampus() && mounted) {
                    setState(() => _error = '暂时无法打开易校园');
                  }
                }, secondary: true),
                const SizedBox(height: 10),
                _button(
                  context,
                  '无障碍一键获取',
                  _busy ? null : _startCapture,
                  secondary: true,
                ),
                if (widget.editing)
                  TextButton(
                    onPressed: _busy ? null : () => _submit(clear: true),
                    child: Text(
                      '清除已存链接',
                      style: TextStyle(color: wc.sub, fontSize: 13),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );

    if (!widget.decorateSurface) {
      return GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
        child: Material(type: MaterialType.transparency, child: content),
      );
    }

    final reducedGlass = ReducedGlassScope.of(context);
    final fillColor = reducedGlass
        ? (wc.dark ? const Color(0xF51F1F1D) : const Color(0xF7FCFBF8))
        : (wc.dark
              ? WarmGlassTokens.keyboardDarkSurface
              : WarmGlassTokens.keyboardLightSurface);
    final borderRadius = BorderRadius.circular(WarmGlassTokens.topRadius);
    final baseShape = RoundedSuperellipseBorder(borderRadius: borderRadius);
    final shape = RoundedSuperellipseBorder(
      borderRadius: borderRadius,
      side: BorderSide(
        color: wc.dark ? const Color(0x1FFFFFFF) : const Color(0xCCFFFFFF),
        width: 0.8,
      ),
    );
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
      child: RepaintBoundary(
        child: Material(
          type: MaterialType.transparency,
          child: DecoratedBox(
            decoration: ShapeDecoration(
              color: fillColor,
              shape: shape,
              shadows: [
                BoxShadow(
                  color: wc.dark
                      ? const Color(0x4D000000)
                      : const Color(0x1A181816),
                  blurRadius: 28,
                  offset: const Offset(0, 12),
                ),
              ],
            ),
            child: ClipPath(
              clipper: ShapeBorderClipper(shape: baseShape),
              child: content,
            ),
          ),
        ),
      ),
    );
  }
}

part of 'home_shell.dart';

/// 考前扇形卡片视图模型（请接入项目现有考试实体）
class ExamFanCardItem {
  const ExamFanCardItem({
    required this.title,
    required this.daysLabel,
    required this.daysLeft,
    required this.timeText,
    required this.locationText,
    this.id,
    this.tag,
  });

  final String? id;
  final String title;
  final String daysLabel; // 如 "7 天后" / "今天" / "明天"
  final int daysLeft; // 最近一场剩余天数，用于顶部 07 点阵显示
  final String timeText; // 如 "12月30日 08:30 – 10:30"
  final String locationText; // 如 "第三教学楼 B204 · 18座"
  final String? tag; // 如 "期末闭卷"，为空时自动不占高度
}

enum _ReminderStage { closed, dotMatrix, rising, fanned, focused }

class ExamCountdownFanOverlay extends StatefulWidget {
  const ExamCountdownFanOverlay({
    super.key,
    required this.exams,
    required this.onDismiss,
    this.onBrowse,
    this.onViewAll,
    this.dismissalKey,
    this.speedRate = 0.8,
  });

  final List<ExamFanCardItem> exams;
  final VoidCallback? onBrowse;
  final VoidCallback? onViewAll;
  final String? dismissalKey;
  final VoidCallback onDismiss;
  final double speedRate; // 默认 0.8x 舒缓节奏（speedMult = 1.25）

  @override
  State<ExamCountdownFanOverlay> createState() =>
      _ExamCountdownFanOverlayState();
}

class _ExamCountdownFanOverlayState extends State<ExamCountdownFanOverlay>
    with TickerProviderStateMixin {
  static const Cubic _easeSoft = Cubic(0.25, 0.8, 0.25, 1.0);

  bool _reduced = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced = MediaQuery.disableAnimationsOf(context);
  }

  @override
  void didUpdateWidget(ExamCountdownFanOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    final old = oldWidget.exams;
    final next = widget.exams;
    if (next.isEmpty) {
      _activeIndex = 0;
      return;
    }
    if (_stage == _ReminderStage.closed &&
        _dotDissolving &&
        oldWidget.dismissalKey != widget.dismissalKey) {
      _enterDotMatrixStage();
      return;
    }
    if (old.isEmpty ||
        old.length != next.length ||
        List.generate(
          next.length,
          (i) => i,
        ).any((i) => old[i].id != next[i].id)) {
      final id = old.isEmpty ? null : old[_activeIndex].id;
      _activeIndex = id == null
          ? _activeIndex.clamp(0, next.length - 1)
          : math.max(0, next.indexWhere((e) => e.id == id));
      _resetPointer();
    }
  }

  double get _speedMult => 1.0 / widget.speedRate;
  Duration _scaled(int ms) => _reduced
      ? Duration.zero
      : Duration(milliseconds: (ms * _speedMult).round());

  late final AnimationController _backdropCtrl;
  late final AnimationController _dotRevealCtrl;
  late final AnimationController _shimmerCtrl;

  Timer? _shimmerTimer;
  Timer? _fanExpandTimer;

  _ReminderStage _stage = _ReminderStage.closed;
  int _activeIndex = 0;
  bool _dotPressed = false;
  bool _dotDissolving = false;

  // Pointer 拖拽与轻点精准区分（与原版 >36px 切卡 / <8px 轻点完全一致）
  int? _activePointerId;
  bool _isDragging = false;
  double _dragStartX = 0.0;
  double _dragDeltaX = 0.0;
  int? _pointerDownCardIndex;

  @override
  void initState() {
    super.initState();
    _backdropCtrl = AnimationController(vsync: this, duration: _scaled(420));
    _dotRevealCtrl = AnimationController(
      vsync: this,
      duration: Duration(
        milliseconds: (160 + (4 * 32 + 6 * 12 + 360) * _speedMult).round(),
      ),
    );
    _shimmerCtrl = AnimationController(vsync: this, duration: _scaled(1050));

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _enterDotMatrixStage();
    });
  }

  void _enterDotMatrixStage() {
    setState(() {
      _stage = _ReminderStage.dotMatrix;
      _dotDissolving = false;
      _activeIndex = 0;
    });
    if (_reduced) {
      _backdropCtrl.value = 1;
      _dotRevealCtrl.value = 1;
      _shimmerCtrl.value = 1;
      return;
    }
    _backdropCtrl.forward();
    _dotRevealCtrl.forward(from: 0);
    _shimmerTimer?.cancel();
    _shimmerTimer = Timer(_scaled(240), () {
      if (mounted && _stage == _ReminderStage.dotMatrix) {
        _shimmerCtrl.forward(from: 0);
      }
    });
  }

  @override
  void dispose() {
    _shimmerTimer?.cancel();
    _fanExpandTimer?.cancel();
    _backdropCtrl.dispose();
    _dotRevealCtrl.dispose();
    _shimmerCtrl.dispose();
    super.dispose();
  }

  void _handleDotCardTap() {
    if (_stage != _ReminderStage.dotMatrix) return;
    _shimmerTimer?.cancel();
    setState(() {
      _dotPressed = false;
      _dotDissolving = true;
      _stage = _ReminderStage.rising;
    });
    _fanExpandTimer?.cancel();
    widget.onBrowse?.call();
    if (_reduced) {
      setState(() => _stage = _ReminderStage.fanned);
      return;
    }
    _fanExpandTimer = Timer(_scaled(65), () {
      if (!mounted || _stage != _ReminderStage.rising) return;
      setState(() => _stage = _ReminderStage.fanned);
    });
  }

  void _handleCardTap(int clickedIdx) {
    if (_stage == _ReminderStage.fanned) {
      if (clickedIdx != _activeIndex) {
        setState(() => _activeIndex = clickedIdx);
      } else {
        setState(() => _stage = _ReminderStage.focused);
      }
    } else if (_stage == _ReminderStage.focused) {
      setState(() => _stage = _ReminderStage.fanned);
    }
  }

  bool _stepCard(int delta) {
    final int next = _activeIndex + delta;
    if (next < 0 || next >= widget.exams.length) return false;
    setState(() => _activeIndex = next);
    return true;
  }

  Future<void> _closeOverlay() async {
    if (_stage == _ReminderStage.closed) return;
    _resetPointer();
    final dismiss = widget.onDismiss;
    _shimmerTimer?.cancel();
    _fanExpandTimer?.cancel();
    setState(() {
      _stage = _ReminderStage.closed;
      _dotDissolving = true;
    });
    if (!_reduced) {
      try {
        await _backdropCtrl.reverse().orCancel;
      } on TickerCanceled {
        return;
      }
    }
    if (mounted) dismiss();
  }

  Future<void> _openAllExams() async {
    final onViewAll = widget.onViewAll;
    await _closeOverlay();
    onViewAll?.call();
  }

  void _onPointerDown(PointerDownEvent e) {
    if (_stage != _ReminderStage.fanned && _stage != _ReminderStage.focused) {
      return;
    }
    if (_activePointerId != null) return;
    _fanExpandTimer?.cancel();
    _activePointerId = e.pointer;
    _dragStartX = e.position.dx;
    _dragDeltaX = 0.0;
    setState(() => _isDragging = true);
  }

  void _onPointerMove(PointerMoveEvent e) {
    if (!_isDragging || e.pointer != _activePointerId) return;
    setState(() {
      _dragDeltaX = e.position.dx - _dragStartX;
    });
  }

  void _resetPointer() {
    _activePointerId = null;
    _pointerDownCardIndex = null;
    _isDragging = false;
    _dragDeltaX = 0;
  }

  void _onPointerEnd(PointerEvent e) {
    if (!_isDragging || e.pointer != _activePointerId) return;
    if (e is PointerCancelEvent) {
      setState(_resetPointer);
      return;
    }
    final double finalDelta = _dragDeltaX;
    final int tappedIdx = _pointerDownCardIndex ?? _activeIndex;
    _activePointerId = null;
    _pointerDownCardIndex = null;

    setState(() {
      _isDragging = false;
      _dragDeltaX = 0.0;
    });

    final double absDrag = finalDelta.abs();
    if (absDrag > 36.0) {
      _stepCard(finalDelta < 0 ? 1 : -1);
    } else if (absDrag < 8.0) {
      _handleCardTap(tappedIdx);
    }
  }

  _CardPose _poseForCard(int idx) {
    final int diff = idx - _activeIndex;
    final int absDiff = diff.abs();
    final double dragRot = (_dragDeltaX * 0.08).clamp(-13.0, 13.0);
    final double dragShiftX = (_dragDeltaX * 0.26).clamp(-42.0, 42.0);

    if (_stage == _ReminderStage.rising) {
      return _CardPose(
        dx: 0.0,
        dy: 34.0,
        angleDeg: 0.0,
        scale: (0.92 - absDiff * 0.02).clamp(0.76, 1.0),
        opacity: idx == _activeIndex ? 1.0 : 0.85,
      );
    }

    if (_stage == _ReminderStage.focused) {
      if (diff == 0) {
        return _CardPose(
          dx: dragShiftX,
          dy: -4.0,
          angleDeg: dragRot * 0.45,
          scale: 1.04,
          opacity: 1.0,
        );
      }
      return _CardPose(
        dx: 0.0,
        dy: absDiff * 3.0,
        angleDeg: 0.0,
        scale: (1.0 - absDiff * 0.028).clamp(0.82, 1.0),
        opacity: math.max(0.72, 0.94 - absDiff * 0.08),
      );
    }

    // fanned：围绕底部同一隐形支点（50% 165%）对称扇形展开
    if (diff == 0) {
      return _CardPose(
        dx: dragShiftX,
        dy: -8.0,
        angleDeg: dragRot,
        scale: 1.01,
        opacity: 1.0,
      );
    }
    final double sign = diff > 0 ? 1.0 : -1.0;
    final double baseAngle =
        sign *
        (absDiff == 1
            ? 8.5
            : absDiff == 2
            ? 15.5
            : 21.0);
    return _CardPose(
      dx: 0.0,
      dy: absDiff * 5.5,
      angleDeg: baseAngle + dragRot * 0.5,
      scale: (1.0 - absDiff * 0.04).clamp(0.76, 1.0),
      opacity: math.max(0.8, 1.0 - absDiff * 0.07),
    );
  }

  @override
  Widget build(BuildContext context) {
    final int nearestDays = widget.exams.isEmpty
        ? 0
        : widget.exams.first.daysLeft.clamp(0, 99);
    final bool showDotCard = _stage == _ReminderStage.dotMatrix;
    final bool showFanStage =
        _stage == _ReminderStage.rising ||
        _stage == _ReminderStage.fanned ||
        _stage == _ReminderStage.focused;

    // 按距离主卡由远到近绘制，保证主卡永远位于最上层
    final first = math.max(
      0,
      math.min(_activeIndex - 2, widget.exams.length - 5),
    );
    final List<int> paintOrder =
        List<int>.generate(math.min(5, widget.exams.length), (i) => first + i)
          ..sort((a, b) {
            final int da = (a - _activeIndex).abs();
            final int db = (b - _activeIndex).abs();
            if (da != db) return db.compareTo(da);
            return a.compareTo(b);
          });

    final dark = Theme.of(context).brightness == Brightness.dark;
    final viewSize = MediaQuery.sizeOf(context);
    final safeBottom = MediaQuery.paddingOf(context).bottom;
    final showViewAllButton =
        showFanStage && widget.onViewAll != null && viewSize.height >= 360;
    final fanBottomEdge = (viewSize.height + 216.0) / 2;
    final double viewAllTop = (fanBottomEdge + 40.0)
        .clamp(
          fanBottomEdge + 12.0,
          math.max(fanBottomEdge + 12.0, viewSize.height - safeBottom - 62.0),
        )
        .toDouble();

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (popped, result) {
        if (!popped) _closeOverlay();
      },
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.1,
        child: Material(
          color: Colors.transparent,
          child: Stack(
            alignment: Alignment.center,
            children: [
              // 柔和暗化毛玻璃遮罩
              Positioned.fill(
                child: Semantics(
                  label: '关闭考前提醒',
                  button: true,
                  child: GestureDetector(
                    key: const ValueKey('exam-dismiss'),
                    behavior: HitTestBehavior.opaque,
                    onTap: _closeOverlay,
                    child: AnimatedBuilder(
                      animation: _backdropCtrl,
                      builder: (context, _) {
                        final double t = _easeSoft.transform(
                          _backdropCtrl.value,
                        );
                        final double sigma = 8.0 * t;
                        final reducedGlass = ReducedGlassScope.of(context);
                        final scrim = ColoredBox(
                          color: dark
                              ? Color.fromRGBO(0, 0, 0, 0.56 * t)
                              : Color.fromRGBO(24, 22, 19, 0.34 * t),
                        );
                        if (sigma <= 0.01 || _reduced || reducedGlass) {
                          return scrim;
                        }
                        return BackdropFilter(
                          filter: ImageFilter.blur(
                            sigmaX: sigma,
                            sigmaY: sigma,
                          ),
                          child: scrim,
                        );
                      },
                    ),
                  ),
                ),
              ),

              // 阶段一：212×212 圆角方形液态玻璃点阵倒计时卡片
              IgnorePointer(
                ignoring: !showDotCard,
                child: Semantics(
                  label: showDotCard ? '距最近考试 $nearestDays 天，展开考试安排' : null,
                  button: showDotCard,
                  child: _DotMatrixGlassCard(
                    daysLeft: nearestDays,
                    visible: showDotCard,
                    dissolving: _dotDissolving,
                    pressed: _dotPressed,
                    speedMult: _speedMult,
                    revealAnimation: _dotRevealCtrl,
                    shimmerAnimation: _shimmerCtrl,
                    onTapDown: () => setState(() => _dotPressed = true),
                    onTapCancel: () => setState(() => _dotPressed = false),
                    onTap: _handleDotCardTap,
                  ),
                ),
              ),

              // 阶段二 & 三：同支点扇形卡片舞台
              Positioned.fill(
                child: IgnorePointer(
                  ignoring: !showFanStage,
                  child: AnimatedOpacity(
                    duration: _scaled(340),
                    curve: _easeSoft,
                    opacity: showFanStage ? 1.0 : 0.0,
                    child: Listener(
                      behavior: HitTestBehavior.deferToChild,
                      onPointerDown: _onPointerDown,
                      onPointerMove: _onPointerMove,
                      onPointerUp: _onPointerEnd,
                      onPointerCancel: _onPointerEnd,
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: paintOrder.map((idx) {
                          final _CardPose pose = _poseForCard(idx);
                          final bool isActive =
                              idx == _activeIndex &&
                              (_stage == _ReminderStage.fanned ||
                                  _stage == _ReminderStage.focused);
                          final bool isFocused =
                              isActive && _stage == _ReminderStage.focused;

                          return _AnimatedFanCardSlot(
                            key: ValueKey('exam_fan_card_$idx'),
                            targetPose: pose,
                            isDragging: _isDragging,
                            transformDuration: _scaled(520),
                            opacityDuration: _scaled(340),
                            child: Center(
                              child: SizedBox(
                                width: 264,
                                height: 216,
                                child: Listener(
                                  key: showFanStage
                                      ? ValueKey('exam-card-$idx')
                                      : null,
                                  behavior: HitTestBehavior.opaque,
                                  onPointerDown: (_) {
                                    if (_activePointerId == null) {
                                      _pointerDownCardIndex = idx;
                                    }
                                  },
                                  child: GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onTap: () {},
                                    child: Semantics(
                                      button: true,
                                      selected: isActive,
                                      onTap: () => _handleCardTap(idx),
                                      child: _WarmPaperExamCard(
                                        exam: widget.exams[idx],
                                        index: idx,
                                        total: widget.exams.length,
                                        isActive: isActive,
                                        isFocused: isFocused,
                                        shadowDuration: _scaled(420),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  ),
                ),
              ),

              if (showViewAllButton)
                Positioned(
                  top: viewAllTop,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: AnimatedOpacity(
                      duration: _scaled(280),
                      curve: _easeSoft,
                      opacity: showFanStage ? 1.0 : 0.0,
                      child: _ViewAllExamsPill(
                        key: const ValueKey('exam-view-all'),
                        dark: dark,
                        onTap: _openAllExams,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CardPose {
  const _CardPose({
    required this.dx,
    required this.dy,
    required this.angleDeg,
    required this.scale,
    required this.opacity,
  });

  final double dx;
  final double dy;
  final double angleDeg;
  final double scale;
  final double opacity;

  static _CardPose lerp(_CardPose a, _CardPose b, double t, double opacityT) {
    return _CardPose(
      dx: lerpDouble(a.dx, b.dx, t)!,
      dy: lerpDouble(a.dy, b.dy, t)!,
      angleDeg: lerpDouble(a.angleDeg, b.angleDeg, t)!,
      scale: lerpDouble(a.scale, b.scale, t)!,
      opacity: lerpDouble(a.opacity, b.opacity, opacityT)!.clamp(0.0, 1.0),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is _CardPose &&
      dx == other.dx &&
      dy == other.dy &&
      angleDeg == other.angleDeg &&
      scale == other.scale &&
      opacity == other.opacity;

  @override
  int get hashCode => Object.hash(dx, dy, angleDeg, scale, opacity);
}

/// 单卡同支点 GPU 变换层：对应 CSS `transform-origin: 50% 165%` -> `Alignment(0.0, 2.3)`
class _AnimatedFanCardSlot extends StatefulWidget {
  const _AnimatedFanCardSlot({
    super.key,
    required this.targetPose,
    required this.isDragging,
    required this.transformDuration,
    required this.opacityDuration,
    required this.child,
  });

  final _CardPose targetPose;
  final bool isDragging;
  final Duration transformDuration;
  final Duration opacityDuration;
  final Widget child;

  @override
  State<_AnimatedFanCardSlot> createState() => _AnimatedFanCardSlotState();
}

class _AnimatedFanCardSlotState extends State<_AnimatedFanCardSlot>
    with SingleTickerProviderStateMixin {
  static const Cubic _easeSmooth = Cubic(0.22, 1.0, 0.36, 1.0);
  static const Cubic _easeSoft = Cubic(0.25, 0.8, 0.25, 1.0);

  late final AnimationController _ctrl;
  late _CardPose _fromPose;
  late _CardPose _currentPose;

  @override
  void initState() {
    super.initState();
    _fromPose = widget.targetPose;
    _currentPose = widget.targetPose;
    _ctrl = AnimationController(vsync: this, duration: widget.transformDuration)
      ..addListener(_onTick);
  }

  void _onTick() {
    final double raw = _ctrl.value;
    final double t = _easeSmooth.transform(raw);
    final double ratio =
        widget.transformDuration.inMilliseconds /
        math.max(1, widget.opacityDuration.inMilliseconds);
    final double opacityT = _easeSoft.transform((raw * ratio).clamp(0.0, 1.0));
    setState(() {
      _currentPose = _CardPose.lerp(_fromPose, widget.targetPose, t, opacityT);
    });
  }

  @override
  void didUpdateWidget(covariant _AnimatedFanCardSlot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.transformDuration != oldWidget.transformDuration) {
      _ctrl.duration = widget.transformDuration;
    }
    if (widget.isDragging || widget.transformDuration == Duration.zero) {
      if (_ctrl.isAnimating) _ctrl.stop();
      _fromPose = widget.targetPose;
      _currentPose = widget.targetPose;
      return;
    }
    if (widget.targetPose != oldWidget.targetPose ||
        (oldWidget.isDragging && !widget.isDragging)) {
      _fromPose = _currentPose;
      _ctrl.forward(from: 0.0);
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final Matrix4 matrix =
        Matrix4.translationValues(_currentPose.dx, _currentPose.dy, 0.0)
          ..multiply(Matrix4.rotationZ(_currentPose.angleDeg * math.pi / 180.0))
          ..multiply(
            Matrix4.diagonal3Values(
              _currentPose.scale,
              _currentPose.scale,
              1.0,
            ),
          );

    return Positioned.fill(
      child: RepaintBoundary(
        child: LayoutBuilder(
          builder: (context, bounds) => Transform(
            // Full-screen hit testing includes exposed side cards. Compensate
            // for the extra height so the pivot stays relative to the 216px card.
            origin: Offset(0, 1.15 * (216 - bounds.maxHeight)),
            // 精准等价 CSS transform-origin: 50% 165%
            alignment: const Alignment(0.0, 2.3),
            transform: matrix,
            child: Opacity(opacity: _currentPose.opacity, child: widget.child),
          ),
        ),
      ),
    );
  }
}

class _DotMatrixGlassCard extends StatelessWidget {
  const _DotMatrixGlassCard({
    required this.daysLeft,
    required this.visible,
    required this.dissolving,
    required this.pressed,
    required this.speedMult,
    required this.revealAnimation,
    required this.shimmerAnimation,
    required this.onTapDown,
    required this.onTapCancel,
    required this.onTap,
  });

  final int daysLeft;
  final bool visible;
  final bool dissolving;
  final bool pressed;
  final double speedMult;
  final Animation<double> revealAnimation;
  final Animation<double> shimmerAnimation;
  final VoidCallback onTapDown;
  final VoidCallback onTapCancel;
  final VoidCallback onTap;

  static const Cubic _easeSmooth = Cubic(0.22, 1.0, 0.36, 1.0);
  static const Cubic _easeSoft = Cubic(0.25, 0.8, 0.25, 1.0);

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final reduced = MediaQuery.disableAnimationsOf(context);
    final Duration transformDuration = reduced
        ? Duration.zero
        : Duration(milliseconds: (480 * speedMult).round());
    final Duration opacityDuration = reduced
        ? Duration.zero
        : Duration(milliseconds: (380 * speedMult).round());

    final double dy = visible ? 0.0 : (dissolving ? -10.0 : 16.0);
    final double scale = visible
        ? (pressed ? 0.96 : 1.0)
        : (dissolving ? 0.88 : 0.92);

    final inkColor = dark ? const Color(0xFFF5F4EF) : const Color(0xFF1B1A18);
    final cardBg = dark
        ? const Color(0xE01F1F1D)
        : const Color.fromRGBO(253, 251, 247, 0.88);
    final borderColor = dark
        ? const Color(0x1AFFFFFF)
        : const Color.fromRGBO(255, 255, 255, 0.92);
    final rimColor = dark
        ? const Color(0x28FFFFFF)
        : const Color.fromRGBO(255, 255, 255, 0.96);

    return AnimatedOpacity(
      duration: opacityDuration,
      curve: _easeSoft,
      opacity: visible ? 1.0 : 0.0,
      child: AnimatedContainer(
        duration: pressed && !reduced
            ? const Duration(milliseconds: 120)
            : transformDuration,
        curve: _easeSmooth,
        transformAlignment: Alignment.center,
        transform: Matrix4.translationValues(0.0, dy, 0.0)
          ..multiply(Matrix4.diagonal3Values(scale, scale, 1.0)),
        child: GestureDetector(
          key: visible ? const ValueKey('exam-dots') : null,
          onTapDown: (_) => onTapDown(),
          onTapCancel: onTapCancel,
          onTap: onTap,
          child: RepaintBoundary(
            child: Container(
              width: 212,
              height: 212,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(36),
                boxShadow: dark
                    ? const [
                        BoxShadow(
                          color: Color(0x52000000),
                          blurRadius: 36,
                          spreadRadius: -8,
                          offset: Offset(0, 18),
                        ),
                      ]
                    : const [
                        BoxShadow(
                          color: Color.fromRGBO(24, 22, 19, 0.22),
                          blurRadius: 56,
                          spreadRadius: -14,
                          offset: Offset(0, 26),
                        ),
                        BoxShadow(
                          color: Color.fromRGBO(24, 22, 19, 0.06),
                          blurRadius: 16,
                          offset: Offset(0, 6),
                        ),
                      ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(36),
                child: Builder(
                  builder: (context) {
                    final reducedGlass = ReducedGlassScope.of(context);
                    final body = Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(36),
                        color: reducedGlass
                            ? (dark
                                  ? const Color(0xF51F1F1D)
                                  : const Color(0xF5FCFBF8))
                            : cardBg,
                        border: Border.all(
                          color: borderColor,
                          width: dark ? 0.8 : 1.0,
                        ),
                      ),
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          // 顶部柔和内高光
                          Positioned(
                            top: 0,
                            left: 24,
                            right: 24,
                            child: Container(height: 1.0, color: rimColor),
                          ),

                        // 居中两位 5×7 点阵 + 「天」字 + 极轻提示
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            AnimatedBuilder(
                              animation: revealAnimation,
                              builder: (context, _) {
                                return CustomPaint(
                                  size: const Size(144, 93),
                                  painter: _TwoDigitDotMatrixPainter(
                                    digits: daysLeft
                                        .clamp(0, 99)
                                        .toString()
                                        .padLeft(2, '0'),
                                    progress: revealAnimation.value,
                                    speedMult: speedMult,
                                    dark: dark,
                                  ),
                                );
                              },
                            ),
                            const SizedBox(height: 14),
                            Text(
                              '天',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: inkColor,
                                height: 1.0,
                                letterSpacing: -0.2,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              '轻点查看',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                                color: inkColor.withValues(alpha: 0.40),
                                height: 1.1,
                                letterSpacing: 0.2,
                              ),
                            ),
                          ],
                        ),

                        // 一次性 112° 斜向微光扫过特效
                        Positioned.fill(
                          child: IgnorePointer(
                            child: AnimatedBuilder(
                              animation: shimmerAnimation,
                              builder: (context, _) {
                                if (shimmerAnimation.value <= 0.0 ||
                                    shimmerAnimation.value >= 1.0) {
                                  return const SizedBox.shrink();
                                }
                                final double t = _easeSmooth.transform(
                                  shimmerAnimation.value,
                                );
                                final double dx = lerpDouble(-245.0, 250.0, t)!;
                                return Transform.translate(
                                  offset: Offset(dx, 0),
                                  child: OverflowBox(
                                    maxWidth: 404,
                                    maxHeight: 404,
                                    child: Container(
                                      width: 404,
                                      height: 404,
                                      decoration: BoxDecoration(
                                        gradient: LinearGradient(
                                          begin: const Alignment(-1.0, -0.4),
                                          end: const Alignment(1.0, 0.4),
                                          stops: const [0.38, 0.48, 0.52, 0.62],
                                          colors: dark
                                              ? const [
                                                  Color(0x00FFFFFF),
                                                  Color(0x28FFFFFF),
                                                  Color(0x16FFF8EC),
                                                  Color(0x00FFFFFF),
                                                ]
                                              : const [
                                                  Color.fromRGBO(
                                                    255,
                                                    255,
                                                    255,
                                                    0.0,
                                                  ),
                                                  Color.fromRGBO(
                                                    255,
                                                    255,
                                                    255,
                                                    0.82,
                                                  ),
                                                  Color.fromRGBO(
                                                    255,
                                                    248,
                                                    236,
                                                    0.44,
                                                  ),
                                                  Color.fromRGBO(
                                                    255,
                                                    255,
                                                    255,
                                                    0.0,
                                                  ),
                                                ],
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                      ],
                    ),
                    );
                    if (reducedGlass) return body;
                    return BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 26, sigmaY: 26),
                      child: body,
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ViewAllExamsPill extends StatelessWidget {
  const _ViewAllExamsPill({
    super.key,
    required this.dark,
    required this.onTap,
  });

  final bool dark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fill = dark
        ? const Color(0xCC262624)
        : const Color(0xD4FCFBF8);
    final border = dark
        ? const Color(0x26FFFFFF)
        : const Color(0xE0FFFFFF);
    final fg = dark ? const Color(0xFFF5F4EF) : const Color(0xFF181816);
    return DecoratedBox(
      decoration: ShapeDecoration(
        shape: const StadiumBorder(),
        shadows: dark
            ? const [
                BoxShadow(
                  color: Color(0x3D000000),
                  blurRadius: 16,
                  offset: Offset(0, 6),
                ),
              ]
            : const [
                BoxShadow(
                  color: Color(0x18181816),
                  blurRadius: 18,
                  offset: Offset(0, 6),
                ),
              ],
      ),
      child: ClipPath(
        clipper: const ShapeBorderClipper(shape: StadiumBorder()),
        child: Builder(
          builder: (context) {
            final reducedGlass = ReducedGlassScope.of(context);
            final inner = Material(
              type: MaterialType.transparency,
              child: InkWell(
                customBorder: const StadiumBorder(),
                onTap: onTap,
                child: DecoratedBox(
                  decoration: ShapeDecoration(
                    color: reducedGlass
                        ? (dark
                              ? const Color(0xEE222220)
                              : const Color(0xF2FCFBF8))
                        : fill,
                    shape: StadiumBorder(
                      side: BorderSide(color: border, width: 0.8),
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 10,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '查看全部考试',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: fg,
                            letterSpacing: 0.1,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Icon(
                          Icons.chevron_right_rounded,
                          size: 16,
                          color: fg.withValues(alpha: 0.72),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
            if (reducedGlass) return inner;
            return BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
              child: inner,
            );
          },
        ),
      ),
    );
  }
}

class _TwoDigitDotMatrixPainter extends CustomPainter {
  _TwoDigitDotMatrixPainter({
    required this.digits,
    required this.progress,
    required this.speedMult,
    required this.dark,
  });

  final String digits;
  final double progress;
  final double speedMult;
  final bool dark;

  static const Cubic _easeSmooth = Cubic(0.22, 1.0, 0.36, 1.0);

  // dart format off
  static const Map<String, List<int>> _patterns = {
    '0': [
      0, 1, 1, 1, 0,
      1, 0, 0, 0, 1,
      1, 0, 0, 1, 1,
      1, 0, 1, 0, 1,
      1, 1, 0, 0, 1,
      1, 0, 0, 0, 1,
      0, 1, 1, 1, 0,
    ],
    '1': [
      0, 0, 1, 0, 0,
      0, 1, 1, 0, 0,
      0, 0, 1, 0, 0,
      0, 0, 1, 0, 0,
      0, 0, 1, 0, 0,
      0, 0, 1, 0, 0,
      0, 1, 1, 1, 0,
    ],
    '2': [
      0, 1, 1, 1, 0,
      1, 0, 0, 0, 1,
      0, 0, 0, 0, 1,
      0, 0, 1, 1, 0,
      0, 1, 0, 0, 0,
      1, 0, 0, 0, 0,
      1, 1, 1, 1, 1,
    ],
    '3': [
      0, 1, 1, 1, 0,
      1, 0, 0, 0, 1,
      0, 0, 0, 0, 1,
      0, 0, 1, 1, 0,
      0, 0, 0, 0, 1,
      1, 0, 0, 0, 1,
      0, 1, 1, 1, 0,
    ],
    '4': [
      0, 0, 0, 1, 0,
      0, 0, 1, 1, 0,
      0, 1, 0, 1, 0,
      1, 0, 0, 1, 0,
      1, 1, 1, 1, 1,
      0, 0, 0, 1, 0,
      0, 0, 0, 1, 0,
    ],
    '5': [
      1, 1, 1, 1, 1,
      1, 0, 0, 0, 0,
      1, 1, 1, 1, 0,
      0, 0, 0, 0, 1,
      0, 0, 0, 0, 1,
      1, 0, 0, 0, 1,
      0, 1, 1, 1, 0,
    ],
    '6': [
      0, 1, 1, 1, 0,
      1, 0, 0, 0, 0,
      1, 1, 1, 1, 0,
      1, 0, 0, 0, 1,
      1, 0, 0, 0, 1,
      1, 0, 0, 0, 1,
      0, 1, 1, 1, 0,
    ],
    '7': [
      1, 1, 1, 1, 1,
      0, 0, 0, 0, 1,
      0, 0, 0, 1, 0,
      0, 0, 1, 0, 0,
      0, 0, 1, 0, 0,
      0, 0, 1, 0, 0,
      0, 0, 1, 0, 0,
    ],
    '8': [
      0, 1, 1, 1, 0,
      1, 0, 0, 0, 1,
      1, 0, 0, 0, 1,
      0, 1, 1, 1, 0,
      1, 0, 0, 0, 1,
      1, 0, 0, 0, 1,
      0, 1, 1, 1, 0,
    ],
    '9': [
      0, 1, 1, 1, 0,
      1, 0, 0, 0, 1,
      1, 0, 0, 0, 1,
      0, 1, 1, 1, 1,
      0, 0, 0, 0, 1,
      0, 0, 0, 1, 0,
      0, 1, 1, 0, 0,
    ],
  };

  // dart format on
  @override
  void paint(Canvas canvas, Size size) {
    const double dotSize = 9.0;
    const double gap = 5.0;
    const double pitch = dotSize + gap; // 14px
    const double digitWidth = 5 * dotSize + 4 * gap; // 65px
    const double digitGap = 14.0;

    final double totalMs = 160.0 + (4 * 32 + 6 * 12 + 360) * speedMult;
    final double currentMs = progress * totalMs;
    final double animDurationMs = 360.0 * speedMult;

    final unlitColor = dark ? const Color(0x24FFFFFF) : const Color(0xFFE6E2D8);
    final litColor = dark ? const Color(0xFFF5F4EF) : const Color(0xFF1B1A18);

    for (int d = 0; d < 2; d++) {
      final String ch = d < digits.length ? digits[d] : '0';
      final List<int> pattern = _patterns[ch] ?? _patterns['0']!;
      final double offsetX = d == 0 ? 0.0 : digitWidth + digitGap;
      final double baseDelay = d == 0 ? 40.0 : 160.0;

      for (int idx = 0; idx < 35; idx++) {
        final int col = idx % 5;
        final int row = idx ~/ 5;
        final Offset center = Offset(
          offsetX + col * pitch + dotSize / 2,
          row * pitch + dotSize / 2,
        );

        final bool isLit = pattern[idx] == 1;
        double litT = 0.0;
        if (isLit) {
          final double startMs = baseDelay + (col * 32 + row * 12) * speedMult;
          final double raw = ((currentMs - startMs) / animDurationMs).clamp(
            0.0,
            1.0,
          );
          litT = _easeSmooth.transform(raw);
        }

        final double radius = (dotSize / 2) * lerpDouble(0.82, 1.0, litT)!;
        if (litT > 0.01 && !dark) {
          final Paint shadowPaint = Paint()
            ..color = Color.fromRGBO(27, 26, 24, 0.22 * litT)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5);
          canvas.drawCircle(center.translate(0, 2.0), radius, shadowPaint);
        }

        final Paint dotPaint = Paint()
          ..color = Color.lerp(unlitColor, litColor, litT)!;
        canvas.drawCircle(center, radius, dotPaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _TwoDigitDotMatrixPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.digits != digits ||
      oldDelegate.speedMult != speedMult ||
      oldDelegate.dark != dark;
}

class _WarmPaperExamCard extends StatelessWidget {
  const _WarmPaperExamCard({
    required this.exam,
    required this.index,
    required this.total,
    required this.isActive,
    required this.isFocused,
    required this.shadowDuration,
  });

  final ExamFanCardItem exam;
  final int index;
  final int total;
  final bool isActive;
  final bool isFocused;
  final Duration shadowDuration;

  static const Cubic _easeSoft = Cubic(0.25, 0.8, 0.25, 1.0);

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final String idxStr = (index + 1).toString().padLeft(2, '0');
    final String totalStr = total.toString().padLeft(2, '0');

    final Color cardBg = dark
        ? const Color(0xFF1F1F1D)
        : const Color(0xFFFDFBF7);
    final Color inkColor = dark
        ? const Color(0xFFF5F4EF)
        : const Color(0xFF1B1A18);
    final Color mutedColor = dark
        ? const Color(0xFF9E9B94)
        : const Color(0xFF9A948A);
    final Color tagColor = dark
        ? const Color(0xFFABA79F)
        : const Color(0xFF8A847A);
    final Color iconColor = dark
        ? const Color(0xFFA7A39B)
        : const Color(0xFF7A756C);
    final Color dividerColor = dark
        ? Colors.white.withValues(alpha: 0.08)
        : const Color.fromRGBO(27, 26, 24, 0.07);

    final bool urgent = exam.daysLeft <= 7;
    final Color pillBg = urgent
        ? (dark ? const Color(0xFF3A2418) : const Color(0xFFF9ECE6))
        : (dark ? const Color(0xFF332A1E) : const Color(0xFFF5EFE4));
    final Color pillFg = urgent
        ? (dark ? const Color(0xFFFDBA74) : const Color(0xFFC2410C))
        : (dark ? const Color(0xFFE5C494) : const Color(0xFF8C5E2A));

    final Color borderColor = dark
        ? (isFocused
              ? const Color(0x3DFFFFFF)
              : isActive
              ? const Color(0x2BFFFFFF)
              : const Color(0x1AFFFFFF))
        : (isFocused
              ? const Color.fromRGBO(27, 26, 24, 0.18)
              : isActive
              ? const Color.fromRGBO(27, 26, 24, 0.14)
              : const Color.fromRGBO(27, 26, 24, 0.09));

    final List<BoxShadow>? shadows = dark
        ? (isFocused
              ? const [
                  BoxShadow(
                    color: Color(0x52000000),
                    blurRadius: 28,
                    spreadRadius: -8,
                    offset: Offset(0, 14),
                  ),
                ]
              : isActive
              ? const [
                  BoxShadow(
                    color: Color(0x40000000),
                    blurRadius: 22,
                    spreadRadius: -8,
                    offset: Offset(0, 10),
                  ),
                ]
              : null)
        : (isFocused
              ? const [
                  BoxShadow(
                    color: Color.fromRGBO(24, 22, 19, 0.26),
                    blurRadius: 54,
                    spreadRadius: -12,
                    offset: Offset(0, 28),
                  ),
                  BoxShadow(
                    color: Color.fromRGBO(24, 22, 19, 0.08),
                    blurRadius: 18,
                    offset: Offset(0, 8),
                  ),
                ]
              : isActive
              ? const [
                  BoxShadow(
                    color: Color.fromRGBO(24, 22, 19, 0.21),
                    blurRadius: 44,
                    spreadRadius: -12,
                    offset: Offset(0, 22),
                  ),
                  BoxShadow(
                    color: Color.fromRGBO(24, 22, 19, 0.07),
                    blurRadius: 14,
                    offset: Offset(0, 6),
                  ),
                ]
              : const [
                  BoxShadow(
                    color: Color.fromRGBO(24, 22, 19, 0.14),
                    blurRadius: 32,
                    spreadRadius: -10,
                    offset: Offset(0, 14),
                  ),
                  BoxShadow(
                    color: Color.fromRGBO(24, 22, 19, 0.05),
                    blurRadius: 6,
                    offset: Offset(0, 2),
                  ),
                ]);

    return AnimatedContainer(
      duration: shadowDuration,
      curve: _easeSoft,
      width: 264,
      height: 216,
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 20),
      decoration: ShapeDecoration(
        color: cardBg,
        shape: RoundedSuperellipseBorder(
          borderRadius: BorderRadius.circular(26),
          side: BorderSide(color: borderColor, width: dark ? 0.8 : 1.0),
        ),
        shadows: shadows,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 顶部一行：语义色胶囊倒计时 + 极简等宽序号
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: pillBg,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      exam.daysLabel,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: pillFg,
                        letterSpacing: -0.2,
                        height: 1.2,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  Text(
                    '$idxStr / $totalStr',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: mutedColor,
                      letterSpacing: 0.6,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                exam.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: inkColor,
                  height: 1.25,
                  letterSpacing: -0.3,
                ),
              ),
              if (exam.tag != null && exam.tag!.trim().isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  exam.tag!.trim(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                    color: tagColor,
                  ),
                ),
              ],
            ],
          ),

          // 细分隔线 + 底部两行紧凑信息
          Container(
            padding: const EdgeInsets.only(top: 12),
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(color: dividerColor, width: 1.0),
              ),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    Icon(Icons.schedule_rounded, size: 14, color: iconColor),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        exam.timeText,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
                          color: inkColor,
                          letterSpacing: -0.2,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Icon(
                      Icons.location_on_outlined,
                      size: 14,
                      color: iconColor,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        exam.locationText,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
                          color: inkColor,
                          letterSpacing: -0.2,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

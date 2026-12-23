part of 'home_shell.dart';

class _ReminderHost extends StatefulWidget {
  const _ReminderHost({required this.state, required this.child});
  final AppState state;
  final Widget child;

  @override
  State<_ReminderHost> createState() => _ReminderHostState();
}

class _ReminderHostState extends State<_ReminderHost> {
  Timer? _start;
  bool _showing = false;
  bool _browsing = false;

  @override
  void dispose() {
    _start?.cancel();
    super.dispose();
  }

  Future<void> _dismiss(String key) async {
    final ok = await widget.state.dismissExam(key);
    if (!ok && mounted) {
      showMessage(context, '提醒已关闭，关闭记录未保存');
    }
  }

  @override
  Widget build(BuildContext context) {
    final current = ModalRoute.isCurrentOf(context) ?? true;
    final state = widget.state;
    final now = state.now();
    final reminder = state.upcomingExams(now);
    // HomeShell already checks local midnight and foreground resume. Recheck
    // at the precise start as well, even after dismissing the preceding exam.
    _start?.cancel();
    if (reminder != null && state.remindersEnabled) {
      _start = Timer(reminder.items.first.start.difference(now), () {
        if (mounted) setState(() {});
      });
    }

    final visible =
        current &&
        state.hasSession &&
        !state.sessionExpired &&
        state.remindersEnabled &&
        reminder != null &&
        !state.wasDismissed(reminder.key) &&
        (_browsing || reminder.days <= state.reminderDays) &&
        (_showing || !state.busy);
    _showing = visible;
    if (!visible) _browsing = false;
    return Stack(
      fit: StackFit.expand,
      children: [
        ExcludeSemantics(excluding: visible, child: widget.child),
        if (visible)
          _ExamOverlay(
            reminder: reminder,
            onDismiss: _dismiss,
            onBrowse: () => _browsing = true,
          ),
      ],
    );
  }
}

class _ExamOverlay extends StatefulWidget {
  const _ExamOverlay({
    required this.reminder,
    required this.onDismiss,
    required this.onBrowse,
  });
  final VoidCallback onBrowse;
  final ExamReminder reminder;
  final ValueChanged<String> onDismiss;

  @override
  State<_ExamOverlay> createState() => _ExamOverlayState();
}

class _ExamOverlayState extends State<_ExamOverlay>
    with TickerProviderStateMixin {
  AnimationController _clock(int ms) => AnimationController(
    vsync: this,
    duration: Duration(milliseconds: ms),
  );
  late final _veil = _clock(280)
    ..reverseDuration = const Duration(milliseconds: 260);
  late final _intro = _clock(1550);
  late final _spread = _clock(860);
  late final _focus = _clock(520);
  late final _page = AnimationController.unbounded(vsync: this, value: 0);
  bool _opening = true,
      _reduced = false,
      _expanded = false,
      _focused = false,
      _closing = false;
  int _selected = 0;
  double? _dragOrigin;
  int get _last => widget.reminder.items.length - 1;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced = MediaQuery.disableAnimationsOf(context);
    if (_reduced && !_closing) {
      _veil.value = 1;
      _intro.value = 1;
      _spread.value = _expanded ? 1 : 0;
      _focus.value = _focused ? 1 : 0;
      _page.value = _selected.toDouble();
    } else if (_opening) {
      _veil.forward();
      _intro.forward();
    }
    _opening = false;
  }

  @override
  void didUpdateWidget(_ExamOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    final previous = oldWidget.reminder.items;
    final next = widget.reminder.items;
    _papers.clear();
    if (_closing && oldWidget.reminder.key != widget.reminder.key) {
      _closing = false;
      _veil.forward();
      if (_expanded) {
        _spread.forward();
        _focused ? _focus.forward() : _focus.reverse();
      } else {
        _intro.forward();
      }
    }
    if (previous.length == next.length &&
        identical(previous.first, next.first)) {
      return;
    }
    final id = previous[_selected].id;
    final retained = next.indexWhere((e) => e.id == id);
    _selected = retained < 0 ? 0 : retained;
    _dragOrigin = null;
    _page.value = _selected.toDouble();
  }

  @override
  void dispose() {
    for (final controller in [_veil, _intro, _spread, _focus, _page]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _close() async {
    if (_closing) return;
    _closing = true;
    final key = widget.reminder.key;
    _dragOrigin = null;
    _page.stop();
    _spread.stop();
    _focus.stop();
    _intro.stop();
    if (!_reduced) {
      try {
        await _veil.reverse().orCancel;
      } on TickerCanceled {
        return;
      }
    }
    if (mounted) widget.onDismiss(key);
  }

  void _open() {
    if (_closing || _expanded) return;
    widget.onBrowse();
    _intro.stop();
    setState(() => _expanded = true);
    if (_reduced) {
      _spread.value = 1;
    } else {
      _spread.forward();
    }
  }

  void _select(int index) {
    if (_closing) return;
    _selected = index.clamp(0, _last);
    if (_reduced) {
      _page.value = _selected.toDouble();
    } else {
      _page.animateTo(
        _selected.toDouble(),
        duration: const Duration(milliseconds: 380),
        curve: Curves.easeOutCubic,
      );
    }
  }

  void _tapCard(int index) {
    if (_closing || _dragOrigin != null) return;
    if (index != _selected) {
      _select(index);
      return;
    }
    _focused = !_focused;
    if (_reduced) {
      _focus.value = _focused ? 1 : 0;
    } else if (_focused) {
      _focus.forward();
    } else {
      _focus.reverse();
    }
  }

  void _startDrag(DragStartDetails details) {
    if (_closing || !_expanded || _last == 0) return;
    _page.stop();
    _dragOrigin = _page.value;
  }

  void _drag(DragUpdateDetails details, double width) {
    if (_dragOrigin == null) return;
    final page =
        _page.value - details.delta.dx / (width * (_focused ? 1 : .78));
    _page.value = page.clamp(0.0, _last.toDouble());
  }

  void _endDrag(DragEndDetails details) {
    final origin = _dragOrigin;
    if (origin == null) return;
    _dragOrigin = null;
    final delta = _page.value - origin;
    final velocity = details.primaryVelocity ?? 0;
    final step = velocity.abs() > 420
        ? -velocity.sign.toInt()
        : delta.abs() > .22
        ? delta.sign.toInt()
        : 0;
    _select(delta.abs() > 1 ? _page.value.round() : origin.round() + step);
  }

  void _cancelDrag() {
    if (_dragOrigin == null) return;
    _dragOrigin = null;
    _select(_selected);
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (popped, result) {
      if (!popped) _close();
    },
    child: Material(
      type: MaterialType.transparency,
      child: FadeTransition(
        opacity: _veil.drive(CurveTween(curve: Curves.easeOutCubic)),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Semantics(
              button: true,
              label: '关闭考前提醒',
              child: GestureDetector(
                key: const ValueKey('exam-dismiss'),
                behavior: HitTestBehavior.opaque,
                onTap: _close,
                child: ClipRect(
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 4, sigmaY: 4),
                    child: const ColoredBox(color: Color(0x570F0D09)),
                  ),
                ),
              ),
            ),
            SafeArea(
              child: LayoutBuilder(
                builder: (context, bounds) {
                  final width = math.min(264.0, bounds.maxWidth * .74);
                  final height = math.min(216.0, bounds.maxHeight * .78);
                  return GestureDetector(
                    behavior: HitTestBehavior.deferToChild,
                    onHorizontalDragStart: _startDrag,
                    onHorizontalDragUpdate: (details) => _drag(details, width),
                    onHorizontalDragEnd: _endDrag,
                    onHorizontalDragCancel: _cancelDrag,
                    child: AnimatedBuilder(
                      animation: Listenable.merge([_spread, _focus, _page]),
                      builder: (context, _) {
                        final elapsed = _spread.value * 860;
                        if (elapsed < 240) {
                          return Center(
                            child: Semantics(
                              button: true,
                              label: '距最近考试 ${widget.reminder.days} 天，展开考试安排',
                              child: GestureDetector(
                                key: const ValueKey('exam-dots'),
                                onTap: _open,
                                child: _DotPanel(
                                  days: widget.reminder.days,
                                  intro: _intro,
                                  fade: elapsed / 240,
                                ),
                              ),
                            ),
                          );
                        }
                        final spread = Curves.easeOutCubic.transform(
                          ((elapsed - 240) / 620).clamp(0.0, 1.0),
                        );
                        return _fan(
                          width,
                          height,
                          spread,
                          Curves.easeOutCubic.transform(_focus.value),
                        );
                      },
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _fan(double width, double height, double spread, double focus) {
    final items = widget.reminder.items;
    final page = _page.value;
    final center = page.round().clamp(0, _last);
    final first = math.max(0, math.min(center - 2, items.length - 5));
    _papers.removeWhere((i, _) => i < first || i >= first + 5);
    final indices = [
      for (var i = first; i < math.min(first + 5, items.length); i++) i,
    ]..sort((a, b) => (b - page).abs().compareTo((a - page).abs()));
    // All transforms operate on the full viewport. The same point below
    // its center is therefore also the pivot for every scaled paper card.
    final pivot = Offset(0, height * 1.15);
    final slide = focus * ((page - center).abs() * 8).clamp(0.0, 1.0);
    return Stack(
      fit: StackFit.expand,
      children: [
        for (final i in indices)
          _transformedCard(
            i,
            width,
            height,
            pivot,
            i - page,
            spread,
            focus,
            slide,
            center == i,
          ),
      ],
    );
  }

  final _papers = <int, _ExamPaper>{};

  _ExamPaper _paper(int i, bool front, bool focused) {
    final current = _papers[i];
    if (current != null &&
        current.front == front &&
        current.focused == focused) {
      return current;
    }
    return _papers[i] = _ExamPaper(
      reminder: widget.reminder,
      index: i,
      front: front,
      focused: focused,
    );
  }

  Widget _transformedCard(
    int i,
    double width,
    double height,
    Offset pivot,
    double delta,
    double spread,
    double focus,
    double slide,
    bool front,
  ) {
    final distance = delta.abs();
    // Compress the outer leaves so the fan also fits at either end.
    final offset = distance <= 1
        ? delta
        : delta.sign * (1 + (distance - 1) * .66);
    final angle =
        offset * math.min(.225, width / height * .16) * spread * (1 - focus);
    final scale =
        (.94 + .06 * spread) *
        (1 + .08 * focus - .025 * distance * (1 - focus));
    final active = (1 - (distance - .5) * 2).clamp(0.0, 1.0);
    final alpha = spread * (1 - focus + focus * active);
    return Transform.translate(
      key: ValueKey('exam-layer-$i'),
      offset: Offset(delta * width * slide, 0),
      child: Transform.rotate(
        angle: angle,
        origin: pivot,
        child: Transform.scale(
          scale: scale,
          origin: pivot,
          child: Center(
            child: IgnorePointer(
              ignoring: alpha < .05,
              child: Opacity(
                opacity: alpha.clamp(0.0, 1.0),
                child: GestureDetector(
                  key: ValueKey('exam-card-$i'),
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _tapCard(i),
                  child: SizedBox(
                    width: width,
                    height: height,
                    child: RepaintBoundary(child: _paper(i, front, focus > .5)),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

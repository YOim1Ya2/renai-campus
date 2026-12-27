part of 'water_code_page.dart';

enum _EntryResult { saved, cleared }

Future<_EntryResult?> _entry(BuildContext context, {bool editing = false}) {
  final reduced = MediaQuery.disableAnimationsOf(context);
  return showGeneralDialog<_EntryResult>(
    context: context,
    barrierDismissible: true,
    barrierLabel: '关闭用水码链接输入',
    barrierColor: Colors.transparent,
    transitionDuration: reduced
        ? Duration.zero
        : const Duration(milliseconds: 200),
    pageBuilder: (_, _, _) => Semantics(
      container: true,
      scopesRoute: true,
      explicitChildNodes: true,
      namesRoute: true,
      label: '用水码',
      child: WaterCodeEntrySheet(editing: editing),
    ),
    transitionBuilder: (dialogContext, animation, _, child) {
      final disableMotion = MediaQuery.disableAnimationsOf(dialogContext);
      final double t;
      if (disableMotion) {
        t = 1.0;
      } else if (animation.status == AnimationStatus.reverse) {
        t = Curves.easeInCubic.transform(animation.value);
      } else {
        t = Curves.easeOutCubic.transform(animation.value);
      }
      final scale = disableMotion ? 1.0 : 0.94 + 0.06 * t;
      final opacity = disableMotion ? 1.0 : t.clamp(0.0, 1.0);
      return Stack(
        children: [
          Positioned.fill(
            child: WarmGlassBackdrop(
              progress: t,
              skipBlur: true,
              onTap: () {
                if (ModalRoute.isCurrentOf(dialogContext) == true) {
                  Navigator.of(dialogContext).pop();
                }
              },
            ),
          ),
          // Strip bottom viewInsets and restore viewPadding.bottom so the
          // top-anchored floating card stays rock-solid above the keyboard with
          // zero displacement or relayout.
          _WaterRemoveBottomInsets(
            child: Builder(
              builder: (innerContext) {
                final viewPadding = MediaQuery.viewPaddingOf(innerContext);
                final screenHeight = MediaQuery.sizeOf(innerContext).height;
                final topMargin = viewPadding.top + 48.0;
                final maxCardHeight =
                    (screenHeight - topMargin - viewPadding.bottom - 16.0)
                        .clamp(220.0, screenHeight);
                return Align(
                  alignment: Alignment.topCenter,
                  child: Padding(
                    padding: EdgeInsets.only(
                      top: topMargin,
                      left: 20,
                      right: 20,
                    ),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: 400,
                        maxHeight: maxCardHeight,
                      ),
                      child: Opacity(
                        opacity: opacity,
                        child: Transform.scale(
                          scale: scale,
                          child: child,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      );
    },
  );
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
  const WaterCodeEntrySheet({super.key, this.editing = false});

  final bool editing;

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
    final reducedGlass = ReducedGlassScope.of(context);
    final fillColor = reducedGlass
        ? (wc.dark ? const Color(0xF51F1F1D) : const Color(0xF7FCFBF8))
        : (wc.dark
              ? WarmGlassTokens.keyboardDarkSurface
              : WarmGlassTokens.keyboardLightSurface);
    final shape = RoundedSuperellipseBorder(
      borderRadius: BorderRadius.circular(WarmGlassTokens.topRadius),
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
            child: ClipRRect(
              borderRadius: BorderRadius.circular(WarmGlassTokens.topRadius),
              child: Column(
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
                                    scrollPadding: const EdgeInsets.only(
                                      bottom: 12,
                                    ),
                                    style: TextStyle(
                                      color: wc.ink,
                                      fontSize: 15,
                                    ),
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
                                      contentPadding:
                                          const EdgeInsets.symmetric(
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
                                style: TextStyle(
                                  color: wc.warning,
                                  fontSize: 13,
                                ),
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
                              onPressed: _busy
                                  ? null
                                  : () => _submit(clear: true),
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
              ),
            ),
          ),
        ),
      ),
    );
  }
}

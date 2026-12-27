part of 'water_code_page.dart';

enum _EntryResult { saved, cleared }

Widget _waterDropBadge(BuildContext context) {
  final theme = Theme.of(context);
  final colors = theme.colorScheme;
  final dark = theme.brightness == Brightness.dark;
  final isBareDefault =
      !dark &&
      (colors.surface == const Color(0xFFFEF7FF) ||
          colors.surface == Colors.white);
  final warm = !dark && (isWarmToday(context) || isBareDefault);
  final bg = warm
      ? const Color(0xFFF4E9E1)
      : (dark ? const Color(0xFF33231D) : colors.primaryContainer);
  final fg = warm
      ? const Color(0xFF9E5535)
      : (dark ? const Color(0xFFE9A587) : colors.onPrimaryContainer);
  return SizedBox.square(
    dimension: 38,
    child: DecoratedBox(
      decoration: ShapeDecoration(
        color: bg,
        shape: RoundedSuperellipseBorder(
          borderRadius: BorderRadius.circular(10),
        ),
      ),
      child: Center(
        child: Icon(
          Icons.water_drop_outlined,
          size: 19,
          color: fg,
        ),
      ),
    ),
  );
}

TextStyle _waterHeaderTitleStyle(BuildContext context) {
  final wc = _WaterColors.of(context);
  return TextStyle(
    color: wc.ink,
    fontWeight: FontWeight.w700,
    fontSize: 21,
    height: 1.2,
  );
}

Future<_EntryResult?> _entry(
  BuildContext context, {
  bool editing = false,
  WarmMorphSource? origin,
}) {
  return showWarmMorphCardDialog<_EntryResult>(
    context: context,
    barrierLabel: '关闭用水码链接输入',
    semanticLabel: '用水码',
    source: origin,
    sharedHeader: WarmMorphSharedHeader(
      iconBuilder: _waterDropBadge,
      title: '用水码',
      titleStyle: _waterHeaderTitleStyle(context),
      sourceIconSize: 38.0,
      targetIconSize: 30.0,
      defaultSourceTitleFontSize: 15.0,
    ),
    estimatedHeight: editing ? 388.0 : 340.0,
    containerKey: const ValueKey('water-morph-container'),
    mediaQueryWrapper: (child) => _WaterRemoveBottomInsets(child: child),
    builder: (_) => WaterCodeEntrySheet(editing: editing),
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
    final morphScope = WarmMorphScope.maybeOf(context);
    final shouldDecorateSurface =
        morphScope?.decorateSurface ?? widget.decorateSurface;
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        // No drag handle on floating card; shared [icon] + "用水码" header
        // stays fixed outside SingleChildScrollView and reserves layout space
        // while the GPU shared hero flies into exact alignment.
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 22, 24, 16),
          child: WarmMorphHeaderSlot(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                SizedBox.square(
                  key: morphScope?.headerIconKey,
                  dimension: 30,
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
        Flexible(
          child: WarmMorphBodySlot(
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
        ),
      ],
    );

    if (!shouldDecorateSurface) {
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

part of 'water_code_page.dart';

enum _EntryResult { saved, savedConverted, cleared }

const String _waterAuthorizeConvertedToast = '已转为长效水控入口并加密保存';

Future<bool> _confirmAuthorizeClipboardSave(BuildContext context) async {
  final wc = _WaterColors.of(context);
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      backgroundColor: wc.card,
      surfaceTintColor: Colors.transparent,
      shape: RoundedSuperellipseBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: wc.line, width: 0.8),
      ),
      title: Text(
        '检测到易校园断网水控链接',
        style: TextStyle(
          color: wc.ink,
          fontSize: 17,
          fontWeight: FontWeight.w700,
        ),
      ),
      content: Text(
        '检测到易校园断网水控链接，是否转为长效入口并保存？',
        style: TextStyle(color: wc.sub, fontSize: 14, height: 1.45),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          style: TextButton.styleFrom(foregroundColor: wc.sub),
          child: const Text('暂不'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          style: FilledButton.styleFrom(
            backgroundColor: wc.primaryBg,
            foregroundColor: wc.primaryFg,
            shape: RoundedSuperellipseBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          child: const Text('转为长效并保存'),
        ),
      ],
    ),
  );
  return confirmed == true;
}

Future<WaterEntryUrlResolution?> _readPendingAuthorizeClipboard({
  bool ignoreHandled = false,
}) async {
  final ClipboardData? data;
  try {
    data = await Clipboard.getData(Clipboard.kTextPlain);
  } on PlatformException {
    return null;
  }
  final text = data?.text?.trim() ?? '';
  if (text.isEmpty) return null;
  final resolution = resolveWaterEntryUrl(text);
  if (!resolution.isConvertedFromAuthorize) return null;
  if (!ignoreHandled && !WaterAuthorizeClipboardTracker.shouldPromptFor(text)) {
    return null;
  }
  WaterAuthorizeClipboardTracker.markHandled(text);
  return resolution;
}

Widget _waterDropBadge(BuildContext context) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  final fg = dark ? const Color(0xFFE9A587) : const Color(0xFF9E5535);
  return SizedBox.square(
    dimension: 22,
    child: Center(child: Icon(CupertinoIcons.drop, size: 20, color: fg)),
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
      sourceIconDimensions: const Size(22, 22),
      targetIconDimensions: const Size(24, 24),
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

/// Shared URL configuration form body used both inside [WaterCodeUnifiedCard]
/// (setup/edit mode) and standalone [WaterCodeEntrySheet] (legacy fallback).
class _WaterEntryForm extends StatefulWidget {
  const _WaterEntryForm({
    super.key,
    required this.editing,
    required this.onSaved,
    required this.onCleared,
  });

  final bool editing;
  final void Function({bool convertedFromAuthorize}) onSaved;
  final VoidCallback onCleared;

  @override
  State<_WaterEntryForm> createState() => _WaterEntryFormState();
}

class _WaterEntryFormState extends State<_WaterEntryForm>
    with WidgetsBindingObserver {
  final _controller = TextEditingController();
  final _pasteFocus = FocusNode(canRequestFocus: false, skipTraversal: true);
  WarmMorphScope? _morphScope;
  bool _routeSettled = true;
  bool _pendingResumeClipboardCheck = false;
  bool _busy = false;
  bool _authorizePromptVisible = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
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
    _pasteFocus.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _onMorphFrameChanged() {
    final settled = _morphScope?.frameListenable.value.isSettled ?? true;
    _routeSettled = settled;
    if (settled && _pendingResumeClipboardCheck) {
      _pendingResumeClipboardCheck = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _checkAuthorizeClipboardOnResume();
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    if (!_routeSettled) {
      _pendingResumeClipboardCheck = true;
      return;
    }
    _checkAuthorizeClipboardOnResume();
  }

  Future<void> _checkAuthorizeClipboardOnResume() async {
    await Future<void>.delayed(const Duration(milliseconds: 180));
    if (!mounted || _busy || _authorizePromptVisible || !_routeSettled) {
      return;
    }
    if (ModalRoute.of(context)?.isCurrent == false) return;
    final resolution = await _readPendingAuthorizeClipboard();
    if (!mounted || resolution == null || _authorizePromptVisible) return;
    await _promptAndSaveAuthorizeUrl(resolution);
  }

  Future<void> _promptAndSaveAuthorizeUrl(
    WaterEntryUrlResolution resolution, {
    String? fallbackRawOnCancel,
  }) async {
    _authorizePromptVisible = true;
    try {
      final confirmed = await _confirmAuthorizeClipboardSave(context);
      if (!mounted) return;
      if (!confirmed) {
        if (fallbackRawOnCancel != null && fallbackRawOnCancel.isNotEmpty) {
          _controller.value = TextEditingValue(
            text: fallbackRawOnCancel,
            selection: TextSelection.collapsed(
              offset: fallbackRawOnCancel.length,
            ),
          );
          setState(() => _error = null);
        }
        return;
      }
      setState(() {
        _busy = true;
        _error = null;
      });
      final ok = await WaterCodeBridge.saveUrl(resolution.resolvedUrl!);
      if (!mounted) return;
      if (ok) {
        FocusManager.instance.primaryFocus?.unfocus();
        widget.onSaved(convertedFromAuthorize: true);
      } else {
        setState(() {
          _busy = false;
          _error = '保存失败，请重试';
        });
      }
    } finally {
      _authorizePromptVisible = false;
    }
  }

  Future<void> _openTutorial() async {
    PaperHaptics.tap();
    FocusManager.instance.primaryFocus?.unfocus();
    final returnedToPaste = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => const WaterLinkTutorialScreen(),
      ),
    );
    if (!mounted || returnedToPaste != true) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _handleReturnFromTutorial();
    });
  }

  Future<void> _handleReturnFromTutorial() async {
    if (!mounted || _busy || _authorizePromptVisible) return;
    final ClipboardData? data;
    try {
      data = await Clipboard.getData(Clipboard.kTextPlain);
    } on PlatformException {
      if (mounted) setState(() => _error = '请手动粘贴链接');
      return;
    }
    if (!mounted) return;
    final text = data?.text?.trim() ?? '';
    if (text.isEmpty) {
      setState(() => _error = '剪贴板中没有链接');
      return;
    }
    final resolution = resolveWaterEntryUrl(text);
    if (resolution.isConvertedFromAuthorize) {
      WaterAuthorizeClipboardTracker.markHandled(text);
      await _promptAndSaveAuthorizeUrl(resolution, fallbackRawOnCancel: text);
      return;
    }
    _controller.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    setState(
      () => _error = resolution.isValid ? null : resolution.errorMessage,
    );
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
    WaterEntryUrlResolution? resolution;
    if (!clear) {
      resolution = resolveWaterEntryUrl(_controller.text);
      if (!resolution.isValid) {
        setState(
          () => _error = resolution!.errorMessage ?? '请输入有效的 HTTP 或 HTTPS 链接',
        );
        return;
      }
      if (resolution.isConvertedFromAuthorize) {
        WaterAuthorizeClipboardTracker.markHandled(_controller.text);
      }
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final ok = clear
        ? await WaterCodeBridge.clearUrl()
        : await WaterCodeBridge.saveUrl(resolution!.resolvedUrl!);
    if (!mounted) return;
    if (ok) {
      FocusManager.instance.primaryFocus?.unfocus();
      if (clear) {
        widget.onCleared();
      } else {
        widget.onSaved(
          convertedFromAuthorize: resolution?.isConvertedFromAuthorize ?? false,
        );
      }
    } else {
      setState(() {
        _busy = false;
        _error = clear ? '清除失败，请重试' : '保存失败，请重试';
      });
    }
  }

  Widget _buildTutorialBanner(_WaterColors wc) {
    return PaperPressable(
      key: const ValueKey('water-tutorial-entry'),
      weight: PressWeight.light,
      borderRadius: BorderRadius.circular(16),
      haptic: false,
      onTap: _busy ? null : _openTutorial,
      child: DecoratedBox(
        decoration: ShapeDecoration(
          color: wc.recess,
          shape: RoundedSuperellipseBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: wc.recessBorder, width: wc.dark ? 0.8 : 0.7),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 11, 12, 11),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '15 秒断网获取长效链接',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: wc.ink,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        height: 1.25,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '免抓包 · 绑定一次自动续期',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: wc.sub,
                        fontSize: 11.5,
                        height: 1.3,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '图文教程',
                    style: TextStyle(
                      color: wc.accent,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(width: 2),
                  Icon(
                    CupertinoIcons.chevron_right,
                    size: 13.5,
                    color: wc.accent,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final wc = _WaterColors.of(context);
    return RepaintBoundary(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildTutorialBanner(wc),
            const SizedBox(height: 12),
            DecoratedBox(
              decoration: ShapeDecoration(
                color: wc.groove,
                shape: RoundedSuperellipseBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: wc.dark
                      ? const BorderSide(color: Color(0x14FFFFFF), width: 0.8)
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
                          vertical: 15,
                        ),
                        hintText: '粘贴水控链接',
                        hintStyle: TextStyle(color: wc.soft),
                      ),
                    ),
                  ),
                  TextButton(
                    focusNode: _pasteFocus,
                    onPressed: _paste,
                    child: Text('粘贴', style: TextStyle(color: wc.accent)),
                  ),
                ],
              ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 7),
                child: Text(
                  _error!,
                  style: TextStyle(color: wc.warning, fontSize: 12.5),
                ),
              ),
            const SizedBox(height: 16),
            _button(context, '保存并打开', _busy ? null : _submit),
            const SizedBox(height: 10),
            _button(context, '去易校园获取', () async {
              if (!await _launchCampus() && mounted) {
                setState(() => _error = '暂时无法打开易校园');
              }
            }, secondary: true),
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
    );
  }
}

class WaterCodeEntrySheet extends StatelessWidget {
  const WaterCodeEntrySheet({
    super.key,
    this.editing = false,
    this.decorateSurface = true,
  });

  final bool editing;
  final bool decorateSurface;

  @override
  Widget build(BuildContext context) {
    final wc = _WaterColors.of(context);
    final morphScope = WarmMorphScope.maybeOf(context);
    final shouldDecorateSurface =
        morphScope?.decorateSurface ?? decorateSurface;
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 22, 24, 16),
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
        Flexible(
          child: WarmMorphBodySlot(
            child: _WaterEntryForm(
              editing: editing,
              onSaved: ({bool convertedFromAuthorize = false}) => Navigator.pop(
                context,
                convertedFromAuthorize
                    ? _EntryResult.savedConverted
                    : _EntryResult.saved,
              ),
              onCleared: () => Navigator.pop(context, _EntryResult.cleared),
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

    return _waterFloatingSurface(context, wc, content);
  }
}

Widget _waterFloatingSurface(
  BuildContext context,
  _WaterColors wc,
  Widget content,
) {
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

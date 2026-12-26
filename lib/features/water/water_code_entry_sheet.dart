part of 'water_code_page.dart';

enum _EntryResult { saved, cleared }

Future<_EntryResult?> _entry(BuildContext context, {bool editing = false}) =>
    showModalBottomSheet<_EntryResult>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: false,
      backgroundColor: _card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (_) => WaterCodeEntrySheet(editing: editing),
    );

class WaterCodeEntrySheet extends StatefulWidget {
  const WaterCodeEntrySheet({super.key, this.editing = false});

  final bool editing;

  @override
  State<WaterCodeEntrySheet> createState() => _WaterCodeEntrySheetState();
}

class _WaterCodeEntrySheetState extends State<WaterCodeEntrySheet>
    with WidgetsBindingObserver {
  final _controller = TextEditingController();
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
      _controller.text = data?.text?.trim() ?? '';
      setState(() => _error = _controller.text.isEmpty ? '剪贴板中没有链接' : null);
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
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          24,
          10,
          24,
          24 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: _line,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
            const SizedBox(height: 22),
            const Text(
              '用水码',
              style: TextStyle(
                color: _ink,
                fontWeight: FontWeight.w700,
                fontSize: 23,
              ),
            ),
            const SizedBox(height: 20),
            DecoratedBox(
              decoration: BoxDecoration(
                color: const Color(0xfff2efe9),
                borderRadius: BorderRadius.circular(16),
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
                      style: const TextStyle(color: _ink, fontSize: 15),
                      onChanged: (_) {
                        if (_error != null) setState(() => _error = null);
                      },
                      onSubmitted: (_) => _submit(),
                      decoration: const InputDecoration(
                        filled: false,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 16,
                        ),
                        hintText: '粘贴水控链接',
                        hintStyle: TextStyle(color: _soft),
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: _paste,
                    child: const Text('粘贴', style: TextStyle(color: _blue)),
                  ),
                ],
              ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  _error!,
                  style: const TextStyle(color: _warning, fontSize: 13),
                ),
              ),
            const SizedBox(height: 22),
            _button('保存并打开', _busy ? null : _submit),
            const SizedBox(height: 12),
            _button('去易校园获取', () async {
              if (!await _launchCampus() && mounted) {
                setState(() => _error = '暂时无法打开易校园');
              }
            }, secondary: true),
            const SizedBox(height: 12),
            _button(
              '无障碍一键获取',
              _busy ? null : _startCapture,
              secondary: true,
            ),
            if (widget.editing)
              TextButton(
                onPressed: _busy ? null : () => _submit(clear: true),
                child: const Text(
                  '清除已存链接',
                  style: TextStyle(color: _sub, fontSize: 13),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

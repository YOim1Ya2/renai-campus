part of 'water_code_page.dart';

enum _EntryResult { saved, cleared }

Future<_EntryResult?> _entry(BuildContext context, {bool editing = false}) =>
    showModalBottomSheet<_EntryResult>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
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

class _WaterCodeEntrySheetState extends State<WaterCodeEntrySheet> {
  final _controller = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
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

part of 'today_screen.dart';

enum _Choice { accessibility, details, direct }

class _WaterCodeAction extends StatefulWidget {
  const _WaterCodeAction({required this.bridge, required this.builder});
  final AssistBridge bridge;
  final Widget Function(VoidCallback) builder;

  @override
  State<_WaterCodeAction> createState() => _WaterCodeActionState();
}

class _WaterCodeActionState extends State<_WaterCodeAction>
    with WidgetsBindingObserver {
  bool _busy = false;
  bool _settings = false;
  String? _task;
  Timer? _timer;
  int _generation = 0;
  int _resumes = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stopPolling();
    super.dispose();
  }

  void _stopPolling() {
    _timer?.cancel();
    _generation++;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _stopPolling();
    if (state != AppLifecycleState.resumed) return;
    _resumes++;
    if (_settings) {
      _settings = false;
      _refresh();
    }
    if (_task != null) _query(_task!, _generation, 9);
  }

  Future<void> _refresh() async {
    try {
      await widget.bridge.getStatus();
    } on AssistException catch (e) {
      if (mounted) showMessage(context, e.message);
    }
  }

  static const disconnected = '无障碍服务尚未连接，请稍后重试';

  Future<void> _query(String id, int generation, int remaining) async {
    bool current() => generation == _generation && id == _task;
    try {
      final task = await widget.bridge.getWaterCodeTaskStatus(id);
      if (!mounted || !current() || task.taskId != id) return;
      if (task.status == 'running' && remaining > 0) {
        _timer = Timer(
          const Duration(seconds: 2),
          () => _query(id, generation, remaining - 1),
        );
        return;
      }
      _task = null;
      final message = switch (task.status) {
        'cancelled' || 'unknown_task' => null,
        'running' => '请在易校园查看用水码',
        'timeout' => '用水码辅助超时',
        'login_required' => '请先登录易校园',
        'service_disconnected' => disconnected,
        'manual_required' => '请在易校园手动操作',
        'target_not_found' => '未找到用水码入口',
        'acquire_unconfirmed' => '取码结果未确认，请查看易校园',
        'success' => switch (task.outcome) {
          'page_reached' => '已到达用水码页面，请手动取码',
          'acquired' => '已获取用水码',
          'already_available' => '用水码已可用',
          _ => '请在易校园查看用水码',
        },
        _ => '暂时无法确认辅助结果',
      };
      if (message != null) showMessage(context, message);
    } on AssistException catch (e) {
      if (!mounted || !current()) return;
      _task = null;
      showMessage(context, e.message);
    }
  }

  Future<void> _launch() async {
    if (_busy) return;
    _busy = true;
    _stopPolling();
    _task = null;
    _settings = false;
    try {
      var direct = false;
      while (mounted) {
        final before = _resumes;
        final result = await widget.bridge.launchWaterCode(
          autoTapAcquire: false,
          bypassAssist: direct,
        );
        if (!mounted) return;
        if (result.status == 'launched_direct') return;
        if (result.status == 'launched_assisted' && result.taskId != null) {
          _task = result.taskId;
          if (before != _resumes &&
              WidgetsBinding.instance.lifecycleState ==
                  AppLifecycleState.resumed) {
            _query(_task!, _generation, 9);
          }
          return;
        }
        if (result.status == 'accessibility_required' && !direct) {
          final choice = await _authorize();
          if (!mounted || choice == null) return;
          if (choice == _Choice.direct) {
            direct = true;
            continue;
          }
          _settings = true;
          await openAssistSettings(
            context,
            widget.bridge,
            details: choice == _Choice.details,
          );
          return;
        }
        showMessage(context, switch (result.status) {
          'app_not_installed' => '未检测到易校园',
          'target_unverified' => '暂时无法确认易校园应用',
          'service_disconnected' => disconnected,
          'launched_assisted' => '暂时无法确认辅助结果',
          _ => '暂时无法打开易校园',
        });
        return;
      }
    } on AssistException catch (e) {
      if (mounted) showMessage(context, e.message);
    } finally {
      _busy = false;
    }
  }

  Future<_Choice?> _authorize() => showModalBottomSheet<_Choice>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: assistCard,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (sheet) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '启用用水码辅助',
              style: Theme.of(sheet).textTheme.titleLarge
                  ?.copyWith(color: assistInk),
            ),
            const SizedBox(height: 12),
            const Text(
              '服务会读取当前窗口控件并辅助操作。当前版本需手动进入用水码页面。',
              style: TextStyle(color: assistInk),
            ),
            const SizedBox(height: 8),
            const Text(
              '若系统提示受限，可前往应用信息查看设置。',
              style: TextStyle(color: assistInk),
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: () => Navigator.pop(sheet, _Choice.accessibility),
              child: const Text('去开启无障碍'),
            ),
            OutlinedButton(
              onPressed: () => Navigator.pop(sheet, _Choice.details),
              child: const Text('打开应用信息'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(sheet, _Choice.direct),
              child: const Text('先直接打开易校园'),
            ),
          ],
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => widget.builder(_launch);
}

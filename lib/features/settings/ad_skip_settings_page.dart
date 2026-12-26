part of 'settings_screen.dart';

extension on AssistStatus {
  String get serviceLabel => !accessibilityEnabled
      ? '未授权'
      : serviceConnected
      ? '正常运行'
      : '已授权，服务未连接';

  String get label {
    if (!accessibilityEnabled) return '未授权';
    if (!serviceConnected) return '未连接';
    return adSkipEnabled ? '已开启' : '已关闭';
  }
}

mixin _StatusObserver<T extends StatefulWidget> on State<T>
    implements WidgetsBindingObserver {
  AssistBridge get bridge;
  AssistStatus? status;
  String? error;
  int revision = 0;
  bool get saving => false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) refresh();
  }

  Future<void> refresh() async {
    if (saving) return;
    final request = ++revision;
    try {
      final result = await bridge.getStatus();
      if (!mounted || request != revision) return;
      setState(() {
        status = result;
        error = null;
      });
    } on AssistException catch (e) {
      if (mounted && request == revision) setState(() => error = e.message);
    }
  }
}

class AdSkipSettingsTile extends StatefulWidget {
  const AdSkipSettingsTile({super.key, this.bridge = const AssistBridge()});
  final AssistBridge bridge;
  @override
  State<AdSkipSettingsTile> createState() => _TileState();
}

class _TileState extends State<AdSkipSettingsTile>
    with WidgetsBindingObserver, _StatusObserver {
  @override
  AssistBridge get bridge => widget.bridge;
  @override
  Widget build(BuildContext context) => Card(
    child: ListTile(
      leading: const Icon(Icons.skip_next_outlined),
      title: const Text('开屏跳过'),
      subtitle: Text(error ?? status?.label ?? '加载中…'),
      trailing: error == null
          ? const Icon(Icons.chevron_right_rounded)
          : TextButton(onPressed: refresh, child: const Text('重试')),
      onTap: () async {
        await Navigator.push<void>(
          context,
          MaterialPageRoute(builder: (_) => AdSkipSettingsPage(bridge: bridge)),
        );
        if (mounted) refresh();
      },
    ),
  );
}

class AdSkipSettingsPage extends StatefulWidget {
  const AdSkipSettingsPage({super.key, this.bridge = const AssistBridge()});
  final AssistBridge bridge;
  @override
  State<AdSkipSettingsPage> createState() => _PageState();
}

class _PageState extends State<AdSkipSettingsPage>
    with WidgetsBindingObserver, _StatusObserver {
  @override
  AssistBridge get bridge => widget.bridge;
  bool? pending;
  bool _writingList = false;
  bool _refreshRequested = false;

  @override
  Future<void> refresh() async {
    if (saving) {
      _refreshRequested = true;
      return;
    }
    _refreshRequested = false;
    await super.refresh();
  }

  void _listSaving(bool writing) {
    revision++;
    setState(() => _writingList = writing);
    if (!writing && _refreshRequested) refresh();
  }

  @override
  bool get saving => pending != null || _writingList;

  Future<void> _toggle(bool value) async {
    if (saving) return;
    revision++;
    setState(() => pending = value);
    try {
      if (!await bridge.setAdSkipEnabled(value)) {
        throw const AssistException('设置未保存');
      }
      if (!mounted) return;
      final old = status!;
      status = (
        accessibilityEnabled: old.accessibilityEnabled,
        serviceConnected: old.serviceConnected,
        adSkipEnabled: value,
        skipCount: old.skipCount,
        whitelistPackages: old.whitelistPackages,
        isIgnoringBatteryOptimizations: old.isIgnoringBatteryOptimizations,
      );
    } on AssistException catch (e) {
      if (mounted) showMessage(context, e.message);
    } finally {
      if (mounted) {
        setState(() => pending = null);
        refresh();
      }
    }
  }

  Future<void> _openBatteryOptimization() async {
    try {
      final opened = await bridge.requestIgnoreBatteryOptimizations();
      if (!opened && mounted) showMessage(context, '请手动进入系统设置');
    } on AssistException catch (e) {
      if (mounted) showMessage(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final info = status;
    return PopScope(
      canPop: !saving,
      child: Theme(
        data: ThemeData.light().copyWith(
          colorScheme: ColorScheme.fromSeed(
            seedColor: assistInk,
            primary: assistInk,
            surface: assistPaper,
            onSurface: assistInk,
          ),
          scaffoldBackgroundColor: assistPaper,
          cardTheme: const CardThemeData(
            color: assistCard,
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.all(Radius.circular(20)),
            ),
          ),
        ),
        child: Scaffold(
          appBar: AppBar(title: const Text('开屏跳过')),
          body: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  if (error != null)
                    Center(
                      child: TextButton(
                        onPressed: refresh,
                        child: Text('$error，重试'),
                      ),
                    ),
                  if (info == null && error == null)
                    const LinearProgressIndicator(),
                  if (info != null) ...[
                    Card(
                      child: Column(
                        children: [
                          ListTile(
                            title: const Text('无障碍服务'),
                            subtitle: Text(info.serviceLabel),
                          ),
                          if (!info.isReady)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                              child: Wrap(
                                spacing: 8,
                                children: [
                                  FilledButton(
                                    onPressed: () => openAssistSettings(
                                      context,
                                      bridge,
                                      details: false,
                                    ),
                                    child: const Text('去开启无障碍'),
                                  ),
                                  OutlinedButton(
                                    onPressed: () => openAssistSettings(
                                      context,
                                      bridge,
                                      details: true,
                                    ),
                                    child: const Text('打开应用信息'),
                                  ),
                                ],
                              ),
                            ),
                          const Divider(height: 1, indent: 16, endIndent: 16),
                          ListTile(
                            title: const Text('后台保活（忽略电池优化）'),
                            trailing: _BatteryStatusPill(
                              enabled: info.isIgnoringBatteryOptimizations,
                            ),
                            onTap: _openBatteryOptimization,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    Card(
                      child: SwitchListTile(
                        title: const Text('全局开屏跳过'),
                        subtitle: Text('已自动跳过 ${info.skipCount} 次'),
                        value: pending ?? info.adSkipEnabled,
                        onChanged: saving ? null : _toggle,
                      ),
                    ),
                    const SizedBox(height: 8),
                    _AppList(
                      bridge: bridge,
                      initial: info.whitelistPackages,
                      onSaving: _listSaving,
                      enabled: pending == null,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BatteryStatusPill extends StatelessWidget {
  const _BatteryStatusPill({required this.enabled});
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final fg = enabled ? const Color(0xFF2E6F40) : assistInk;
    final bg = enabled ? const Color(0xFFEAF3EC) : const Color(0xFFEEEAE2);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: const BorderRadius.all(Radius.circular(999)),
      ),
      child: Text(
        enabled ? '已开启' : '去设置',
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w500,
          color: fg,
        ),
      ),
    );
  }
}

class _AppList extends StatefulWidget {
  const _AppList({
    required this.bridge,
    required this.initial,
    required this.onSaving,
    required this.enabled,
  });
  final AssistBridge bridge;
  final List<String> initial;
  final ValueChanged<bool> onSaving;
  final bool enabled;
  @override
  State<_AppList> createState() => _AppsState();
}

class _AppsState extends State<_AppList> {
  late Set<String> _confirmed = widget.initial.toSet();
  final _pending = <String, bool>{};
  MapEntry<String, bool>? _active;
  bool get _writing => _active != null;
  List<AssistApp>? _apps;
  String _query = '';
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(_AppList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_writing && widget.initial != oldWidget.initial) {
      _confirmed = widget.initial.toSet();
    }
  }

  Future<void> _load() async {
    try {
      final apps = await widget.bridge.getInstalledApps();
      if (mounted) setState(() => _apps = apps);
    } on AssistException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  bool _checked(String package) =>
      _pending[package] ??
      (_active?.key == package ? _active!.value : _confirmed.contains(package));

  Future<void> _change(String package, bool checked) async {
    setState(() => _pending[package] = checked);
    if (_writing) return;
    widget.onSaving(true);
    while (mounted && _pending.isNotEmpty) {
      final change = _pending.entries.first;
      _active = change;
      _pending.remove(change.key);
      final next = {..._confirmed};
      if (change.value) {
        next.add(change.key);
      } else {
        next.remove(change.key);
      }
      try {
        if (!await widget.bridge.setWhitelistPackages(next.toList())) {
          throw const AssistException('名单未保存');
        }
        if (!mounted) return;
        // A failed read must not undo a successful write on the next edit.
        _confirmed = next;
        // Android only exposes the union with mandatory protections. Read it
        // back after every write, including attempts to remove protected apps.
        try {
          final effective = await widget.bridge.getStatus();
          if (!mounted) return;
          _confirmed = effective.whitelistPackages.toSet();
        } on AssistException {
          if (!mounted) return;
          showMessage(context, '名单已保存，请刷新查看');
        }
      } on AssistException catch (e) {
        if (!mounted) return;
        showMessage(context, e.message);
      }
      setState(() => _active = null);
    }
    if (mounted) widget.onSaving(false);
  }

  @override
  Widget build(BuildContext context) {
    final apps = _apps;
    final visible =
        apps
            ?.where(
              (a) =>
                  a.appName.toLowerCase().contains(_query) ||
                  a.packageName.toLowerCase().contains(_query),
            )
            .toList() ??
        [];
    final sorted = [
      ...visible.where((a) => _checked(a.packageName)),
      ...visible.where((a) => !_checked(a.packageName)),
    ];
    return PopScope(
      canPop: !_writing,
      child: Card(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const ListTile(title: Text('不跳过的应用')),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  hintText: '搜索名称或包名',
                ),
                onChanged: (value) =>
                    setState(() => _query = value.trim().toLowerCase()),
              ),
            ),
            if (_error != null || apps != null && apps.isEmpty)
              TextButton(
                onPressed: () {
                  setState(() {
                    _error = null;
                    _apps = null;
                  });
                  _load();
                },
                child: Text('${_error ?? "暂无应用"}，重试'),
              )
            else if (apps == null)
              const LinearProgressIndicator()
            else if (sorted.isEmpty)
              const ListTile(title: Text('未找到应用'))
            else
              for (final app in sorted)
                CheckboxListTile(
                  key: ValueKey(app.packageName),
                  title: Text(app.appName),
                  subtitle: Text(
                    app.packageName,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  value: _checked(app.packageName),
                  onChanged: widget.enabled
                      ? (value) => _change(app.packageName, value!)
                      : null,
                ),
          ],
        ),
      ),
    );
  }
}

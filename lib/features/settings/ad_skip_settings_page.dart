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
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final warm = isWarmToday(context);
    final muted = warm ? WarmPaper.inkMuted : colors.onSurfaceVariant;

    return WarmGroupRow(
      minHeight: 68,
      leading: WarmIconBadge(
        icon: CupertinoIcons.forward_end,
        background: dark
            ? const Color(0xFF282236)
            : (warm ? const Color(0xFFEEEBF6) : colors.primaryContainer),
        foreground: dark
            ? const Color(0xFFC3A6FF)
            : (warm ? const Color(0xFF6348A8) : colors.onPrimaryContainer),
      ),
      title: Text(
        '开屏跳过',
        style: theme.textTheme.titleMedium?.copyWith(
          fontSize: 15.5,
          fontWeight: FontWeight.w600,
          height: 1.25,
          color: warm ? WarmPaper.ink : colors.onSurface,
        ),
      ),
      subtitle: Text(
        error ?? status?.label ?? '加载中…',
        style: theme.textTheme.bodySmall?.copyWith(
          fontSize: 12.5,
          fontWeight: FontWeight.w400,
          color: muted,
        ),
      ),
      trailing: error == null
          ? const WarmChevron()
          : TextButton(onPressed: refresh, child: const Text('重试')),
      onTap: () async {
        await Navigator.push<void>(
          context,
          MaterialPageRoute(builder: (_) => AdSkipSettingsPage(bridge: bridge)),
        );
        if (mounted) refresh();
      },
    );
  }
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
    PaperHaptics.tick();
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
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final warm = isWarmToday(context);
    final ink = warm ? WarmPaper.ink : colors.onSurface;
    final muted = warm ? WarmPaper.inkMuted : colors.onSurfaceVariant;
    final info = status;
    final toggleValue = info != null ? (pending ?? info.adSkipEnabled) : false;

    return PopScope(
      canPop: !saving,
      child: Scaffold(
        appBar: AppBar(title: const Text('开屏跳过')),
        body: SafeArea(
          top: false,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final horizontalPad = ((constraints.maxWidth - 720) / 2).clamp(
                20.0,
                double.infinity,
              );
              return CustomScrollView(
                physics: const TautBouncingScrollPhysics(
                  parent: AlwaysScrollableScrollPhysics(),
                ),
                slivers: [
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(
                      horizontalPad,
                      16,
                      horizontalPad,
                      info != null ? 12 : 16,
                    ),
                    sliver: SliverToBoxAdapter(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (error != null)
                            WarmGroupedCard(
                              child: Padding(
                                padding: const EdgeInsets.all(16),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        error!,
                                        style: theme.textTheme.bodyMedium
                                            ?.copyWith(color: colors.error),
                                      ),
                                    ),
                                    TextButton(
                                      onPressed: refresh,
                                      child: const Text('重试'),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          if (info == null && error == null)
                            WarmGroupedCard(
                              child: Padding(
                                padding: const EdgeInsets.all(20),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    DotMatrixLoader(
                                      size: 22,
                                      color: warm
                                          ? WarmPaper.ink
                                          : colors.primary,
                                    ),
                                    const SizedBox(width: 10),
                                    Text(
                                      '正在读取服务状态…',
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(color: muted),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          if (info != null) ...[
                            if (error != null) const SizedBox(height: 12),
                            WarmGroupedCard(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  ListTile(
                                    title: const Text('无障碍服务'),
                                    subtitle: Text(
                                      info.serviceLabel,
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(color: muted),
                                    ),
                                  ),
                                  if (!info.isReady)
                                    Padding(
                                      padding: const EdgeInsets.fromLTRB(
                                        16,
                                        0,
                                        16,
                                        14,
                                      ),
                                      child: Wrap(
                                        spacing: 8,
                                        runSpacing: 8,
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
                                  const WarmCardDivider(
                                    indent: 16,
                                    endIndent: 16,
                                  ),
                                  WarmGroupRow(
                                    minHeight: 58,
                                    title: Text(
                                      '后台保活（忽略电池优化）',
                                      style: theme.textTheme.bodyLarge
                                          ?.copyWith(
                                            fontSize: 15,
                                            fontWeight: FontWeight.w500,
                                            color: ink,
                                          ),
                                    ),
                                    trailing: _BatteryStatusPill(
                                      enabled:
                                          info.isIgnoringBatteryOptimizations,
                                    ),
                                    onTap: _openBatteryOptimization,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 12),
                            WarmGroupedCard(
                              child: WarmGroupRow(
                                minHeight: 68,
                                haptic: false,
                                title: Text(
                                  '全局开屏跳过',
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontSize: 15.5,
                                    fontWeight: FontWeight.w600,
                                    color: ink,
                                  ),
                                ),
                                subtitle: Text(
                                  '已自动跳过 ${info.skipCount} 次',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    fontSize: 12.5,
                                    color: muted,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                                trailing: WarmIosSwitch(
                                  value: toggleValue,
                                  onChanged: saving ? null : _toggle,
                                ),
                                onTap: saving
                                    ? null
                                    : () => _toggle(!toggleValue),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  if (info != null)
                    SliverPadding(
                      padding: EdgeInsets.fromLTRB(
                        horizontalPad,
                        0,
                        horizontalPad,
                        16,
                      ),
                      sliver: _AppList(
                        bridge: bridge,
                        initial: info.whitelistPackages,
                        onSaving: _listSaving,
                        enabled: pending == null,
                      ),
                    ),
                ],
              );
            },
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
    final colors = Theme.of(context).colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final warm = isWarmToday(context);
    final fg = enabled
        ? (dark ? const Color(0xFF4ADE80) : const Color(0xFF2E6F40))
        : (dark
              ? colors.onSurfaceVariant
              : (warm ? assistInk : colors.onSurface));
    final bg = enabled
        ? (dark ? const Color(0xFF192F23) : const Color(0xFFEAF3EC))
        : (dark
              ? colors.surfaceContainerHighest
              : (warm
                    ? const Color(0xFFEEEAE2)
                    : colors.surfaceContainerHighest));
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: const BorderRadius.all(Radius.circular(999)),
      ),
      child: Text(
        enabled ? '已开启' : '去设置',
        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: fg),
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
        _confirmed = next;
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
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final warm = isWarmToday(context);
    final muted = warm ? WarmPaper.inkMuted : colors.onSurfaceVariant;
    final searchFill = dark
        ? colors.surface
        : (warm ? WarmPaper.groove : colors.surfaceContainerHighest);
    final searchBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide.none,
    );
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
    final hasRows =
        _error == null && apps != null && apps.isNotEmpty && sorted.isNotEmpty;

    final headerSliver = SliverToBoxAdapter(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          const ListTile(title: Text('不跳过的应用')),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: TextField(
              decoration: InputDecoration(
                isDense: true,
                filled: true,
                fillColor: searchFill,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                prefixIcon: Icon(CupertinoIcons.search, size: 20, color: muted),
                hintText: '搜索名称或包名',
                border: searchBorder,
                enabledBorder: searchBorder,
                focusedBorder: searchBorder,
              ),
              onChanged: (value) =>
                  setState(() => _query = value.trim().toLowerCase()),
            ),
          ),
          if (_error != null || (apps != null && apps.isEmpty))
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(
                    child: Text(
                      _error ?? '暂无应用',
                      style: theme.textTheme.bodySmall?.copyWith(color: muted),
                    ),
                  ),
                  const SizedBox(width: 8),
                  TextButton(
                    onPressed: () {
                      setState(() {
                        _error = null;
                        _apps = null;
                      });
                      _load();
                    },
                    child: const Text('重试'),
                  ),
                ],
              ),
            )
          else if (apps == null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  DotMatrixLoader(
                    size: 22,
                    color: warm ? WarmPaper.ink : colors.primary,
                  ),
                  const SizedBox(width: 10),
                  Text(
                    '正在加载应用列表…',
                    style: theme.textTheme.bodySmall?.copyWith(color: muted),
                  ),
                ],
              ),
            )
          else if (sorted.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
              child: Center(
                child: Text(
                  '未找到应用',
                  style: theme.textTheme.bodySmall?.copyWith(color: muted),
                ),
              ),
            ),
        ],
      ),
    );

    return PopScope(
      canPop: !_writing,
      child: DecoratedSliver(
        decoration: WarmGroupedCard.backgroundDecoration(context),
        sliver: DecoratedSliver(
          position: DecorationPosition.foreground,
          decoration: WarmGroupedCard.foregroundDecoration(context),
          sliver: SliverMainAxisGroup(
            slivers: [
              headerSliver,
              if (hasRows)
                SliverList.builder(
                  itemCount: sorted.length,
                  itemBuilder: (context, i) {
                    final app = sorted[i];
                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (i > 0)
                          const WarmCardDivider(indent: 16, endIndent: 16),
                        Material(
                          type: MaterialType.transparency,
                          child: CheckboxListTile(
                            key: ValueKey(app.packageName),
                            title: Text(app.appName),
                            subtitle: Text(
                              app.isForcedProtected
                                  ? '${app.packageName} · 系统保护（不可取消）'
                                  : app.packageName,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: muted,
                              ),
                            ),
                            value: app.isForcedProtected || _checked(app.packageName),
                            onChanged: widget.enabled && !app.isForcedProtected
                                ? (value) => _change(app.packageName, value!)
                                : null,
                          ),
                        ),
                      ],
                    );
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }
}

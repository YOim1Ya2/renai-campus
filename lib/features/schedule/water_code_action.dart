import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/platform/assist_bridge.dart';
import '../../core/ui/actions.dart';
import '../../core/ui/assist_settings.dart';
import '../../core/ui/warm_glass_sheet.dart';
import '../../core/ui/warm_morph_card_dialog.dart';
import '../water/water_code_page.dart';

enum _Choice { accessibility, details, direct }

class WaterCodeTrigger {
  const WaterCodeTrigger({
    required this.sourceKey,
    required this.iconKey,
    required this.titleKey,
    required this.isMorphing,
    required this.launch,
  });

  /// Attach to the outer visual bounds of the card/tile that triggers the
  /// water-code dialog so its screen rect can be captured on tap.
  final GlobalKey sourceKey;

  /// Attach to the `38x38` water-drop badge inside the source tile so the
  /// shared GPU icon hero launches from the exact badge rect.
  final GlobalKey iconKey;

  /// Attach to the `'用水码'` title text inside the source tile so the shared
  /// GPU title hero launches from the exact text rect.
  final GlobalKey titleKey;

  /// True while the Container Transform modal route is open or animating out.
  final bool isMorphing;

  /// Launches the water-code flow with source card surface tokens and source
  /// title font size for the shared header Container Transform.
  final void Function({
    double sourceTitleFontSize,
    double sourceRadius,
    Color? sourceSurfaceColor,
    BorderSide? sourceBorderSide,
    BoxShadow? sourceShadow,
  }) launch;
}

class WaterCodeAction extends StatefulWidget {
  const WaterCodeAction({super.key, required this.bridge, required this.builder});
  final AssistBridge bridge;
  final Widget Function(WaterCodeTrigger) builder;

  @override
  State<WaterCodeAction> createState() => _WaterCodeActionState();
}

class _WaterCodeActionState extends State<WaterCodeAction>
    with WidgetsBindingObserver {
  final GlobalKey _sourceKey = GlobalKey();
  final GlobalKey _iconKey = GlobalKey();
  final GlobalKey _titleKey = GlobalKey();
  int _activeMorphs = 0;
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
      _refresh(_generation);
    }
    if (_task != null) _query(_task!, _generation, 9);
  }

  Future<void> _refresh(int generation) async {
    try {
      await widget.bridge.getStatus();
    } on AssistException catch (e) {
      if (mounted && generation == _generation) showMessage(context, e.message);
    }
  }

  // A resume may arrive while the previous query is still in flight.
  Future<void>? _inFlight;

  Future<void> _query(String id, int generation, int remaining) async {
    bool current() => generation == _generation && id == _task;
    final previous = _inFlight;
    if (previous != null) await previous;
    if (!mounted || !current()) return;
    final done = Completer<void>();
    _inFlight = done.future;
    try {
      final task = await widget.bridge.getWaterCodeTaskStatus(id);
      if (!mounted || !current()) return;
      if (task.taskId != id) {
        throw const AssistException('暂时无法确认辅助结果');
      }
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
        'service_disconnected' => '无障碍服务已断开',
        'manual_required' => '请在易校园手动操作',
        'target_not_found' => '未找到用水码入口',
        'acquire_unconfirmed' => '取码结果未确认，请查看易校园',
        'success' => switch (task.outcome) {
          'page_reached' => '已到达用水码页面，请手动取码',
          'acquired' => '已尝试取码，请在易校园查看',
          'already_available' => '请在易校园查看已有用水码',
          _ => '暂时无法确认辅助结果',
        },
        _ => '暂时无法确认辅助结果',
      };
      if (message != null) showMessage(context, message);
    } on AssistException catch (e) {
      if (!mounted || !current()) return;
      _task = null;
      showMessage(context, e.message);
    } finally {
      _inFlight = null;
      done.complete();
    }
  }

  void _handleMorphingChanged(bool active) {
    if (!mounted) return;
    setState(() {
      _activeMorphs = active
          ? _activeMorphs + 1
          : (_activeMorphs - 1).clamp(0, 999);
    });
  }

  Future<void> _launch({
    double sourceTitleFontSize = 15.0,
    double sourceRadius = 22.0,
    Color? sourceSurfaceColor,
    BorderSide? sourceBorderSide,
    BoxShadow? sourceShadow,
  }) async {
    if (_busy) return;
    _busy = true;
    _stopPolling();
    _task = null;
    _settings = false;
    final sourceRect = WarmMorphSource.rectForKey(_sourceKey);
    final sourceIconRect = WarmMorphSource.rectForKey(_iconKey);
    final sourceTitleRect = WarmMorphSource.rectForKey(_titleKey);
    final origin = sourceRect == null
        ? null
        : WarmMorphSource(
            sourceRect: sourceRect,
            sourceIconRect: sourceIconRect,
            sourceTitleRect: sourceTitleRect,
            sourceTitleFontSize: sourceTitleFontSize,
            sourceRadius: sourceRadius,
            sourceSurfaceColor: sourceSurfaceColor,
            sourceBorderSide: sourceBorderSide,
            sourceShadow: sourceShadow,
            onMorphingChanged: _handleMorphingChanged,
          );
    try {
      if (await openWaterCode(context, origin: origin)) return;
      var direct = false;
      while (mounted) {
        final before = _resumes;
        final result = await widget.bridge.launchWaterCode(
          autoTapAcquire: !direct,
          bypassAssist: direct,
        );
        if (!mounted) return;
        if (result.status == 'launched_direct') return;
        if (!direct &&
            result.status == 'launched_assisted' &&
            (result.taskId?.trim().isNotEmpty ?? false)) {
          _task = result.taskId;
          if (before != _resumes &&
              WidgetsBinding.instance.lifecycleState ==
                  AppLifecycleState.resumed) {
            _query(_task!, _generation, 9);
          }
          return;
        }
        final disconnected = result.status == 'service_disconnected';
        if (!direct &&
            (result.status == 'accessibility_required' || disconnected)) {
          final choice = await _authorize(disconnected);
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
          'launched_assisted' => '暂时无法确认辅助结果',
          _ => '暂时无法打开易校园，请稍后重试',
        });
        return;
      }
    } on AssistException catch (e) {
      if (mounted) showMessage(context, e.message);
    } finally {
      _busy = false;
    }
  }

  Future<_Choice?> _authorize(bool disconnected) async {
    bool? enabled;
    if (!disconnected) {
      try {
        enabled = (await widget.bridge.getStatus()).adSkipEnabled;
      } on AssistException catch (e) {
        if (e == AssistException.unsupported) rethrow;
      }
      if (!mounted) return null;
    }
    bool saving = false;
    String? error;
    return showWarmGlassSheet<_Choice>(
      context: context,
      barrierLabel: '关闭用水码辅助说明',
      semanticLabel: disconnected ? '无障碍服务未连接' : '启用用水码辅助',
      builder: (_) => StatefulBuilder(
        builder: (sheet, update) {
          final colors = Theme.of(sheet).colorScheme;
          void choose(_Choice choice) {
            if (!saving && ModalRoute.of(sheet)!.isCurrent) {
              Navigator.pop(sheet, choice);
            }
          }

          Future<void> toggle(bool value) async {
            if (saving) return;
            update(() {
              saving = true;
              error = null;
            });
            try {
              if (!await widget.bridge.setAdSkipEnabled(value)) {
                throw const AssistException('设置未保存');
              }
              if (!mounted || !sheet.mounted) return;
              enabled = value;
              try {
                final status = await widget.bridge.getStatus();
                enabled = status.adSkipEnabled;
              } on AssistException {
                error = '已保存，请在设置中刷新查看';
              }
            } on AssistException catch (e) {
              error = e.message;
            } finally {
              if (sheet.mounted) update(() => saving = false);
            }
          }

          return PopScope(
            canPop: !saving,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 4, 24, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    disconnected ? '无障碍服务未连接' : '启用用水码辅助',
                    style: Theme.of(sheet).textTheme.titleLarge?.copyWith(
                      color: colors.onSurface,
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (disconnected)
                    Text(
                      '若持续未连接，可尝试关闭后重新开启无障碍服务。',
                      style: TextStyle(color: colors.onSurfaceVariant),
                    )
                  else ...[
                    Text(
                      '服务会读取当前窗口控件，辅助进入用水码页面并尝试取码。若系统提示受限，可前往应用信息查看“允许受限设置”。',
                      style: TextStyle(color: colors.onSurfaceVariant),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '开启全局开屏跳过后，服务还会尝试跳过其他应用的开屏广告。',
                      style: TextStyle(color: colors.onSurfaceVariant),
                    ),
                    if (enabled == null)
                      Text(
                        '无法读取偏好，可在「我的 → 设置 → 开屏跳过」查看。',
                        style: TextStyle(color: colors.onSurfaceVariant),
                      )
                    else
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          '全局开屏跳过',
                          style: TextStyle(color: colors.onSurface),
                        ),
                        value: enabled!,
                        onChanged: saving ? null : toggle,
                      ),
                    if (error != null)
                      Text(error!, style: TextStyle(color: colors.error)),
                  ],
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: saving
                        ? null
                        : () => choose(_Choice.accessibility),
                    child: Text(disconnected ? '查看无障碍设置' : '去开启无障碍'),
                  ),
                  if (!disconnected)
                    OutlinedButton(
                      onPressed: saving ? null : () => choose(_Choice.details),
                      child: const Text('打开应用信息'),
                    ),
                  TextButton(
                    onPressed: saving ? null : () => choose(_Choice.direct),
                    child: const Text('先直接打开易校园'),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) => widget.builder(
    WaterCodeTrigger(
      sourceKey: _sourceKey,
      iconKey: _iconKey,
      titleKey: _titleKey,
      isMorphing: _activeMorphs > 0,
      launch: _launch,
    ),
  );
}

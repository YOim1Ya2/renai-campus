import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';

import '../../core/app_state.dart';
import '../../core/reminders/class_reminder_service.dart';
import '../../core/ui/actions.dart';
import '../../core/ui/paper_haptics.dart';
import '../../core/ui/paper_pressable.dart';
import '../../core/ui/portal_widgets.dart';
import '../../core/ui/taut_bouncing_scroll_physics.dart';
import '../../core/ui/warm_grouped_card.dart';
import '../../core/ui/warm_ios_switch.dart';
import '../../core/ui/warm_paper_dialog.dart';
import '../../core/ui/warm_scroll_edge_fade.dart';
import '../../core/ui/warm_segmented_control.dart';
import '../../theme/palette.dart';

class ClassReminderScreen extends StatefulWidget {
  const ClassReminderScreen({
    super.key,
    required this.state,
    this.service = const ClassReminderService(),
  });

  final AppState state;
  final ClassReminderService service;

  @override
  State<ClassReminderScreen> createState() => _ClassReminderScreenState();
}

class _ClassReminderScreenState extends State<ClassReminderScreen>
    with WidgetsBindingObserver {
  ClassReminderStatus _status = const ClassReminderStatus.fallback();
  bool _loading = true;
  bool _saving = false;
  bool _sendingTest = false;

  ClassReminderService get _service => widget.service;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_loadStatus());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState lifecycleState) {
    if (lifecycleState == AppLifecycleState.resumed) {
      unawaited(_loadStatus());
    }
  }

  Future<void> _loadStatus() async {
    final next = await _service.getStatus();
    if (!mounted) return;
    setState(() {
      _status = next;
      _loading = false;
    });
  }

  Future<void> _toggleEnabled(bool value) async {
    if (_saving) return;
    PaperHaptics.tick();
    setState(() => _saving = true);
    try {
      if (value && !_status.notificationsEnabled) {
        final granted = await _service.requestNotificationPermission();
        if (!mounted) return;
        if (!granted) {
          await _loadStatus();
          if (!mounted) return;
          final goSettings = await showWarmPaperConfirmDialog(
            context: context,
            title: '需要开启系统通知权限',
            message: '系统通知权限尚未开启，无法弹出上课提醒横幅。请前往系统通知设置允许通知，并确认开启横幅与锁屏显示。',
            cancelLabel: '稍后再说',
            confirmLabel: '前往设置',
            semanticLabel: '需要开启系统通知权限',
            cardKey: const ValueKey('class-reminder-permission-dialog'),
          );
          if (goSettings && mounted) {
            await _openNotificationSettings();
          }
          return;
        }
      }

      final updated = await _service.updateSettings(enabled: value);
      if (!mounted) return;
      if (updated != null) {
        setState(() => _status = updated);
      } else {
        showMessage(context, '上课提醒设置未能保存，请稍后重试');
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  Future<void> _selectLeadMinutes(int minutes) async {
    if (_saving || minutes == _status.leadMinutes) return;
    PaperHaptics.tick();
    setState(() => _saving = true);
    try {
      final updated = await _service.updateSettings(leadMinutes: minutes);
      if (!mounted) return;
      if (updated != null) {
        setState(() => _status = updated);
      } else {
        showMessage(context, '提前时间未能保存，请稍后重试');
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  Future<void> _selectAlertMode(ClassReminderAlertMode mode) async {
    if (_saving || mode == _status.alertMode) return;
    PaperHaptics.tick();
    setState(() => _saving = true);
    try {
      final updated = await _service.updateSettings(alertMode: mode);
      if (!mounted) return;
      if (updated != null) {
        setState(() => _status = updated);
      } else {
        showMessage(context, '提醒方式未能保存，请稍后重试');
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  Future<void> _sendTestNotification() async {
    if (_sendingTest) return;
    PaperHaptics.tap();
    setState(() => _sendingTest = true);
    try {
      final result = await _service.sendTestNotification();
      if (!mounted) return;
      switch (result) {
        case TestNotificationResult.sent:
          showMessage(context, '测试通知已发送，请留意屏幕顶部横幅');
        case TestNotificationResult.notificationsDisabled:
          await _loadStatus();
          if (!mounted) return;
          final goSettings = await showWarmPaperConfirmDialog(
            context: context,
            title: '系统通知未开启',
            message: '请先允许「仁爱校园」发送通知，再重试发送测试横幅。',
            cancelLabel: '取消',
            confirmLabel: '前往设置',
            semanticLabel: '系统通知未开启',
          );
          if (goSettings && mounted) {
            await _openNotificationSettings();
          }
        case TestNotificationResult.unsupported:
          showMessage(context, '当前平台不支持原生上课提醒通知');
        case TestNotificationResult.failed:
          showMessage(context, '测试通知发送失败，请检查系统通知设置');
      }
    } finally {
      if (mounted) {
        setState(() => _sendingTest = false);
      }
    }
  }

  Future<void> _handleNotificationPermissionTap() async {
    PaperHaptics.tap();
    if (!_status.notificationsEnabled) {
      final granted = await _service.requestNotificationPermission();
      await _loadStatus();
      if (granted) {
        if (mounted) showMessage(context, '已开启系统通知权限');
        return;
      }
    }
    await _openNotificationSettings();
  }

  Future<void> _openNotificationSettings() async {
    final opened = await _service.openNotificationSettings();
    if (!opened && mounted) {
      showMessage(context, '未能打开系统通知设置，请在系统设置中找到「仁爱校园」');
    }
  }

  Future<void> _handleBatteryOptimizationTap() async {
    PaperHaptics.tap();
    final opened = await _service.requestIgnoreBatteryOptimizations();
    if (!opened && mounted) {
      showMessage(context, '未能打开电池优化设置，请在系统设置中手动放行「仁爱校园」');
    }
  }

  Widget _sectionHeading(BuildContext context, String text) {
    final colors = Theme.of(context).colorScheme;
    final warm = isWarmToday(context);
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 10),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w500,
          letterSpacing: 0.2,
          color: warm ? WarmPaper.inkSecondary : colors.onSurfaceVariant,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final warm = isWarmToday(context);
    final ink = warm ? WarmPaper.ink : colors.onSurface;
    final secondary = warm ? WarmPaper.inkSecondary : colors.onSurfaceVariant;
    final muted = warm ? WarmPaper.inkMuted : colors.onSurfaceVariant;
    final viewPadding = MediaQuery.viewPaddingOf(context);

    final okGreen = dark ? const Color(0xFF44C490) : const Color(0xFF1D8A5E);
    final warnAmber = dark ? const Color(0xFFFDBA74) : const Color(0xFFB45309);
    final warnBg = dark
        ? const Color(0x29F59E0B)
        : (warm ? const Color(0xFFFDF3E3) : const Color(0xFFFFF7ED));
    final warnBorder = dark
        ? const Color(0x3DF59E0B)
        : const Color(0x33B45309);

    final previewWellBg = dark
        ? Colors.white.withValues(alpha: 0.05)
        : (warm ? WarmPaper.groove : colors.surfaceContainerHighest);
    final previewWellBorder = dark
        ? Colors.white.withValues(alpha: 0.08)
        : (warm ? WarmPaper.hairline : colors.outlineVariant);

    final rowTitleStyle = theme.textTheme.titleMedium?.copyWith(
      fontSize: 15.5,
      fontWeight: FontWeight.w600,
      height: 1.25,
      color: ink,
    );
    final rowSubtitleStyle = theme.textTheme.bodySmall?.copyWith(
      fontSize: 12.5,
      fontWeight: FontWeight.w400,
      height: 1.45,
      color: muted,
    );

    final statusDotColor = _status.enabled ? okGreen : muted;
    final statusLabel = _loading
        ? '读取中…'
        : (_status.enabled ? '已开启' : '未开启');

    final nextReminder = _status.nextReminder;
    final previewTitle = nextReminder == null
        ? '近期暂无待提醒课程'
        : (_status.enabled
              ? nextReminder.previewHeadline
              : '预计 ${nextReminder.previewHeadline}');
    final previewSubtitle = nextReminder == null
        ? '同步课表后将自动扫描未来 14 天内的生效课程'
        : _status.enabled
        ? (nextReminder.classTime.isNotEmpty
              ? '上课时间 ${nextReminder.classTime} · 提前 ${_status.leadMinutes} 分钟'
              : '提前 ${_status.leadMinutes} 分钟顶部横幅提醒')
        : '当前总开关未开启，打开后将按上述时间自动提醒';

    return Scaffold(
      appBar: AppBar(title: const Text('上课提醒')),
      body: WarmScrollEdgeFade(
        child: SingleChildScrollView(
          physics: const TautBouncingScrollPhysics(
            parent: AlwaysScrollableScrollPhysics(),
          ),
          padding: EdgeInsets.fromLTRB(20, 12, 20, viewPadding.bottom + 28),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _sectionHeading(context, '提醒状态'),
                  WarmGroupedCard(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '上课通知弹窗',
                                      style: theme.textTheme.titleMedium
                                          ?.copyWith(
                                            fontSize: 16,
                                            fontWeight: FontWeight.w600,
                                            height: 1.25,
                                            color: ink,
                                          ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      '纯原生本地定时 · 顶部横幅直达课表',
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        color: muted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 12),
                              Padding(
                                padding: const EdgeInsets.only(top: 2),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      width: 6,
                                      height: 6,
                                      decoration: BoxDecoration(
                                        color: statusDotColor,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      statusLabel,
                                      key: const ValueKey(
                                        'class-reminder-status-badge',
                                      ),
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: _status.enabled
                                            ? FontWeight.w600
                                            : FontWeight.w500,
                                        color: statusDotColor,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          DecoratedBox(
                            key: const ValueKey('class-reminder-preview-card'),
                            decoration: ShapeDecoration(
                              color: previewWellBg,
                              shape: RoundedSuperellipseBorder(
                                borderRadius: BorderRadius.circular(14),
                                side: BorderSide(
                                  color: previewWellBorder,
                                  width: 0.6,
                                ),
                              ),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 12,
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.only(top: 1),
                                    child: Icon(
                                      nextReminder != null
                                          ? CupertinoIcons.bell_fill
                                          : CupertinoIcons.clock,
                                      size: 16,
                                      color: nextReminder != null &&
                                              _status.enabled
                                          ? okGreen
                                          : secondary,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          previewTitle,
                                          style: TextStyle(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w600,
                                            height: 1.35,
                                            color: ink,
                                            fontFeatures: const [
                                              FontFeature.tabularFigures(),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          previewSubtitle,
                                          style: TextStyle(
                                            fontSize: 12,
                                            height: 1.4,
                                            color: muted,
                                            fontFeatures: const [
                                              FontFeature.tabularFigures(),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          if (!_loading && !_status.notificationsEnabled) ...[
                            const SizedBox(height: 12),
                            PaperPressable(
                              key: const ValueKey(
                                'class-reminder-permission-banner',
                              ),
                              weight: PressWeight.light,
                              haptic: false,
                              borderRadius: BorderRadius.circular(14),
                              onTap: _handleNotificationPermissionTap,
                              child: DecoratedBox(
                                decoration: ShapeDecoration(
                                  color: warnBg,
                                  shape: RoundedSuperellipseBorder(
                                    borderRadius: BorderRadius.circular(14),
                                    side: BorderSide(
                                      color: warnBorder,
                                      width: 0.7,
                                    ),
                                  ),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 10,
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        CupertinoIcons
                                            .exclamationmark_triangle_fill,
                                        size: 15,
                                        color: warnAmber,
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          '系统通知权限未开启，点击去授权以正常弹出上课横幅',
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            height: 1.35,
                                            fontWeight: FontWeight.w500,
                                            color: warnAmber,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Icon(
                                        CupertinoIcons.chevron_right,
                                        size: 13,
                                        color: warnAmber,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 22),
                  _sectionHeading(context, '提醒配置'),
                  WarmGroupedCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        WarmGroupRow(
                          minHeight: 68,
                          haptic: false,
                          padding: const EdgeInsets.fromLTRB(16, 13, 16, 13),
                          leading: WarmIconBadge(
                            icon: CupertinoIcons.alarm,
                            background: Colors.transparent,
                            foreground: dark
                                ? const Color(0xFF6FD4B0)
                                : (warm ? WarmPaper.lesson : colors.primary),
                          ),
                          title: Text('开启上课提醒', style: rowTitleStyle),
                          subtitle: Text(
                            '课表更新、重开机或调整时区后自动重新同步',
                            style: rowSubtitleStyle,
                          ),
                          trailing: WarmIosSwitch(
                            key: const ValueKey(
                              'class-reminder-enabled-switch',
                            ),
                            value: _status.enabled,
                            onChanged: _saving ? null : _toggleEnabled,
                          ),
                          onTap: _saving
                              ? null
                              : () => _toggleEnabled(!_status.enabled),
                        ),
                        const WarmCardDivider(indent: 16, endIndent: 16),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 13, 16, 15),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      '提前提醒时间',
                                      style: theme.textTheme.titleSmall
                                          ?.copyWith(
                                            fontSize: 14.5,
                                            fontWeight: FontWeight.w600,
                                            color: ink,
                                          ),
                                    ),
                                  ),
                                  Text(
                                    '提前 ${_status.leadMinutes} 分钟',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w500,
                                      color: muted,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              WarmSegmentedControl<int>(
                                key: const ValueKey(
                                  'class-reminder-lead-control',
                                ),
                                value: _status.leadMinutes,
                                enabled: !_saving,
                                tabularFigures: true,
                                options: [
                                  for (final m
                                      in ClassReminderService.leadMinuteOptions)
                                    WarmSegmentOption(
                                      key: ValueKey('lead-minute-$m'),
                                      value: m,
                                      label: '$m分',
                                    ),
                                ],
                                onChanged: _selectLeadMinutes,
                              ),
                            ],
                          ),
                        ),
                        const WarmCardDivider(indent: 16, endIndent: 16),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 13, 16, 15),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                '提醒方式',
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w600,
                                  color: ink,
                                ),
                              ),
                              const SizedBox(height: 10),
                              WarmSegmentedControl<ClassReminderAlertMode>(
                                key: const ValueKey(
                                  'class-reminder-mode-control',
                                ),
                                value: _status.alertMode,
                                enabled: !_saving,
                                options: [
                                  for (final mode
                                      in ClassReminderAlertMode.values)
                                    WarmSegmentOption(
                                      key: ValueKey(
                                        'alert-mode-${mode.wireValue}',
                                      ),
                                      value: mode,
                                      label: mode.label,
                                    ),
                                ],
                                onChanged: _selectAlertMode,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 22),
                  _sectionHeading(context, '测试与保活自检'),
                  WarmGroupedCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        WarmGroupRow(
                          key: const ValueKey('class-reminder-test-button'),
                          minHeight: 70,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 13,
                          ),
                          leading: WarmIconBadge(
                            icon: CupertinoIcons.paperplane,
                            background: Colors.transparent,
                            foreground: dark
                                ? const Color(0xFF5EA4F2)
                                : (warm
                                      ? const Color(0xFF2F7AD1)
                                      : colors.primary),
                          ),
                          title: Text('发送测试通知', style: rowTitleStyle),
                          subtitle: Text(
                            '立即弹出一条示例高优先级横幅，点击可验证直达课表',
                            style: rowSubtitleStyle,
                          ),
                          trailing: _sendingTest
                              ? Text(
                                  '发送中…',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: muted,
                                  ),
                                )
                              : const WarmChevron(),
                          onTap: _sendingTest ? null : _sendTestNotification,
                        ),
                        const WarmCardDivider(indent: 52, endIndent: 16),
                        WarmGroupRow(
                          key: const ValueKey(
                            'class-reminder-notification-permission',
                          ),
                          minHeight: 72,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 13,
                          ),
                          leading: WarmIconBadge(
                            icon: CupertinoIcons.bell,
                            background: Colors.transparent,
                            foreground: _status.notificationsEnabled
                                ? okGreen
                                : warnAmber,
                          ),
                          title: Text('系统通知权限', style: rowTitleStyle),
                          subtitle: Text(
                            '国产手机请同时确认开启「横幅/悬浮通知」与「锁屏通知」',
                            style: rowSubtitleStyle,
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                _status.notificationsEnabled ? '已开启' : '未开启',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: _status.notificationsEnabled
                                      ? okGreen
                                      : warnAmber,
                                ),
                              ),
                              const SizedBox(width: 4),
                              const WarmChevron(),
                            ],
                          ),
                          onTap: _handleNotificationPermissionTap,
                        ),
                        const WarmCardDivider(indent: 52, endIndent: 16),
                        WarmGroupRow(
                          key: const ValueKey(
                            'class-reminder-battery-optimization',
                          ),
                          minHeight: 72,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 13,
                          ),
                          leading: WarmIconBadge(
                            icon: CupertinoIcons.battery_charging,
                            background: Colors.transparent,
                            foreground: _status.isIgnoringBatteryOptimizations
                                ? okGreen
                                : secondary,
                          ),
                          title: Text('后台保活（忽略电池优化）', style: rowTitleStyle),
                          subtitle: Text(
                            '不申请敏感精准闹钟权限，开启忽略电池优化可显著提升后台准时率',
                            style: rowSubtitleStyle,
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                _status.isIgnoringBatteryOptimizations
                                    ? '已开启'
                                    : '未开启',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight:
                                      _status.isIgnoringBatteryOptimizations
                                      ? FontWeight.w600
                                      : FontWeight.w500,
                                  color: _status.isIgnoringBatteryOptimizations
                                      ? okGreen
                                      : muted,
                                ),
                              ),
                              const SizedBox(width: 4),
                              const WarmChevron(),
                            ],
                          ),
                          onTap: _handleBatteryOptimizationTap,
                        ),
                      ],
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

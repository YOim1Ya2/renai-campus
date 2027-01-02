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

    final okGreen = dark ? const Color(0xFF34D399) : const Color(0xFF157A4B);
    final warnAmber = dark ? const Color(0xFFFDBA74) : const Color(0xFFB45309);
    final warnBg = dark
        ? const Color(0x29F59E0B)
        : (warm ? const Color(0xFFFDF3E3) : const Color(0xFFFFF7ED));
    final warnBorder = dark
        ? const Color(0x3DF59E0B)
        : const Color(0x33B45309);

    final previewWellBg = dark
        ? Colors.white.withValues(alpha: 0.045)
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

    final nextReminder = _status.nextReminder;
    final String? ticketEyebrow = nextReminder == null
        ? null
        : (_status.enabled
              ? '${nextReminder.triggerText} 提醒'
              : '预计 ${nextReminder.triggerText} 提醒');
    final String? ticketCourseTitle = nextReminder == null
        ? null
        : (nextReminder.concurrentCount > 1
              ? '${nextReminder.courseName} 等 ${nextReminder.concurrentCount} 门'
              : nextReminder.courseName);
    final String ticketMeta = nextReminder == null
        ? ''
        : [
            if (nextReminder.room.isNotEmpty) nextReminder.room,
            if (nextReminder.classTime.isNotEmpty) nextReminder.classTime,
          ].join(' · ');

    Widget statusIndicator({
      required bool active,
      required String label,
      bool warnWhenInactive = false,
    }) {
      final color = active
          ? okGreen
          : (warnWhenInactive ? warnAmber : muted);
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 5.5,
            height: 5.5,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: active || warnWhenInactive
                  ? FontWeight.w600
                  : FontWeight.w500,
              color: color,
            ),
          ),
        ],
      );
    }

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
                  WarmGroupedCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        WarmGroupRow(
                          minHeight: 58,
                          haptic: false,
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                          leading: WarmIconBadge(
                            icon: CupertinoIcons.alarm,
                            background: Colors.transparent,
                            foreground: _status.enabled ? okGreen : muted,
                          ),
                          title: Text(
                            '开启上课提醒',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              height: 1.25,
                              color: ink,
                            ),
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
                        Padding(
                          padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              AnimatedOpacity(
                                opacity: _status.enabled || nextReminder == null
                                    ? 1.0
                                    : 0.62,
                                duration: const Duration(milliseconds: 180),
                                child: DecoratedBox(
                                  key: const ValueKey(
                                    'class-reminder-preview-card',
                                  ),
                                  decoration: ShapeDecoration(
                                    color: previewWellBg,
                                    shape: RoundedSuperellipseBorder(
                                      borderRadius: BorderRadius.circular(14),
                                      side: BorderSide(
                                        color: previewWellBorder,
                                        width: 0.7,
                                      ),
                                    ),
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 12,
                                    ),
                                    child: nextReminder == null
                                        ? Row(
                                            children: [
                                              Icon(
                                                CupertinoIcons.clock,
                                                size: 15,
                                                color: muted,
                                              ),
                                              const SizedBox(width: 8),
                                              Expanded(
                                                child: Text(
                                                  _loading
                                                      ? '正在读取课表…'
                                                      : '近期暂无待提醒课程',
                                                  style: TextStyle(
                                                    fontSize: 13,
                                                    fontWeight: FontWeight.w500,
                                                    color: muted,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          )
                                        : Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Row(
                                                children: [
                                                  Container(
                                                    width: 6,
                                                    height: 6,
                                                    decoration: BoxDecoration(
                                                      color: _status.enabled
                                                          ? okGreen
                                                          : muted,
                                                      shape: BoxShape.circle,
                                                    ),
                                                  ),
                                                  const SizedBox(width: 6),
                                                  Expanded(
                                                    child: Text(
                                                      ticketEyebrow!,
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: TextStyle(
                                                        fontSize: 12,
                                                        fontWeight:
                                                            FontWeight.w600,
                                                        color: _status.enabled
                                                            ? okGreen
                                                            : secondary,
                                                        fontFeatures: const [
                                                          FontFeature.tabularFigures(),
                                                        ],
                                                      ),
                                                    ),
                                                  ),
                                                  const SizedBox(width: 8),
                                                  Text(
                                                    '提前 ${_status.leadMinutes} 分钟',
                                                    style: TextStyle(
                                                      fontSize: 11.5,
                                                      fontWeight:
                                                          FontWeight.w500,
                                                      color: muted,
                                                      fontFeatures: const [
                                                        FontFeature.tabularFigures(),
                                                      ],
                                                    ),
                                                  ),
                                                ],
                                              ),
                                              const SizedBox(height: 6),
                                              Text(
                                                ticketCourseTitle!,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontSize: 15.5,
                                                  fontWeight: FontWeight.w600,
                                                  height: 1.3,
                                                  color: ink,
                                                ),
                                              ),
                                              if (ticketMeta.isNotEmpty) ...[
                                                const SizedBox(height: 3),
                                                Text(
                                                  ticketMeta,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    fontSize: 12.5,
                                                    height: 1.35,
                                                    color: secondary,
                                                    fontFeatures: const [
                                                      FontFeature.tabularFigures(),
                                                    ],
                                                  ),
                                                ),
                                              ],
                                            ],
                                          ),
                                  ),
                                ),
                              ),
                              if (!_loading &&
                                  !_status.notificationsEnabled) ...[
                                const SizedBox(height: 10),
                                PaperPressable(
                                  key: const ValueKey(
                                    'class-reminder-permission-banner',
                                  ),
                                  weight: PressWeight.light,
                                  haptic: false,
                                  borderRadius: BorderRadius.circular(12),
                                  onTap: _handleNotificationPermissionTap,
                                  child: DecoratedBox(
                                    decoration: ShapeDecoration(
                                      color: warnBg,
                                      shape: RoundedSuperellipseBorder(
                                        borderRadius: BorderRadius.circular(12),
                                        side: BorderSide(
                                          color: warnBorder,
                                          width: 0.7,
                                        ),
                                      ),
                                    ),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 9,
                                      ),
                                      child: Row(
                                        children: [
                                          Icon(
                                            CupertinoIcons
                                                .exclamationmark_circle,
                                            size: 15,
                                            color: warnAmber,
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Text(
                                              '通知权限未开启，点击前往授权',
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
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  _sectionHeading(context, '提醒配置'),
                  AnimatedOpacity(
                    opacity: _status.enabled ? 1.0 : 0.62,
                    duration: const Duration(milliseconds: 180),
                    child: WarmGroupedCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 14, 16, 15),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  '提前提醒时间',
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w600,
                                    color: ink,
                                  ),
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
                                        in ClassReminderService
                                            .leadMinuteOptions)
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
                            padding: const EdgeInsets.fromLTRB(16, 14, 16, 15),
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
                  ),
                  const SizedBox(height: 20),
                  _sectionHeading(context, '测试与权限'),
                  WarmGroupedCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        WarmGroupRow(
                          key: const ValueKey('class-reminder-test-button'),
                          minHeight: 54,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 12,
                          ),
                          leading: WarmIconBadge(
                            icon: CupertinoIcons.paperplane,
                            background: Colors.transparent,
                            foreground: ink,
                          ),
                          title: Text('发送测试通知', style: rowTitleStyle),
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
                          minHeight: 54,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 12,
                          ),
                          leading: WarmIconBadge(
                            icon: CupertinoIcons.bell,
                            background: Colors.transparent,
                            foreground: _status.notificationsEnabled
                                ? okGreen
                                : warnAmber,
                          ),
                          title: Text('系统通知权限', style: rowTitleStyle),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              statusIndicator(
                                active: _status.notificationsEnabled,
                                label: _status.notificationsEnabled
                                    ? '已开启'
                                    : '未开启',
                                warnWhenInactive: true,
                              ),
                              const SizedBox(width: 6),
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
                          minHeight: 54,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 12,
                          ),
                          leading: WarmIconBadge(
                            icon: CupertinoIcons.bolt,
                            background: Colors.transparent,
                            foreground: _status.isIgnoringBatteryOptimizations
                                ? okGreen
                                : secondary,
                          ),
                          title: Text('后台保活', style: rowTitleStyle),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              statusIndicator(
                                active: _status.isIgnoringBatteryOptimizations,
                                label: _status.isIgnoringBatteryOptimizations
                                    ? '已开启'
                                    : '未开启',
                              ),
                              const SizedBox(width: 6),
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

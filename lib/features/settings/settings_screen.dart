import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show MethodChannel;

import '../../core/app_state.dart';
import '../../core/platform/app_icon_bridge.dart';
import '../../core/platform/assist_bridge.dart';
import '../../core/platform/timetable_tools_bridge.dart';
import '../../core/reminders/class_reminder_service.dart';
import '../../core/ui/actions.dart';
import '../../core/ui/ambient_surface_scope.dart';
import '../../core/ui/app_update_dialog.dart';
import '../../core/ui/assist_settings.dart';
import '../../core/ui/dot_matrix_loader.dart';
import '../../core/ui/paper_haptics.dart';
import '../../core/ui/paper_pressable.dart';
import '../../core/ui/portal_widgets.dart';
import '../../core/ui/taut_bouncing_scroll_physics.dart';
import '../../core/ui/theme_shockwave_overlay.dart';
import '../../core/ui/warm_grouped_card.dart';
import '../../core/ui/warm_ios_switch.dart';
import '../../core/ui/warm_paper_dialog.dart';
import '../../core/ui/warm_scroll_edge_fade.dart';
import '../../core/ui/warm_segmented_control.dart';
import '../../data/app_update_service.dart';
import '../../theme/palette.dart';
import '../water/water_code.dart';
import '../water/water_code_cache.dart';
import 'ambient_background_page.dart';
import 'app_icon_settings_screen.dart';
import 'class_reminder_screen.dart';
import 'desktop_widgets_screen.dart';
import 'timetable_slots_page.dart';

part 'ad_skip_settings_page.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, required this.state, this.updateService});
  final AppState state;
  final AppUpdateService? updateService;

  static const _nativeChannel = MethodChannel('newclass/native');
  static const _expressChannel = MethodChannel('renai_campus/express_module');

  Future<void> _clearEverything(BuildContext context) async {
    final confirmed = await showWarmPaperConfirmDialog(
      context: context,
      title: '退出并清除全部数据？',
      message: '将清空教务账号、本地课表与成绩缓存、个性化外观设置、用水码链接及已绑定的快递账号，操作无法撤销。',
      cancelLabel: '取消',
      confirmLabel: '确认清除',
      tone: WarmConfirmTone.destructive,
      semanticLabel: '退出并清除全部数据？',
      cardKey: const ValueKey('settings-clear-confirm-card'),
      cancelKey: const ValueKey('settings-clear-confirm-cancel'),
      confirmKey: const ValueKey('settings-clear-confirm-submit'),
    );
    if (confirmed) {
      final previousBgPath = state.timetableBackground.imagePath;
      await state.clearSession(clearCache: true);
      if (previousBgPath != null && previousBgPath.isNotEmpty) {
        unawaited(
          const MethodChannelTimetableToolsBridge().deleteBackgroundImage(
            previousBgPath,
          ),
        );
      }
      WaterCodeSessionCache.instance.clearAndBumpGeneration();
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        try {
          await WaterCodeBridge.clearUrl();
        } catch (_) {}
        try {
          await _expressChannel.invokeMethod<bool>('clearAllData');
        } catch (_) {}
      }
      try {
        await _nativeChannel.invokeMethod<void>('clearCookies', {
          'url': 'http://jwgl.tjrac.edu.cn',
        });
      } catch (_) {}
    }
  }

  Future<void> _logoutKeepingData(BuildContext context) async {
    final confirmed = await showWarmPaperConfirmDialog(
      context: context,
      title: '退出登录？',
      message: '已缓存的课表与考试安排仍会保留供离线查看，重新登录后可继续同步最新数据。',
      cancelLabel: '取消',
      confirmLabel: '确认退出',
      semanticLabel: '退出登录？',
      cardKey: const ValueKey('settings-logout-confirm-card'),
      cancelKey: const ValueKey('settings-logout-confirm-cancel'),
      confirmKey: const ValueKey('settings-logout-confirm-submit'),
    );
    if (confirmed) {
      await state.clearSession();
    }
  }

  Future<void> _configure(BuildContext context, bool enabled, int days) async {
    final ok = await state.configureReminder(enabled, days);
    if (!ok && context.mounted) showMessage(context, '考前提醒设置未保存，请重试');
  }

  String _slotsSummary() {
    final slots = state.slots;
    if (slots.isEmpty) return '';
    final firstStart = slots.first.timeRange.split('-').first.trim();
    final lastParts = slots.last.timeRange.split('-');
    final lastEnd = (lastParts.length > 1 ? lastParts.last : lastParts.first)
        .trim();
    return '$firstStart–$lastEnd';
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
    final rawReminderTerm = state.examMeta?.termLabel.trim() ?? '';
    final reminderTerm = rawReminderTerm
        .replaceAll(RegExp(r'\s*学年\s*[·•]\s*'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    final canClear =
        state.hasSession ||
        state.schedule != null ||
        state.gradeMeta != null ||
        state.examMeta != null;
    final isAndroid =
        !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

    final mediaPadding = MediaQuery.paddingOf(context);

    final rowTitleStyle = theme.textTheme.titleMedium?.copyWith(
      fontSize: 15.5,
      fontWeight: FontWeight.w600,
      height: 1.25,
      color: ink,
    );
    final rowSubtitleStyle = theme.textTheme.bodySmall?.copyWith(
      fontSize: 12.5,
      fontWeight: FontWeight.w400,
      color: muted,
    );

    final page = WarmScrollEdgeFade(
      topKey: const ValueKey('settings-top-fade'),
      bottomKey: const ValueKey('settings-bottom-fade'),
      child: SingleChildScrollView(
        key: const PageStorageKey<String>('settings-scroll'),
        physics: const TautBouncingScrollPhysics(
          parent: AlwaysScrollableScrollPhysics(),
        ),
        padding: EdgeInsets.fromLTRB(
          20,
          mediaPadding.top + 16,
          20,
          mediaPadding.bottom + 88,
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('设置', style: warmPageTitleStyle(context)),
                const SizedBox(height: 18),
                _SessionCard(
                  state: state,
                  canClear: canClear,
                  onLogoutKeep: () => _logoutKeepingData(context),
                  onClearAll: () => _clearEverything(context),
                ),
                const SizedBox(height: 22),
                _section(context, '提醒与课表'),
                WarmGroupedCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      WarmGroupRow(
                        minHeight: 68,
                        haptic: false,
                        padding: const EdgeInsets.fromLTRB(16, 13, 16, 10),
                        leading: WarmIconBadge(
                          icon: CupertinoIcons.bell,
                          background: warm
                              ? WarmPaper.examBackground
                              : (dark
                                    ? const Color(0xFF3A2418)
                                    : WarmPaper.examBackground),
                          foreground: warm
                              ? WarmPaper.exam
                              : (dark
                                    ? const Color(0xFFFDBA74)
                                    : WarmPaper.exam),
                        ),
                        title: Text('考前提醒', style: rowTitleStyle),
                        subtitle: reminderTerm.isEmpty
                            ? null
                            : Text(reminderTerm, style: rowSubtitleStyle),
                        trailing: WarmIosSwitch(
                          key: const ValueKey('exam-reminder-switch'),
                          value: state.remindersEnabled,
                          onChanged: (value) {
                            PaperHaptics.tick();
                            _configure(context, value, state.reminderDays);
                          },
                        ),
                        onTap: () {
                          PaperHaptics.tick();
                          _configure(
                            context,
                            !state.remindersEnabled,
                            state.reminderDays,
                          );
                        },
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 2, 16, 14),
                        child: WarmSegmentedControl<int>(
                          value: state.reminderDays,
                          enabled: state.remindersEnabled,
                          tabularFigures: true,
                          options: const [
                            WarmSegmentOption(value: 1, label: '提前 1 天'),
                            WarmSegmentOption(value: 3, label: '提前 3 天'),
                            WarmSegmentOption(value: 7, label: '提前 7 天'),
                          ],
                          onChanged: (days) {
                            PaperHaptics.tick();
                            _configure(context, true, days);
                          },
                        ),
                      ),
                      if (isAndroid) ...[
                        const WarmCardDivider(indent: 52, endIndent: 16),
                        _ClassReminderEntryRow(
                          key: const ValueKey('settings-class-reminder'),
                          state: state,
                          rowTitleStyle: rowTitleStyle,
                          muted: muted,
                          dark: dark,
                          warm: warm,
                        ),
                        const WarmCardDivider(indent: 52, endIndent: 16),
                        _DesktopWidgetsEntryRow(
                          key: const ValueKey('pin-schedule-widget'),
                          state: state,
                          rowTitleStyle: rowTitleStyle,
                          muted: muted,
                          dark: dark,
                          warm: warm,
                        ),
                      ],
                      const WarmCardDivider(indent: 52, endIndent: 16),
                      WarmGroupRow(
                        minHeight: 68,
                        leading: WarmIconBadge(
                          icon: CupertinoIcons.clock,
                          background: dark
                              ? const Color(0xFF1A2E24)
                              : (warm
                                    ? WarmPaper.lessonBackground
                                    : colors.primaryContainer),
                          foreground: dark
                              ? const Color(0xFF6FD4B0)
                              : (warm
                                    ? WarmPaper.lesson
                                    : colors.onPrimaryContainer),
                        ),
                        title: Text('作息时间', style: rowTitleStyle),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              _slotsSummary(),
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w500,
                                color: muted,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                            const SizedBox(width: 4),
                            const WarmChevron(),
                          ],
                        ),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                            builder: (_) => TimetableSlotsPage(state: state),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 22),
                _section(context, '外观与触感'),
                WarmGroupedCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _ThemeModeSection(state: state),
                      const WarmCardDivider(indent: 16, endIndent: 16),
                      _PaletteMatrix(state: state),
                      const WarmCardDivider(indent: 16, endIndent: 16),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 13, 16, 15),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              '触感反馈',
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: ink,
                              ),
                            ),
                            const SizedBox(height: 10),
                            _HapticStrengthControl(state: state),
                          ],
                        ),
                      ),
                      const WarmCardDivider(indent: 16, endIndent: 16),
                      WarmGroupRow(
                        key: const ValueKey('reduce-glass-switch'),
                        minHeight: 64,
                        haptic: false,
                        title: Text('减弱玻璃透明效果', style: rowTitleStyle),
                        trailing: WarmIosSwitch(
                          value: state.reduceGlass,
                          onChanged: (value) {
                            PaperHaptics.tick();
                            state.setReduceGlass(value);
                          },
                        ),
                        onTap: () {
                          PaperHaptics.tick();
                          state.setReduceGlass(!state.reduceGlass);
                        },
                      ),
                      const WarmCardDivider(indent: 16, endIndent: 16),
                      _AppIconEntryRow(
                        key: const ValueKey('settings-app-icon'),
                        state: state,
                        rowTitleStyle: rowTitleStyle,
                        muted: muted,
                        dark: dark,
                        warm: warm,
                      ),
                      const WarmCardDivider(indent: 52, endIndent: 16),
                      _AmbientBackgroundEntryRow(
                        key: const ValueKey('settings-ambient-background'),
                        state: state,
                        rowTitleStyle: rowTitleStyle,
                        muted: muted,
                        dark: dark,
                        warm: warm,
                      ),
                    ],
                  ),
                ),
                if (isAndroid) ...[
                  const SizedBox(height: 22),
                  _section(context, '辅助与服务'),
                  const WarmGroupedCard(child: AdSkipSettingsTile()),
                ],
                const SizedBox(height: 22),
                _section(context, '关于与开源'),
                WarmGroupedCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _AppUpdateTile(
                        service: updateService,
                        titleStyle: rowTitleStyle,
                      ),
                      const WarmCardDivider(indent: 52, endIndent: 16),
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '仁爱校园 1.0.0 · ${defaultTargetPlatform == TargetPlatform.iOS ? 'iOS' : 'Android'}',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: ink,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                            const SizedBox(height: 8),
                            SelectableText(
                              '本项目基于 adnogpu/newclass（MIT）二次开发，保留原作者 Copyright (c) 2026 adnogpu 声明与完整 MIT 许可文本。',
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontSize: 12.5,
                                height: 1.5,
                                color: secondary,
                              ),
                            ),
                            const SizedBox(height: 6),
                            SelectableText(
                              '原生快递模块及液态玻璃组件致谢 Alansmaolt/SchedR（MIT，遵循其非商业使用政策）、njpemo/MaShangQu-APP（MIT）与 Kyant0/AndroidLiquidGlass（Apache-2.0），详见仓库 THIRD_PARTY_NOTICES.md。',
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontSize: 12.5,
                                height: 1.5,
                                color: secondary,
                              ),
                            ),
                            const SizedBox(height: 6),
                            SelectableText(
                              '天津仁爱学院一站式校园 App · 仅供个人学习与非商业自用，教务端仅执行只读查询。',
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontSize: 12.5,
                                height: 1.5,
                                color: muted,
                              ),
                            ),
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
      ),
    );

    return AmbientSurfaceScope.of(context)
        ? page
        : ColoredBox(color: colors.surface, child: page);
  }

  Widget _section(BuildContext context, String title) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 10),
      child: Text(title, style: warmSectionTitleStyle(context)),
    );
  }
}

class _ClassReminderEntryRow extends StatefulWidget {
  const _ClassReminderEntryRow({
    super.key,
    required this.state,
    required this.rowTitleStyle,
    required this.muted,
    required this.dark,
    required this.warm,
  });

  final AppState state;
  final TextStyle? rowTitleStyle;
  final Color muted;
  final bool dark;
  final bool warm;

  @override
  State<_ClassReminderEntryRow> createState() => _ClassReminderEntryRowState();
}

class _ClassReminderEntryRowState extends State<_ClassReminderEntryRow>
    with WidgetsBindingObserver {
  static const _service = ClassReminderService();
  ClassReminderStatus _status = const ClassReminderStatus.fallback();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_refreshStatus());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_refreshStatus());
    }
  }

  Future<void> _refreshStatus() async {
    final next = await _service.getStatus();
    if (mounted) {
      setState(() => _status = next);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final statusLabel = _status.enabled
        ? '提前 ${_status.leadMinutes} 分钟'
        : '未开启';
    return WarmGroupRow(
      minHeight: 68,
      leading: WarmIconBadge(
        icon: CupertinoIcons.alarm,
        background: Colors.transparent,
        foreground: widget.dark
            ? const Color(0xFF6FD4B0)
            : (widget.warm ? WarmPaper.lesson : colors.primary),
      ),
      title: Text('上课提醒', style: widget.rowTitleStyle),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            statusLabel,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
              color: widget.muted,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(width: 4),
          const WarmChevron(),
        ],
      ),
      onTap: () async {
        await Navigator.push<void>(
          context,
          MaterialPageRoute<void>(
            builder: (_) => ClassReminderScreen(state: widget.state),
          ),
        );
        if (mounted) unawaited(_refreshStatus());
      },
    );
  }
}

class _DesktopWidgetsEntryRow extends StatefulWidget {
  const _DesktopWidgetsEntryRow({
    super.key,
    required this.state,
    required this.rowTitleStyle,
    required this.muted,
    required this.dark,
    required this.warm,
  });

  final AppState state;
  final TextStyle? rowTitleStyle;
  final Color muted;
  final bool dark;
  final bool warm;

  @override
  State<_DesktopWidgetsEntryRow> createState() =>
      _DesktopWidgetsEntryRowState();
}

class _DesktopWidgetsEntryRowState extends State<_DesktopWidgetsEntryRow>
    with WidgetsBindingObserver {
  int _count = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_refreshCount());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_refreshCount());
    }
  }

  Future<void> _refreshCount() async {
    final count = await widget.state.getScheduleWidgetCount();
    if (mounted && count != _count) {
      setState(() => _count = count);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final statusLabel = _count > 0 ? '已添加 $_count 个' : '添加与引导';
    return WarmGroupRow(
      minHeight: 68,
      leading: WarmIconBadge(
        icon: CupertinoIcons.square_grid_2x2,
        background: widget.dark
            ? const Color(0xFF1F2B38)
            : (widget.warm ? const Color(0xFFEAF0F6) : colors.primaryContainer),
        foreground: widget.dark
            ? const Color(0xFF8FB8FF)
            : (widget.warm
                  ? const Color(0xFF355C87)
                  : colors.onPrimaryContainer),
      ),
      title: Text('桌面小组件', style: widget.rowTitleStyle),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            statusLabel,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
              color: widget.muted,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(width: 4),
          const WarmChevron(),
        ],
      ),
      onTap: () async {
        await Navigator.push<void>(
          context,
          MaterialPageRoute<void>(
            builder: (_) => DesktopWidgetsScreen(state: widget.state),
          ),
        );
        if (mounted) unawaited(_refreshCount());
      },
    );
  }
}

class _AppIconEntryRow extends StatefulWidget {
  const _AppIconEntryRow({
    super.key,
    required this.state,
    required this.rowTitleStyle,
    required this.muted,
    required this.dark,
    required this.warm,
  });

  final AppState state;
  final TextStyle? rowTitleStyle;
  final Color muted;
  final bool dark;
  final bool warm;

  @override
  State<_AppIconEntryRow> createState() => _AppIconEntryRowState();
}

class _AppIconEntryRowState extends State<_AppIconEntryRow>
    with WidgetsBindingObserver {
  static const _bridge = MethodChannelAppIconBridge();
  AppIconPreset _current = AppIconPreset.defaultIcon;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_refreshIcon());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_refreshIcon());
    }
  }

  Future<void> _refreshIcon() async {
    final preset = await _bridge.getCurrentIcon();
    if (mounted && preset != _current) {
      setState(() => _current = preset);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return WarmGroupRow(
      minHeight: 68,
      leading: WarmIconBadge(
        icon: CupertinoIcons.app_badge,
        background: widget.dark
            ? const Color(0xFF2C241A)
            : (widget.warm ? const Color(0xFFF3ECE2) : colors.primaryContainer),
        foreground: widget.dark
            ? const Color(0xFFF2C17E)
            : (widget.warm
                  ? const Color(0xFF8C5B23)
                  : colors.onPrimaryContainer),
      ),
      title: Text('桌面图标', style: widget.rowTitleStyle),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            _current.label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
              color: widget.muted,
            ),
          ),
          const SizedBox(width: 4),
          const WarmChevron(),
        ],
      ),
      onTap: () async {
        await Navigator.push<void>(
          context,
          MaterialPageRoute<void>(
            builder: (_) => AppIconSettingsScreen(state: widget.state),
          ),
        );
        if (mounted) unawaited(_refreshIcon());
      },
    );
  }
}

class _AmbientBackgroundEntryRow extends StatelessWidget {
  const _AmbientBackgroundEntryRow({
    super.key,
    required this.state,
    required this.rowTitleStyle,
    required this.muted,
    required this.dark,
    required this.warm,
  });

  final AppState state;
  final TextStyle? rowTitleStyle;
  final Color muted;
  final bool dark;
  final bool warm;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) {
        final statusLabel = state.ambientBackground.summaryLabel;
        return WarmGroupRow(
          minHeight: 68,
          leading: WarmIconBadge(
            icon: CupertinoIcons.sparkles,
            background: dark
                ? const Color(0xFF1F272B)
                : (warm ? const Color(0xFFE9ECEE) : colors.primaryContainer),
            foreground: dark
                ? const Color(0xFFA7C6D6)
                : (warm ? const Color(0xFF3E5C76) : colors.onPrimaryContainer),
          ),
          title: Text('动态背景', style: rowTitleStyle),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                statusLabel,
                key: const ValueKey('settings-ambient-background-status'),
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                  color: muted,
                ),
              ),
              const SizedBox(width: 4),
              const WarmChevron(),
            ],
          ),
          onTap: () => Navigator.push<void>(
            context,
            MaterialPageRoute<void>(
              builder: (_) => AmbientBackgroundPage(state: state),
            ),
          ),
        );
      },
    );
  }
}

class _AppUpdateTile extends StatefulWidget {
  const _AppUpdateTile({this.service, required this.titleStyle});

  final AppUpdateService? service;
  final TextStyle? titleStyle;

  @override
  State<_AppUpdateTile> createState() => _AppUpdateTileState();
}

class _AppUpdateTileState extends State<_AppUpdateTile> {
  late final AppUpdateService _service = widget.service ?? AppUpdateService();
  String _versionName = AppVersionInfo.fallback.versionName;
  bool _checking = false;

  @override
  void initState() {
    super.initState();
    _loadCurrentVersion();
  }

  Future<void> _loadCurrentVersion() async {
    final info = await _service.getCurrentVersion();
    if (!mounted || info.versionName == _versionName) return;
    setState(() => _versionName = info.versionName);
  }

  Future<void> _checkForUpdate() async {
    if (_checking) return;
    setState(() => _checking = true);
    final result = await _service.checkForUpdate(silent: false);
    if (!mounted) return;
    setState(() {
      _checking = false;
      _versionName = result.currentVersion.versionName;
    });

    switch (result.status) {
      case AppUpdateStatus.updateAvailable:
        final info = result.remoteInfo;
        if (info == null) return;
        await showAppUpdateDialog(
          context,
          info: info,
          currentVersion: result.currentVersion,
          allowIgnore: false,
          service: _service,
        );
      case AppUpdateStatus.upToDate:
      case AppUpdateStatus.ignored:
        showMessage(context, '当前已是最新版本');
      case AppUpdateStatus.unavailable:
        showMessage(context, '暂未获取到版本信息，请稍后再试');
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final warm = isWarmToday(context);
    final muted = warm ? WarmPaper.inkMuted : colors.onSurfaceVariant;

    return WarmGroupRow(
      key: const ValueKey('settings-check-update'),
      minHeight: 64,
      leading: WarmIconBadge(
        icon: CupertinoIcons.arrow_down_circle,
        background: dark
            ? const Color(0xFF1F2B38)
            : (warm ? const Color(0xFFEAF0F6) : colors.primaryContainer),
        foreground: dark
            ? const Color(0xFF8FB8FF)
            : (warm ? const Color(0xFF355C87) : colors.onPrimaryContainer),
      ),
      title: Text('检查更新', style: widget.titleStyle),
      trailing: _checking
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                DotMatrixLoader(size: 14, color: muted),
                const SizedBox(width: 6),
                Text(
                  '检查中…',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                    color: muted,
                  ),
                ),
              ],
            )
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'v$_versionName',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                    color: muted,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(width: 4),
                const WarmChevron(),
              ],
            ),
      onTap: _checking ? null : _checkForUpdate,
    );
  }
}

class _SessionCard extends StatelessWidget {
  const _SessionCard({
    required this.state,
    required this.canClear,
    required this.onLogoutKeep,
    required this.onClearAll,
  });

  final AppState state;
  final bool canClear;
  final VoidCallback onLogoutKeep;
  final VoidCallback onClearAll;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final warm = isWarmToday(context);
    final ink = warm ? WarmPaper.ink : colors.onSurface;
    final secondary = warm ? WarmPaper.inkSecondary : colors.onSurfaceVariant;
    final muted = warm ? WarmPaper.inkMuted : colors.onSurfaceVariant;
    final isNeutral =
        state.palette == AppPalette.warmPaper ||
        state.palette == AppPalette.mono;

    final badgeBg = state.hasSession
        ? (dark ? const Color(0xFF192F23) : WarmPaper.lessonBackground)
        : (dark
              ? Colors.white.withValues(alpha: 0.09)
              : (warm ? WarmPaper.groove : colors.surfaceContainerHighest));
    final badgeFg = state.hasSession
        ? (dark ? const Color(0xFF4ADE80) : WarmPaper.lesson)
        : secondary;

    if (!state.hasSession) {
      final primaryBg = dark
          ? (isNeutral ? const Color(0xFFE6E4DC) : colors.primary)
          : (isNeutral ? WarmPaper.ink : colors.primary);
      final primaryFg = dark
          ? (isNeutral ? const Color(0xFF181816) : colors.onPrimary)
          : (isNeutral ? WarmPaper.card : Colors.white);

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          WarmGroupedCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 15, 16, 14),
                  child: Row(
                    children: [
                      WarmIconBadge(
                        icon: CupertinoIcons.lock_open,
                        background: badgeBg,
                        foreground: badgeFg,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '未登录教务',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w600,
                                height: 1.25,
                                color: ink,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              '登录后同步课表、成绩与考试',
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontSize: 12.5,
                                color: muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                  child: PaperPressable(
                    key: const ValueKey('settings-login'),
                    weight: PressWeight.medium,
                    borderRadius: BorderRadius.circular(14),
                    onTap: state.busy
                        ? null
                        : () => openPortalLogin(context, state, showBack: true),
                    child: SizedBox(
                      height: 44,
                      child: DecoratedBox(
                        decoration: ShapeDecoration(
                          color: primaryBg,
                          shape: RoundedSuperellipseBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              CupertinoIcons.arrow_right_circle,
                              size: 18,
                              color: primaryFg,
                            ),
                            const SizedBox(width: 7),
                            Text(
                              '登录教务',
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w600,
                                color: primaryFg,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (canClear) ...[
            const SizedBox(height: 12),
            _DangerSessionAction(
              key: const ValueKey('settings-clear-all'),
              onTap: onClearAll,
            ),
          ],
        ],
      );
    }

    final pillBg = dark
        ? Colors.white.withValues(alpha: 0.09)
        : (warm ? WarmPaper.groove : colors.surfaceContainerHighest);
    final pillBorder = dark
        ? Colors.white.withValues(alpha: 0.10)
        : (warm ? WarmPaper.hairline : Colors.transparent);

    Widget actionPill({
      Key? key,
      required IconData icon,
      required String label,
      required VoidCallback? onTap,
      bool loading = false,
    }) {
      final enabled = onTap != null;
      return Expanded(
        child: Semantics(
          button: true,
          enabled: enabled,
          label: label,
          child: Opacity(
            opacity: enabled ? 1.0 : 0.45,
            child: PaperPressable(
              key: key,
              weight: PressWeight.light,
              borderRadius: BorderRadius.circular(12),
              onTap: onTap,
              child: SizedBox(
                height: 40,
                child: DecoratedBox(
                  decoration: ShapeDecoration(
                    color: pillBg,
                    shape: RoundedSuperellipseBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(color: pillBorder, width: 0.7),
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        SizedBox.square(
                          dimension: 16,
                          child: Center(
                            child: loading
                                ? DotMatrixLoader(size: 15, color: ink)
                                : Icon(icon, size: 16, color: ink),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: ink,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        WarmGroupedCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 15, 16, 14),
                child: Row(
                  children: [
                    WarmIconBadge(
                      icon: CupertinoIcons.checkmark_shield,
                      background: badgeBg,
                      foreground: badgeFg,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        '教务已登录',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w600,
                          height: 1.25,
                          color: ink,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const WarmCardDivider(indent: 16, endIndent: 16),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                child: Row(
                  children: [
                    actionPill(
                      key: const ValueKey('settings-login'),
                      icon: CupertinoIcons.arrow_right_circle,
                      label: '重新登录',
                      onTap: state.busy
                          ? null
                          : () => openPortalLogin(
                              context,
                              state,
                              showBack: true,
                              clearSavedCredentials: !state.sessionExpired,
                            ),
                    ),
                    const SizedBox(width: 10),
                    actionPill(
                      icon: CupertinoIcons.arrow_clockwise,
                      label: '刷新数据',
                      loading: state.busy,
                      onTap: state.busy
                          ? null
                          : () => runPortalAction(
                              context,
                              state,
                              state.refreshAll,
                              success: '课表、成绩和考试已刷新',
                            ),
                    ),
                  ],
                ),
              ),
              const WarmCardDivider(indent: 16, endIndent: 16),
              _SessionLogoutRow(onTap: onLogoutKeep),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _DangerSessionAction(
          key: const ValueKey('settings-clear-all'),
          onTap: canClear ? onClearAll : null,
        ),
      ],
    );
  }
}

class _SessionLogoutRow extends StatelessWidget {
  const _SessionLogoutRow({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final warm = isWarmToday(context);
    final foreground = warm ? WarmPaper.inkSecondary : colors.onSurfaceVariant;

    return Semantics(
      button: true,
      label: '退出登录（保留课表）',
      child: PaperPressable(
        key: const ValueKey('settings-clear-session'),
        weight: PressWeight.light,
        haptic: false,
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(22)),
        onTap: () {
          PaperHaptics.tick();
          onTap();
        },
        child: SizedBox(
          height: 48,
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    CupertinoIcons.square_arrow_right,
                    size: 17,
                    color: foreground,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '退出登录（保留课表）',
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w500,
                      height: 1.2,
                      color: foreground,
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

class _DangerSessionAction extends StatelessWidget {
  const _DangerSessionAction({super.key, required this.onTap});

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final danger = dark ? const Color(0xFFFFB4AB) : const Color(0xFFA52E2A);
    final background = AmbientSurfaceScope.cardColor(
      context,
      dark ? const Color(0xFF1F1F1D) : WarmPaper.card,
    );
    final enabled = onTap != null;

    return Semantics(
      button: true,
      enabled: enabled,
      label: '退出并清除全部数据',
      child: Opacity(
        opacity: enabled ? 1.0 : 0.45,
        child: PaperPressable(
          weight: PressWeight.light,
          borderRadius: BorderRadius.circular(18),
          haptic: false,
          onTap: enabled
              ? () {
                  PaperHaptics.tick();
                  onTap!();
                }
              : null,
          child: SizedBox(
            height: 50,
            child: DecoratedBox(
              decoration: ShapeDecoration(
                color: background,
                shape: RoundedSuperellipseBorder(
                  borderRadius: BorderRadius.circular(18),
                  side: BorderSide(
                    color: danger.withValues(alpha: 0.22),
                    width: 0.6,
                  ),
                ),
              ),
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(CupertinoIcons.trash, size: 18, color: danger),
                      const SizedBox(width: 7),
                      Text(
                        '退出并清除全部数据',
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                          height: 1.2,
                          color: danger,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ThemeModeSection extends StatefulWidget {
  const _ThemeModeSection({required this.state});
  final AppState state;

  @override
  State<_ThemeModeSection> createState() => _ThemeModeSectionState();
}

class _ThemeModeSectionState extends State<_ThemeModeSection> {
  final GlobalKey _controlKey = GlobalKey();

  bool _effectiveDark(AppThemeMode mode, bool platformDark) => switch (mode) {
    AppThemeMode.system => platformDark,
    AppThemeMode.light => false,
    AppThemeMode.dark => true,
  };

  Offset _segmentOrigin(AppThemeMode next) {
    final box = _controlKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return Offset.zero;
    final idx = AppThemeMode.values.indexOf(next);
    final segWidth = (box.size.width - 6) / AppThemeMode.values.length;
    return box.localToGlobal(
      Offset(3 + segWidth * (idx + 0.5), box.size.height / 2),
    );
  }

  void _selectThemeMode(BuildContext context, AppThemeMode next) {
    final current = widget.state.themeMode;
    if (current == next) return;
    final platformDark =
        MediaQuery.platformBrightnessOf(context) == Brightness.dark;
    final wasDark = _effectiveDark(current, platformDark);
    final willBeDark = _effectiveDark(next, platformDark);

    if (wasDark != willBeDark) {
      final origin = _segmentOrigin(next);
      final host = ThemeShockwaveHost.maybeOf(context);
      if (host != null) {
        host.trigger(
          origin,
          () => widget.state.setThemeMode(next),
          toDark: willBeDark,
        );
      } else {
        PaperHaptics.confirm();
        widget.state.setThemeMode(next);
      }
    } else {
      PaperHaptics.tick();
      widget.state.setThemeMode(next);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final warm = isWarmToday(context);
    final ink = warm ? WarmPaper.ink : colors.onSurface;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 13, 16, 15),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '深色模式',
            style: theme.textTheme.titleSmall?.copyWith(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: ink,
            ),
          ),
          const SizedBox(height: 10),
          KeyedSubtree(
            key: const ValueKey('theme-mode-control'),
            child: WarmSegmentedControl<AppThemeMode>(
              key: _controlKey,
              value: widget.state.themeMode,
              options: [
                for (final mode in AppThemeMode.values)
                  WarmSegmentOption(
                    value: mode,
                    label: mode.label,
                    key: ValueKey('theme-mode-${mode.name}'),
                  ),
              ],
              onChanged: (next) => _selectThemeMode(context, next),
            ),
          ),
        ],
      ),
    );
  }
}

class _PaletteMatrix extends StatelessWidget {
  const _PaletteMatrix({required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) {
    final others = AppPalette.values
        .where((p) => p != AppPalette.standard)
        .toList(growable: false);

    return Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _PaletteTile(
            state: state,
            palette: AppPalette.standard,
            fullWidth: true,
          ),
          for (var i = 0; i < others.length; i += 2) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _PaletteTile(
                    state: state,
                    palette: others[i],
                    fullWidth: false,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: i + 1 < others.length
                      ? _PaletteTile(
                          state: state,
                          palette: others[i + 1],
                          fullWidth: false,
                        )
                      : const SizedBox.shrink(),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _PaletteTile extends StatelessWidget {
  const _PaletteTile({
    required this.state,
    required this.palette,
    required this.fullWidth,
  });

  final AppState state;
  final AppPalette palette;
  final bool fullWidth;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final warm = isWarmToday(context);
    final selected = state.palette == palette;
    final tone = dark ? palette.dark : palette.light;
    final isNeutral =
        palette == AppPalette.warmPaper || palette == AppPalette.mono;

    final Color activeBorder;
    if (isNeutral) {
      activeBorder = dark
          ? Colors.white.withValues(alpha: 0.72)
          : WarmPaper.ink;
    } else {
      activeBorder = tone.accent;
    }

    final Color bgColor;
    if (selected) {
      if (isNeutral) {
        bgColor = dark
            ? Colors.white.withValues(alpha: 0.10)
            : (warm
                  ? WarmPaper.groove.withValues(alpha: 0.72)
                  : colors.surfaceContainerHighest);
      } else {
        bgColor = tone.accent.withValues(alpha: dark ? 0.16 : 0.09);
      }
    } else {
      bgColor = dark
          ? Colors.white.withValues(alpha: 0.04)
          : (warm
                ? WarmPaper.groove.withValues(alpha: 0.42)
                : colors.surfaceContainerHighest.withValues(alpha: 0.55));
    }

    final borderColor = selected
        ? activeBorder
        : (dark
              ? Colors.white.withValues(alpha: 0.09)
              : (warm
                    ? WarmPaper.hairline
                    : colors.outlineVariant.withValues(alpha: 0.7)));
    final labelColor = selected
        ? (warm ? WarmPaper.ink : colors.onSurface)
        : (warm ? WarmPaper.inkSecondary : colors.onSurfaceVariant);

    return Builder(
      builder: (tileContext) => Semantics(
        button: true,
        selected: selected,
        label: palette.label,
        child: PaperPressable(
          key: ValueKey('palette-${palette.name}'),
          weight: PressWeight.light,
          haptic: false,
          borderRadius: BorderRadius.circular(14),
          onTap: () {
            if (state.palette == palette) return;
            final box = tileContext.findRenderObject() as RenderBox?;
            final origin = box != null && box.hasSize
                ? box.localToGlobal(box.size.center(Offset.zero))
                : Offset.zero;
            final host = ThemeShockwaveHost.maybeOf(tileContext);
            if (host != null) {
              host.trigger(
                origin,
                () => state.setPalette(palette),
                toDark: dark,
              );
            } else {
              PaperHaptics.confirm();
              state.setPalette(palette);
            }
          },
          child: DecoratedBox(
            decoration: ShapeDecoration(
              color: bgColor,
              shape: RoundedSuperellipseBorder(
                borderRadius: BorderRadius.circular(14),
                side: BorderSide(
                  color: borderColor,
                  width: selected ? 1.5 : 0.8,
                ),
              ),
            ),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: 12,
                vertical: fullWidth ? 12 : 11,
              ),
              child: Row(
                children: [
                  _DualPaletteSwatch(tone: tone, darkPreview: dark),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      palette.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: selected
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: labelColor,
                      ),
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

class _DualPaletteSwatch extends StatelessWidget {
  const _DualPaletteSwatch({required this.tone, required this.darkPreview});

  final PaletteColors tone;
  final bool darkPreview;

  @override
  Widget build(BuildContext context) {
    final borderColor = darkPreview
        ? Colors.white.withValues(alpha: 0.18)
        : const Color(0x1F181816);
    return SizedBox.square(
      dimension: 24,
      child: DecoratedBox(
        decoration: ShapeDecoration(
          color: tone.paper,
          shape: RoundedSuperellipseBorder(
            borderRadius: BorderRadius.circular(7),
            side: BorderSide(color: borderColor, width: 0.8),
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(6.5),
          child: Stack(
            children: [
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: 9,
                child: ColoredBox(color: tone.header),
              ),
              Center(
                child: Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: tone.accent,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: darkPreview
                          ? Colors.black.withValues(alpha: 0.25)
                          : Colors.white.withValues(alpha: 0.7),
                      width: 1,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HapticStrengthControl extends StatelessWidget {
  const _HapticStrengthControl({required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<HapticStrength>(
      valueListenable: PaperHaptics.strength,
      builder: (context, current, _) {
        return WarmSegmentedControl<HapticStrength>(
          value: current,
          options: [
            for (final level in HapticStrength.values)
              WarmSegmentOption(
                value: level,
                label: level.label,
                key: ValueKey('haptic-${level.name}'),
              ),
          ],
          onChanged: (level) {
            PaperHaptics.preview(level);
            state.setHapticStrength(level);
          },
        );
      },
    );
  }
}

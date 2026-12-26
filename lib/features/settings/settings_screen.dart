import 'package:flutter/material.dart';

import '../../core/app_state.dart';
import '../../core/platform/assist_bridge.dart';
import '../../core/ui/actions.dart';
import '../../core/ui/assist_settings.dart';
import '../../core/ui/dot_matrix_loader.dart';
import '../../core/ui/paper_haptics.dart';
import '../../core/ui/paper_pressable.dart';
import '../../core/ui/portal_widgets.dart';
import '../../core/ui/taut_bouncing_scroll_physics.dart';
import '../../core/ui/theme_shockwave_overlay.dart';
import '../../core/ui/warm_grouped_card.dart';
import '../../core/ui/warm_ios_switch.dart';
import '../../core/ui/warm_segmented_control.dart';
import '../../theme/palette.dart';
import '../campus/campus_screen.dart';
import 'timetable_slots_page.dart';

part 'ad_skip_settings_page.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, required this.state});
  final AppState state;

  Future<void> _clearEverything(BuildContext context) async {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('清除会话与本地缓存'),
        content: const Text(
          '将删除保存的教务 Cookie 以及所有学期的周次校准、手动课程、本地修改和待确认记录、课表、成绩、考试缓存、提醒关闭记录和桌面小组件数据。确定继续？',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('取消'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 42),
              padding: const EdgeInsets.symmetric(horizontal: 18),
              backgroundColor: dark
                  ? const Color(0xFF4A1D1B)
                  : const Color(0xFFC62828),
              foregroundColor: dark ? const Color(0xFFFFB4AB) : Colors.white,
            ),
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('确认清除'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      PaperHaptics.confirm();
      await state.clearSession(clearCache: true);
    }
  }

  Future<void> _configure(BuildContext context, bool enabled, int days) async {
    final ok = await state.configureReminder(enabled, days);
    if (!ok && context.mounted) showMessage(context, '考前提醒设置未保存，请重试');
  }

  Future<void> _pin(BuildContext context) async {
    final ok = await state.pinSchedule();
    if (!context.mounted) return;
    showMessage(
      context,
      ok
          ? '已请求添加「今日课表」组件；若没有弹窗请在桌面长按添加'
          : '请长按桌面空白处 → 小组件 → 仁爱校园 → 今日课表',
    );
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
    final canClear =
        state.hasSession ||
        state.schedule != null ||
        state.gradeMeta != null ||
        state.examMeta != null;

    final mediaPadding = MediaQuery.paddingOf(context);
    final fadeColor = colors.surface;
    final topFadeHeight = mediaPadding.top > 0 ? mediaPadding.top + 20.0 : 14.0;
    final bottomFadeHeight = mediaPadding.bottom > 0
        ? mediaPadding.bottom + 8.0
        : 0.0;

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

    final pinPillBg = dark
        ? Colors.white.withValues(alpha: 0.09)
        : (warm ? WarmPaper.groove : colors.primaryContainer);
    final pinPillFg = dark
        ? colors.onSurface
        : (warm ? WarmPaper.ink : colors.onPrimaryContainer);
    final pinPillBorder = dark
        ? Colors.white.withValues(alpha: 0.10)
        : (warm ? WarmPaper.hairline : Colors.transparent);

    final page = Stack(
      children: [
        SingleChildScrollView(
          key: const PageStorageKey<String>('settings-scroll'),
          physics: const TautBouncingScrollPhysics(
            parent: AlwaysScrollableScrollPhysics(),
          ),
          padding: EdgeInsets.fromLTRB(
            20,
            mediaPadding.top + 16,
            20,
            mediaPadding.bottom + 12,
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
                            icon: Icons.notifications_active_outlined,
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
                          subtitle: Text(
                            '仅使用最近同步的考试安排${state.examMeta == null ? '' : '\n${state.examMeta!.termLabel}'}',
                            style: rowSubtitleStyle,
                          ),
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
                        const WarmCardDivider(indent: 68, endIndent: 16),
                        WarmGroupRow(
                          minHeight: 68,
                          leading: WarmIconBadge(
                            icon: Icons.widgets_outlined,
                            background: dark
                                ? const Color(0xFF1F2B38)
                                : (warm
                                      ? const Color(0xFFEAF0F6)
                                      : colors.primaryContainer),
                            foreground: dark
                                ? const Color(0xFF8FB8FF)
                                : (warm
                                      ? const Color(0xFF355C87)
                                      : colors.onPrimaryContainer),
                          ),
                          title: Text('添加「今日课表」到桌面', style: rowTitleStyle),
                          subtitle: Text('桌面直接查看今日课程', style: rowSubtitleStyle),
                          trailing: Semantics(
                            button: true,
                            label: '添加',
                            child: PaperPressable(
                              key: const ValueKey('pin-schedule-widget'),
                              weight: PressWeight.light,
                              borderRadius: BorderRadius.circular(12),
                              onTap: () => _pin(context),
                              child: DecoratedBox(
                                decoration: ShapeDecoration(
                                  color: pinPillBg,
                                  shape: RoundedSuperellipseBorder(
                                    borderRadius: BorderRadius.circular(12),
                                    side: BorderSide(
                                      color: pinPillBorder,
                                      width: 0.7,
                                    ),
                                  ),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 8,
                                  ),
                                  child: Text(
                                    '添加',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: pinPillFg,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const WarmCardDivider(indent: 68, endIndent: 16),
                        WarmGroupRow(
                          minHeight: 68,
                          leading: WarmIconBadge(
                            icon: Icons.schedule_rounded,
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
                          title: Text('作息时间（第 1–12 节）', style: rowTitleStyle),
                          subtitle: Text('自定义每节课上下课时间', style: rowSubtitleStyle),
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
                        _DarkModeRow(state: state),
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
                      ],
                    ),
                  ),
                  const SizedBox(height: 22),
                  _section(context, '辅助与服务'),
                  WarmGroupedCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const AdSkipSettingsTile(),
                        const WarmCardDivider(indent: 68, endIndent: 16),
                        WarmGroupRow(
                          key: const ValueKey('settings-campus'),
                          minHeight: 68,
                          leading: WarmIconBadge(
                            icon: Icons.account_balance_outlined,
                            background: warm
                                ? const Color(0xFFF2ECE1)
                                : (dark
                                      ? const Color(0xFF30281F)
                                      : colors.primaryContainer),
                            foreground: warm
                                ? const Color(0xFF7A5C38)
                                : (dark
                                      ? const Color(0xFFDFBA88)
                                      : colors.onPrimaryContainer),
                          ),
                          title: Text('校园', style: rowTitleStyle),
                          subtitle: Text('成绩、考试安排、易校园服务', style: rowSubtitleStyle),
                          trailing: const WarmChevron(),
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute<void>(
                              builder: (_) => CampusScreen(state: state),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 22),
                  _section(context, '关于与开源'),
                  WarmGroupedCard(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '仁爱校园 1.0.0 · Android',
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
                            '本项目基于 adnogpu/newclass（MIT License）二次开发，保留原作者 Copyright (c) 2026 adnogpu 声明与完整 MIT 许可文本。',
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontSize: 12.5,
                              height: 1.5,
                              color: secondary,
                            ),
                          ),
                          const SizedBox(height: 6),
                          SelectableText(
                            '天津仁爱学院一站式校园 App · 仅进行课表、成绩、考试等只读查询。',
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontSize: 12.5,
                              height: 1.5,
                              color: muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: topFadeHeight,
          child: IgnorePointer(
            child: DecoratedBox(
              key: const ValueKey('settings-top-fade'),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: mediaPadding.top > 0
                      ? [
                          fadeColor,
                          fadeColor.withValues(alpha: 0.82),
                          fadeColor.withValues(alpha: 0.0),
                        ]
                      : [
                          fadeColor.withValues(alpha: 0.82),
                          fadeColor.withValues(alpha: 0.0),
                        ],
                  stops: mediaPadding.top > 0
                      ? [0.0, mediaPadding.top / topFadeHeight, 1.0]
                      : const [0.0, 1.0],
                ),
              ),
            ),
          ),
        ),
        if (bottomFadeHeight > 0)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: bottomFadeHeight,
            child: IgnorePointer(
              child: DecoratedBox(
                key: const ValueKey('settings-bottom-fade'),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      fadeColor.withValues(alpha: 0.0),
                      fadeColor.withValues(alpha: 0.56),
                      fadeColor.withValues(alpha: 0.88),
                    ],
                    stops: const [0.0, 0.45, 1.0],
                  ),
                ),
              ),
            ),
          ),
      ],
    );

    return ColoredBox(color: colors.surface, child: page);
  }

  Widget _section(BuildContext context, String title) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 10),
      child: Text(title, style: warmSectionTitleStyle(context)),
    );
  }
}

class _SessionCard extends StatelessWidget {
  const _SessionCard({
    required this.state,
    required this.canClear,
    required this.onClearAll,
  });

  final AppState state;
  final bool canClear;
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
    final dangerColor = dark
        ? const Color(0xFFFFB4AB)
        : const Color(0xFFC62828);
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

      return WarmGroupedCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 15, 16, 14),
              child: Row(
                children: [
                  WarmIconBadge(
                    icon: Icons.lock_open_outlined,
                    background: badgeBg,
                    foreground: badgeFg,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '尚未登录教务',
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
                onTap: () => openPortalLogin(context, state, showBack: false),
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
                        Icon(Icons.login_rounded, size: 18, color: primaryFg),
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
            if (canClear) ...[
              const WarmCardDivider(indent: 16, endIndent: 16),
              PaperPressable(
                weight: PressWeight.light,
                borderRadius: const BorderRadius.vertical(
                  bottom: Radius.circular(22),
                ),
                onTap: onClearAll,
                child: SizedBox(
                  height: 44,
                  child: Center(
                    child: Text(
                      '退出并清除缓存',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: dangerColor,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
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
                        Icon(icon, size: 16, color: ink),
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

    return WarmGroupedCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 15, 16, 14),
            child: Row(
              children: [
                WarmIconBadge(
                  icon: Icons.verified_user_outlined,
                  background: badgeBg,
                  foreground: badgeFg,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '教务会话已保存',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w600,
                          height: 1.25,
                          color: ink,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '仅保存会话 Cookie，不存密码',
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
          const WarmCardDivider(indent: 16, endIndent: 16),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Row(
              children: [
                actionPill(
                  key: const ValueKey('settings-login'),
                  icon: Icons.login_rounded,
                  label: '重新登录教务',
                  onTap: () => openPortalLogin(context, state, showBack: true),
                ),
                const SizedBox(width: 10),
                actionPill(
                  icon: Icons.refresh_rounded,
                  label: '刷新全部数据',
                  onTap: state.busy
                      ? null
                      : () => openPortalLogin(context, state),
                ),
              ],
            ),
          ),
          const WarmCardDivider(indent: 16, endIndent: 16),
          SizedBox(
            height: 44,
            child: Row(
              children: [
                Expanded(
                  child: PaperPressable(
                    key: const ValueKey('settings-clear-session'),
                    weight: PressWeight.light,
                    haptic: false,
                    borderRadius: const BorderRadius.only(
                      bottomLeft: Radius.circular(22),
                    ),
                    onTap: () {
                      PaperHaptics.confirm();
                      state.clearSession();
                    },
                    child: Center(
                      child: Text(
                        '清除会话 Cookie',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: secondary,
                        ),
                      ),
                    ),
                  ),
                ),
                Container(
                  width: 0.5,
                  height: 18,
                  color: warmCardDividerColor(context),
                ),
                Expanded(
                  child: PaperPressable(
                    weight: PressWeight.light,
                    borderRadius: const BorderRadius.only(
                      bottomRight: Radius.circular(22),
                    ),
                    onTap: canClear ? onClearAll : null,
                    child: Center(
                      child: Text(
                        '退出并清除缓存',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: dangerColor,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DarkModeRow extends StatefulWidget {
  const _DarkModeRow({required this.state});
  final AppState state;

  @override
  State<_DarkModeRow> createState() => _DarkModeRowState();
}

class _DarkModeRowState extends State<_DarkModeRow> {
  final GlobalKey _switchKey = GlobalKey();

  void _triggerDarkMode(BuildContext context, bool value) {
    final switchBox =
        _switchKey.currentContext?.findRenderObject() as RenderBox?;
    final origin = switchBox != null && switchBox.hasSize
        ? switchBox.localToGlobal(switchBox.size.center(Offset.zero))
        : Offset.zero;
    final host = ThemeShockwaveHost.maybeOf(context);
    if (host != null) {
      host.trigger(
        origin,
        () => widget.state.setDarkMode(value),
        toDark: value,
      );
    } else {
      PaperHaptics.confirm();
      widget.state.setDarkMode(value);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final warm = isWarmToday(context);

    return WarmGroupRow(
      key: const ValueKey('dark-mode-switch'),
      minHeight: 64,
      haptic: false,
      leading: WarmIconBadge(
        icon: widget.state.darkModeEnabled
            ? Icons.dark_mode_rounded
            : Icons.light_mode_rounded,
        background: dark
            ? const Color(0xFF282336)
            : (warm ? const Color(0xFFF4EDE0) : colors.primaryContainer),
        foreground: dark
            ? const Color(0xFFC3A6FF)
            : (warm ? const Color(0xFF9A6B26) : colors.onPrimaryContainer),
      ),
      title: Text(
        '深色模式',
        style: theme.textTheme.titleMedium?.copyWith(
          fontSize: 15.5,
          fontWeight: FontWeight.w600,
          height: 1.25,
          color: warm ? WarmPaper.ink : colors.onSurface,
        ),
      ),
      trailing: WarmIosSwitch(
        key: _switchKey,
        value: widget.state.darkModeEnabled,
        onChanged: (value) => _triggerDarkMode(context, value),
      ),
      onTap: () => _triggerDarkMode(context, !widget.state.darkModeEnabled),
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
    final tone = state.darkModeEnabled ? palette.dark : palette.light;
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
                toDark: state.darkModeEnabled,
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
                  _DualPaletteSwatch(tone: tone, darkPreview: state.darkModeEnabled),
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
  const _DualPaletteSwatch({
    required this.tone,
    required this.darkPreview,
  });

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

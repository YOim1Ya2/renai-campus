import 'package:flutter/material.dart';

import '../../core/models/schedule_data.dart';
import '../../theme/palette.dart';
import '../../core/app_state.dart';
import '../../core/ui/actions.dart';
import '../../core/ui/dot_matrix_loader.dart';
import '../../core/ui/paper_haptics.dart';
import '../../core/ui/portal_widgets.dart';
import '../../core/ui/taut_bouncing_scroll_physics.dart';
import '../../core/ui/theme_shockwave_overlay.dart';
import '../../core/platform/assist_bridge.dart';
import '../../core/ui/assist_settings.dart';
import '../campus/campus_screen.dart';

part 'ad_skip_settings_page.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, required this.state});
  final AppState state;

  Future<void> _editSlot(BuildContext context, int section, ScheduleSlot slot) async {
    final parts = slot.timeRange.split('-');
    TimeOfDay parse(String v, TimeOfDay fallback) {
      final p = v.trim().split(':');
      final h = int.tryParse(p.first);
      final m = p.length > 1 ? int.tryParse(p[1]) : null;
      return h == null || m == null ? fallback : TimeOfDay(hour: h.clamp(0, 23), minute: m.clamp(0, 59));
    }
    final start = await showTimePicker(context: context, initialTime: parse(parts.first, const TimeOfDay(hour: 8, minute: 0)), helpText: '第 $section 节开始时间');
    if (start == null || !context.mounted) return;
    final end = await showTimePicker(context: context, initialTime: parse(parts.length > 1 ? parts[1] : '09:00', const TimeOfDay(hour: 9, minute: 0)), helpText: '第 $section 节结束时间');
    if (end == null) return;
    String fmt(TimeOfDay t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
    if (fmt(start).compareTo(fmt(end)) >= 0) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('结束时间必须晚于开始时间')));
      return;
    }
    final saved = await state.updateSlot(section, fmt(start), fmt(end));
    if (!saved && context.mounted) showMessage(context, '作息未保存，请重试');
  }

  Future<void> _clearEverything(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('清除会话与本地缓存'),
        content: const Text('将删除保存的教务 Cookie 以及所有学期的周次校准、手动课程、本地修改和待确认记录、课表、成绩、考试缓存、提醒关闭记录和桌面小组件数据。确定继续？'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialog, false), child: const Text('取消')),
          FilledButton(onPressed: () => Navigator.pop(dialog, true), child: const Text('确认清除')),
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
    showMessage(context, ok ? '已请求添加「今日课表」组件；若没有弹窗请在桌面长按添加' : '请长按桌面空白处 → 小组件 → 仁爱校园 → 今日课表');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final warm = isWarmToday(context);
    final muted = warm ? WarmPaper.inkMuted : colors.onSurfaceVariant;
    final secondary = warm ? WarmPaper.inkSecondary : colors.onSurfaceVariant;
    final hairline = warm
        ? WarmPaper.border.withValues(alpha: 0.7)
        : colors.outlineVariant;
    final slotBadgeBg = warm
        ? WarmPaper.groove
        : colors.surfaceContainerHighest;
    final slotInk = warm ? WarmPaper.ink : colors.onSurface;
    final canClear = state.hasSession ||
        state.schedule != null ||
        state.gradeMeta != null ||
        state.examMeta != null;

    Widget slotGroupLabel(String label) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.6,
          color: muted,
        ),
      ),
    );

    final slotChildren = <Widget>[];
    for (var i = 0; i < state.slots.length; i++) {
      final slot = state.slots[i];
      final section = slot.sections.first;
      if (section == 1) {
        slotChildren.add(slotGroupLabel('上午'));
      } else if (section == 5) {
        slotChildren.add(slotGroupLabel('下午'));
      } else if (section == 9) {
        slotChildren.add(slotGroupLabel('晚上'));
      } else {
        slotChildren.add(
          Divider(height: 1, thickness: 0.5, indent: 52, color: hairline),
        );
      }
      slotChildren.add(
        ListTile(
          dense: true,
          visualDensity: VisualDensity.compact,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 0,
          ),
          key: ValueKey('slot-$section'),
          leading: Container(
            width: 26,
            height: 26,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: slotBadgeBg,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              '$section',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: slotInk,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          title: Text(
            '第 $section 节',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: slotInk,
            ),
          ),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                slot.timeRange,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: secondary,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(width: 6),
              Icon(Icons.edit_outlined, size: 16, color: muted),
            ],
          ),
          onTap: () => _editSlot(context, section, slot),
        ),
      );
    }

    return SafeArea(
      bottom: false,
      child: ListView(
        physics: const TautBouncingScrollPhysics(
          parent: AlwaysScrollableScrollPhysics(),
        ),
        padding: EdgeInsets.fromLTRB(
          20,
          16,
          20,
          MediaQuery.paddingOf(context).bottom + 4,
        ),
        children: [
          Text('设置', style: theme.textTheme.headlineSmall),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(
                        state.hasSession
                            ? Icons.verified_user_outlined
                            : Icons.lock_open_outlined,
                        size: 20,
                        color: slotInk,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          state.hasSession ? '教务会话已保存' : '尚未登录教务',
                          style: theme.textTheme.titleMedium,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    state.hasSession
                        ? '仅保存会话 Cookie，不存密码'
                        : '登录后同步课表、成绩与考试',
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 12.5,
                      color: muted,
                    ),
                  ),
                  const SizedBox(height: 14),
                  FilledButton.icon(
                    key: const ValueKey('settings-login'),
                    onPressed: () => openPortalLogin(
                      context,
                      state,
                      showBack: state.hasSession,
                    ),
                    icon: const Icon(Icons.login_rounded, size: 19),
                    label: Text(state.hasSession ? '重新登录教务' : '登录教务'),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    alignment: WrapAlignment.start,
                    children: [
                      OutlinedButton.icon(
                        key: const ValueKey('settings-clear-session'),
                        style: OutlinedButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          minimumSize: const Size(0, 36),
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          textStyle: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        onPressed: state.hasSession
                            ? () {
                                PaperHaptics.confirm();
                                state.clearSession();
                              }
                            : null,
                        icon: const Icon(Icons.logout_rounded, size: 15),
                        label: const Text('清除会话 Cookie'),
                      ),
                      TextButton(
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          minimumSize: const Size(0, 36),
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          textStyle: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        onPressed: canClear
                            ? () => _clearEverything(context)
                            : null,
                        child: const Text('退出并清除缓存'),
                      ),
                      TextButton(
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          minimumSize: const Size(0, 36),
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          textStyle: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        onPressed: state.hasSession && !state.busy
                            ? () => openPortalLogin(context, state)
                            : null,
                        child: const Text('刷新全部数据'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),
          Card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SwitchListTile(
                  key: const ValueKey('exam-reminder-switch'),
                  title: const Text('考前提醒'),
                  subtitle: Text(
                    '仅使用最近同步的考试安排${state.examMeta == null ? '' : '\n${state.examMeta!.termLabel}'}',
                    style: theme.textTheme.bodySmall?.copyWith(color: muted),
                  ),
                  value: state.remindersEnabled,
                  onChanged: (value) {
                    PaperHaptics.tick();
                    _configure(context, value, state.reminderDays);
                  },
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: Wrap(
                    spacing: 8,
                    children: [
                      for (final days in [1, 3, 7])
                        ChoiceChip(
                          label: Text(
                            '提前 $days 天',
                            style: const TextStyle(
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                          selected: state.reminderDays == days,
                          onSelected: !state.remindersEnabled
                              ? null
                              : (_) {
                                  PaperHaptics.tick();
                                  _configure(context, true, days);
                                },
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          const AdSkipSettingsTile(),
          const SizedBox(height: 20),
          _section(context, '应用主题'),
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Builder(
                  builder: (switchContext) => SwitchListTile(
                    key: const ValueKey('dark-mode-switch'),
                    title: const Text('深色模式'),
                    value: state.darkModeEnabled,
                    onChanged: (value) {
                      final box =
                          switchContext.findRenderObject() as RenderBox?;
                      final origin = box != null && box.hasSize
                          ? box.localToGlobal(
                              Offset(
                                box.size.width - 36,
                                box.size.height / 2,
                              ),
                            )
                          : Offset.zero;
                      final host = ThemeShockwaveHost.maybeOf(switchContext);
                      if (host != null) {
                        host.trigger(
                          origin,
                          () => state.setDarkMode(value),
                          toDark: value,
                        );
                      } else {
                        PaperHaptics.confirm();
                        state.setDarkMode(value);
                      }
                    },
                  ),
                ),
                Divider(height: 1, thickness: 0.5, color: hairline),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final p in AppPalette.values)
                        Builder(
                          builder: (chipContext) => ChoiceChip(
                            key: ValueKey('palette-${p.name}'),
                            selected: state.palette == p,
                            label: Text(p.label),
                            avatar: CircleAvatar(
                              backgroundColor: state.darkModeEnabled
                                  ? p.dark.accent
                                  : p.light.accent,
                            ),
                            onSelected: (_) {
                              if (state.palette == p) return;
                              final box =
                                  chipContext.findRenderObject() as RenderBox?;
                              final origin = box != null && box.hasSize
                                  ? box.localToGlobal(
                                      box.size.center(Offset.zero),
                                    )
                                  : Offset.zero;
                              final host = ThemeShockwaveHost.maybeOf(
                                chipContext,
                              );
                              if (host != null) {
                                host.trigger(
                                  origin,
                                  () => state.setPalette(p),
                                  toDark: state.darkModeEnabled,
                                );
                              } else {
                                PaperHaptics.confirm();
                                state.setPalette(p);
                              }
                            },
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          _section(context, '触感反馈'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: _HapticStrengthControl(state: state),
            ),
          ),
          const SizedBox(height: 20),
          _section(context, '课表小组件'),
          Card(
            child: ListTile(
              leading: const Icon(Icons.widgets_outlined),
              title: const Text('添加「今日课表」到桌面'),
              subtitle: Text(
                '桌面直接查看今日课程',
                style: theme.textTheme.bodySmall?.copyWith(color: muted),
              ),
              trailing: FilledButton.tonal(
                key: const ValueKey('pin-schedule-widget'),
                onPressed: () => _pin(context),
                child: const Text('添加'),
              ),
            ),
          ),
          const SizedBox(height: 20),
          _section(context, '作息时间（第 1–12 节）'),
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ...slotChildren,
                Divider(height: 1, thickness: 0.5, color: hairline),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 2, 12, 6),
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: () async {
                        PaperHaptics.confirm();
                        final saved = await state.resetSlots();
                        if (!saved && context.mounted) {
                          showMessage(context, '作息未保存，请重试');
                        }
                      },
                      child: const Text('恢复默认时间'),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          _section(context, '校园入口'),
          Card(
            child: ListTile(
              key: const ValueKey('settings-campus'),
              leading: const Icon(Icons.account_balance_outlined),
              title: const Text('校园'),
              subtitle: Text(
                '成绩、考试安排、易校园服务',
                style: theme.textTheme.bodySmall?.copyWith(color: muted),
              ),
              trailing: Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: warm ? WarmPaper.inkMuted.withValues(alpha: 0.55) : muted,
              ),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => CampusScreen(state: state),
                ),
              ),
            ),
          ),
          const SizedBox(height: 20),
          _section(context, '关于与开源'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '仁爱校园 1.0.0 · Android',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(height: 8),
                  SelectableText(
                    '本项目基于 adnogpu/newclass（MIT License）二次开发，保留原作者 Copyright (c) 2026 adnogpu 声明与完整 MIT 许可文本。',
                    style: theme.textTheme.bodySmall?.copyWith(color: secondary),
                  ),
                  const SizedBox(height: 6),
                  SelectableText(
                    '天津仁爱学院一站式校园 App · 仅进行课表、成绩、考试等只读查询。',
                    style: theme.textTheme.bodySmall?.copyWith(color: muted),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _section(BuildContext context, String title) {
    final theme = Theme.of(context);
    final warm = isWarmToday(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
      child: Text(
        title,
        style: theme.textTheme.labelMedium?.copyWith(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.8,
          color: warm
              ? WarmPaper.inkSecondary
              : theme.colorScheme.onSurfaceVariant,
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
    final dark = Theme.of(context).brightness == Brightness.dark;
    final reduced = MediaQuery.disableAnimationsOf(context);
    final groove = dark ? const Color(0xFF343434) : WarmPaper.groove;
    final capsule = dark ? const Color(0xFF1F1F1D) : WarmPaper.card;
    final capsuleBorder = dark
        ? Colors.white.withValues(alpha: 0.12)
        : WarmPaper.border;
    final activeInk = dark ? const Color(0xFFF5F5F5) : WarmPaper.ink;
    final inactiveInk = dark ? const Color(0xFFB8B5AE) : WarmPaper.inkSecondary;

    return ValueListenableBuilder<HapticStrength>(
      valueListenable: PaperHaptics.strength,
      builder: (context, current, _) {
        final selectedIndex = HapticStrength.values.indexOf(current);
        final fraction = HapticStrength.values.length > 1
            ? -1.0 + 2.0 * selectedIndex / (HapticStrength.values.length - 1)
            : 0.0;
        final pill = DecoratedBox(
          decoration: BoxDecoration(
            color: capsule,
            borderRadius: BorderRadius.circular(11),
            border: Border.all(color: capsuleBorder, width: 0.8),
            boxShadow: [
              BoxShadow(
                color: dark ? const Color(0x33000000) : const Color(0x12181816),
                blurRadius: 6,
                offset: const Offset(0, 1.5),
              ),
            ],
          ),
        );
        return Container(
          height: 40,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: groove,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Stack(
            children: [
              AnimatedAlign(
                alignment: Alignment(fraction, 0),
                duration: reduced
                    ? Duration.zero
                    : const Duration(milliseconds: 200),
                curve: const Cubic(0.22, 1.0, 0.36, 1.0),
                child: FractionallySizedBox(
                  widthFactor: 1 / HapticStrength.values.length,
                  heightFactor: 1,
                  child: pill,
                ),
              ),
              Row(
                children: [
                  for (final level in HapticStrength.values)
                    Expanded(
                      child: Semantics(
                        button: true,
                        selected: level == current,
                        label: level.label,
                        child: GestureDetector(
                          key: ValueKey('haptic-${level.name}'),
                          behavior: HitTestBehavior.opaque,
                          onTap: () {
                            if (level == current) return;
                            PaperHaptics.preview(level);
                            state.setHapticStrength(level);
                          },
                          child: Center(
                            child: Text(
                              level.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: level == current
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: level == current
                                    ? activeInk
                                    : inactiveInk,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

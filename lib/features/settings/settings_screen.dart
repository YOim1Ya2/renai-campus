import 'package:flutter/material.dart';

import '../../core/models/schedule_data.dart';
import '../../theme/palette.dart';
import '../../core/app_state.dart';
import '../../core/ui/actions.dart';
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
    if (confirmed == true) await state.clearSession(clearCache: true);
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
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: EdgeInsets.fromLTRB(20, 16, 20, MediaQuery.paddingOf(context).bottom + 4),
        children: [
          Text('设置', style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(children: [
                    Icon(state.hasSession ? Icons.verified_user_outlined : Icons.lock_open_outlined),
                    const SizedBox(width: 8),
                    Expanded(child: Text(state.hasSession ? '教务会话已保存' : '尚未登录教务', style: Theme.of(context).textTheme.titleMedium)),
                  ]),
                  const SizedBox(height: 6),
                  const Text('仅保存官方 WebView 登录后的 JSESSIONID 与 route 两个会话 Cookie；不保存学号、密码，不记录个人查询结果。'),
                  const SizedBox(height: 12),
                  const Text('清除会话 Cookie 会保留离线数据。换账号前请先选择“退出并清除本地缓存”。'),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    FilledButton.icon(key: const ValueKey('settings-login'), onPressed: () => openPortalLogin(context, state, showBack: state.hasSession), icon: const Icon(Icons.login_rounded), label: Text(state.hasSession ? '重新登录教务' : '登录教务')),
                    OutlinedButton.icon(key: const ValueKey('settings-clear-session'), onPressed: state.hasSession ? () => state.clearSession() : null, icon: const Icon(Icons.logout_rounded), label: const Text('清除会话 Cookie')),
                    TextButton(onPressed: state.hasSession || state.schedule != null || state.gradeMeta != null || state.examMeta != null ? () => _clearEverything(context) : null, child: const Text('退出并清除本地缓存')),
                    TextButton(onPressed: state.hasSession && !state.busy ? () => openPortalLogin(context, state) : null, child: const Text('刷新全部数据')),
                  ]),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),
          Card(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              SwitchListTile(
                key: const ValueKey('exam-reminder-switch'),
                title: const Text('考前提醒'),
                subtitle: Text('仅使用最近同步的考试安排${state.examMeta == null ? '' : '\n${state.examMeta!.termLabel}'}'),
                value: state.remindersEnabled,
                onChanged: (value) => _configure(context, value, state.reminderDays),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: Wrap(spacing: 8, children: [
                  for (final days in [1, 3, 7])
                    ChoiceChip(
                      label: Text('提前 $days 天'),
                      selected: state.reminderDays == days,
                      onSelected: !state.remindersEnabled ? null : (_) => _configure(context, true, days),
                    ),
                ]),
              ),
            ]),
          ),
          const SizedBox(height: 18),
          const AdSkipSettingsTile(),
          const SizedBox(height: 18),
          _section(context, '应用主题'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Wrap(spacing: 8, runSpacing: 8, children: [
                for (final p in AppPalette.values)
                  ChoiceChip(
                    key: ValueKey('palette-${p.name}'),
                    selected: state.palette == p,
                    label: Text(p.label),
                    avatar: CircleAvatar(backgroundColor: p.light.accent),
                    onSelected: (_) => state.setPalette(p),
                  ),
              ]),
            ),
          ),
          const SizedBox(height: 18),
          _section(context, '课表小组件'),
          Card(
            child: ListTile(
              leading: const Icon(Icons.widgets_outlined),
              title: const Text('添加「今日课表」到桌面'),
              subtitle: const Text('离线显示今日课程、教室与时间，点「刷新」重新读取本地课表缓存'),
              trailing: FilledButton.tonal(key: const ValueKey('pin-schedule-widget'), onPressed: () => _pin(context), child: const Text('添加')),
            ),
          ),
          const SizedBox(height: 18),
          _section(context, '作息时间（第 1–12 节）'),
          Card(
            child: Column(children: [
              for (final slot in state.slots)
                ListTile(
                  dense: true,
                  key: ValueKey('slot-${slot.sections.first}'),
                  leading: CircleAvatar(radius: 16, child: Text('${slot.sections.first}', style: const TextStyle(fontSize: 12))),
                  title: Text('第 ${slot.sections.first} 节'),
                  subtitle: Text(slot.timeRange),
                  trailing: const Icon(Icons.edit_outlined, size: 19),
                  onTap: () => _editSlot(context, slot.sections.first, slot),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                child: Align(alignment: Alignment.centerRight, child: TextButton(onPressed: () async {
                  final saved = await state.resetSlots();
                  if (!saved && context.mounted) showMessage(context, '作息未保存，请重试');
                }, child: const Text('恢复默认时间'))),
              ),
            ]),
          ),
          const SizedBox(height: 18),
          _section(context, '校园入口'),
          Card(child: ListTile(key: const ValueKey('settings-campus'), leading: const Icon(Icons.account_balance_outlined), title: const Text('校园'), subtitle: const Text('成绩、考试安排、易校园服务'), trailing: const Icon(Icons.chevron_right_rounded), onTap: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => CampusScreen(state: state))))),
          const SizedBox(height: 18),
          _section(context, '关于与开源'),
          const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('仁爱校园 1.0.0 · Android', style: TextStyle(fontWeight: FontWeight.w700)),
                SizedBox(height: 8),
                SelectableText('本项目基于 adnogpu/newclass（MIT License）二次开发，保留原作者 Copyright (c) 2026 adnogpu 声明与完整 MIT 许可文本。'),
                SizedBox(height: 8),
                SelectableText('天津仁爱学院一站式校园 App · 仅进行课表、成绩、考试等只读查询。'),
              ]),
            ),
          ),
        ],
      ),
    );
  }

  Widget _section(BuildContext context, String title) => Padding(
    padding: const EdgeInsets.only(left: 4, bottom: 8),
    child: Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
  );
}

import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/app_state.dart';
import '../../core/models/course.dart';
import '../../core/ui/actions.dart';
import '../../core/ui/portal_widgets.dart';
import '../../data/tjrac_models.dart';
import '../../theme/palette.dart';

part 'today_dashboard_widgets.dart';

enum TodayDestination {
  timetable('完整课表', Icons.grid_view_outlined),
  grades('成绩查询', Icons.assessment_outlined),
  exams('考试安排', Icons.event_note_outlined),
  study('学习待办', Icons.checklist_outlined),
  campus('校园服务', Icons.account_balance_outlined),
  settings('应用设置', Icons.settings_outlined);

  const TodayDestination(this.label, this.icon);
  final String label;
  final IconData icon;
}

class TodayScreen extends StatefulWidget {
  const TodayScreen({
    super.key,
    required this.state,
    required this.active,
    required this.onOpen,
  });

  final AppState state;
  final bool active;
  final ValueChanged<TodayDestination> onOpen;

  @override
  State<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends State<TodayScreen> {
  Timer? _timer;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onResume: _updateClock,
      onPause: () => _timer?.cancel(),
    );
    _scheduleTick();
  }

  @override
  void didUpdateWidget(TodayScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active != widget.active) _scheduleTick();
  }

  // Recompute the cards at minute boundaries without refreshing portal data.
  void _scheduleTick() {
    _timer?.cancel();
    if (!widget.active) return;
    final now = widget.state.now();
    final delay = Duration(seconds: 60 - now.second, milliseconds: -now.millisecond);
    _timer = Timer(delay, _updateClock);
  }

  void _updateClock() {
    if (!mounted || !widget.active) return;
    setState(() {});
    _scheduleTick();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final now = state.now();
    final schedule = state.schedule;
    const weekdays = ['星期一', '星期二', '星期三', '星期四', '星期五', '星期六', '星期日'];
    final date = '${now.month}月${now.day}日 ${weekdays[now.weekday - 1]}';
    final colors = Theme.of(context).colorScheme;

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 20),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PortalPageHeader(
                  title: '今日',
                  subtitle: schedule == null ? date : '$date · 第 ${state.currentWeek} 周',
                  state: state,
                  refresh: () => state.refreshSchedule(),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _CardPair(
                        left: _QuickCode(
                          icon: Icons.water_drop_outlined,
                          title: '用水码',
                          subtitle: '直达易校园',
                          background: colors.primary,
                          foreground: colors.onPrimary,
                        ),
                        right: _QuickCode(
                          icon: Icons.qr_code_2_rounded,
                          title: '付款码',
                          subtitle: '校园卡支付',
                          background: colors.primaryContainer,
                          foreground: colors.onPrimaryContainer,
                        ),
                      ),
                      const SizedBox(height: 12),
                      _CardPair(
                        left: _lessonCard(state, now, widget.onOpen),
                        right: _examCard(state, now, widget.onOpen),
                      ),
                      if (!state.hasSession)
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                schedule == null && state.examMeta == null
                                    ? '登录教务后可同步课程和考试'
                                    : '当前显示本地缓存',
                                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            ),
                            TextButton(
                              key: const ValueKey('login-button'),
                              onPressed: state.busy ? null : () => openPortalLogin(context, state),
                              child: const Text('登录教务'),
                            ),
                          ],
                        ),
                      SizedBox(height: state.hasSession ? 24 : 8),
                      Text('校园功能', style: Theme.of(context).textTheme.titleLarge),
                      const SizedBox(height: 12),
                      _CampusGrid(onOpen: widget.onOpen),
                    ],
                  ),
                ),
                if (schedule != null && schedule.notes.isNotEmpty)
                  PracticeNoticeBanner(notes: schedule.notes),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/app_state.dart';
import '../../core/exam_reminders.dart';
import '../../core/models/course.dart';
import '../../core/platform/assist_bridge.dart';
import '../../core/ui/actions.dart';
import '../../core/ui/assist_settings.dart';
import '../../core/ui/portal_widgets.dart';
import '../../core/ui/taut_bouncing_scroll_physics.dart';
import '../../data/tjrac_api.dart';
import '../../data/tjrac_models.dart';
import '../../theme/palette.dart';
import '../campus/yixiaoyuan_shortcuts.dart';
import '../water/water_code_page.dart';

part 'today_dashboard_widgets.dart';
part 'water_code_action.dart';

enum TodayDestination { timetable, grades, exams, express }

class TodayScreen extends StatefulWidget {
  const TodayScreen({
    super.key,
    required this.state,
    required this.active,
    required this.onOpen,
    this.onRecentExams,
    this.assistBridge = const AssistBridge(),
  });

  final AppState state;
  final AssistBridge assistBridge;
  final bool active;
  final ValueChanged<TodayDestination> onOpen;
  final VoidCallback? onRecentExams;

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

  Future<void> _refreshToday() async {
    final state = widget.state;
    await state.refreshSchedule();
    if (state.sessionExpired) throw const ScheduleSessionExpiredException();
    try {
      await state.refreshExams();
    } on ScheduleSessionExpiredException {
      rethrow;
    } on ScheduleException catch (error) {
      throw ScheduleException('课表已刷新，但考试刷新失败：${error.message}');
    } catch (_) {
      throw const ScheduleException('课表已刷新，但考试刷新失败，请稍后再试');
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final now = state.now();
    final schedule = state.schedule;
    final week = state.weekFor(now);
    final weekLabel = state.inTerm(week) ? '第 $week 周' : '非教学周';
    const weekdays = ['星期一', '星期二', '星期三', '星期四', '星期五', '星期六', '星期日'];
    final date = '${now.month}月${now.day}日 ${weekdays[now.weekday - 1]}';
    final colors = Theme.of(context).colorScheme;

    final mediaPadding = MediaQuery.paddingOf(context);
    final fadeColor = colors.surface;
    final topFadeHeight = mediaPadding.top > 0 ? mediaPadding.top + 20.0 : 14.0;
    final bottomFadeHeight = mediaPadding.bottom > 0
        ? mediaPadding.bottom + 8.0
        : 0.0;

    final page = Stack(
      children: [
        SingleChildScrollView(
          physics: const TautBouncingScrollPhysics(
            parent: AlwaysScrollableScrollPhysics(),
          ),
          padding: EdgeInsets.only(
            top: mediaPadding.top,
            bottom: mediaPadding.bottom,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  PortalPageHeader(
                    title: '今日',
                    alignRefreshToTitle: true,
                    subtitle: schedule == null ? date : '$date · $weekLabel',
                    state: state,
                    refresh: _refreshToday,
                    refreshSuccess: '今日课表与考试已刷新',
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const YixiaoyuanShortcuts(today: true),
                        const SizedBox(height: 12),
                        _CardPair(
                          left: _lessonCard(state, now, widget.onOpen),
                          right: _examCard(
                            state,
                            now,
                            widget.onRecentExams ??
                                () => widget.onOpen(TodayDestination.exams),
                          ),
                        ),
                        if (!state.hasSession)
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  schedule == null && state.examMeta == null
                                      ? '登录教务后可同步课程和考试'
                                      : '当前显示本地缓存',
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(
                                        color: colors.onSurfaceVariant,
                                      ),
                                ),
                              ),
                              TextButton(
                                key: const ValueKey('login-button'),
                                onPressed: state.busy
                                    ? null
                                    : () => openPortalLogin(context, state),
                                child: const Text('登录教务'),
                              ),
                            ],
                          ),
                        SizedBox(height: state.hasSession ? 28 : 14),
                        Text(
                          '校园功能',
                          style: Theme.of(context).textTheme.labelMedium
                              ?.copyWith(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 0.2,
                                color: isWarmToday(context)
                                    ? WarmPaper.inkSecondary
                                    : colors.onSurfaceVariant,
                              ),
                        ),
                        const SizedBox(height: 12),
                        _WaterCodeAction(
                          bridge: widget.assistBridge,
                          builder: (launch) => _CampusGrid(
                            onOpen: widget.onOpen,
                            onWaterCode: launch,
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
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: topFadeHeight,
          child: IgnorePointer(
            child: DecoratedBox(
              key: const ValueKey('today-top-fade'),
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
                key: const ValueKey('today-bottom-fade'),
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
    // The shared tab stack paints a warm background for every palette.
    return isWarmToday(context) ? page : ColoredBox(color: colors.surface, child: page);
  }
}

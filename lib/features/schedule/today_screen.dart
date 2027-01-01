import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';

import '../../core/app_state.dart';
import '../../core/exam_reminders.dart';
import '../../core/models/course.dart';
import '../../core/models/schedule_data.dart';
import '../../core/platform/assist_bridge.dart';
import '../../core/ui/actions.dart';
import '../../core/ui/ambient_surface_scope.dart';
import '../../core/ui/paper_haptics.dart';
import '../../core/ui/paper_pressable.dart';
import '../../core/ui/portal_widgets.dart';
import '../../core/ui/reduced_glass.dart';
import '../../core/ui/taut_bouncing_scroll_physics.dart';
import '../../core/ui/warm_glass_sheet.dart';
import '../../core/ui/warm_grouped_card.dart';
import '../../core/ui/warm_morph_card_dialog.dart';
import '../../core/ui/warm_pull_to_refresh.dart';
import '../../core/ui/warm_scroll_edge_fade.dart';
import '../../data/tjrac_api.dart';
import '../../data/tjrac_models.dart';
import '../../theme/palette.dart';
import '../express/express_dock.dart';
import '../water/water_code_cache.dart';
import 'water_code_action.dart';
import 'week_grid_layout.dart';

part 'today_dashboard_widgets.dart';

const _weekdayShort = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];
const _weekdayChars = ['一', '二', '三', '四', '五', '六', '日'];

enum TodayDestination { timetable, grades, exams, express }

class TodayScreen extends StatefulWidget {
  const TodayScreen({
    super.key,
    required this.state,
    required this.active,
    required this.onOpen,
    this.onOpenExpress,
    this.onRecentExams,
    this.assistBridge = const AssistBridge(),
  });

  final AppState state;
  final AssistBridge assistBridge;
  final bool active;
  final ValueChanged<TodayDestination> onOpen;
  final ExpressOpenCallback? onOpenExpress;
  final VoidCallback? onRecentExams;

  @override
  State<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends State<TodayScreen> {
  Timer? _timer;
  Timer? _waterWarmupTimer;
  bool _waterWarmupScheduled = false;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onResume: _updateClock,
      onPause: () => _timer?.cancel(),
    );
    _scheduleTick();
    _maybeScheduleWaterWarmup();
  }

  @override
  void didUpdateWidget(TodayScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active != widget.active) {
      _scheduleTick();
      _maybeScheduleWaterWarmup();
    }
  }

  void _maybeScheduleWaterWarmup() {
    if (kIsWeb ||
        defaultTargetPlatform != TargetPlatform.android ||
        _waterWarmupScheduled ||
        !widget.active ||
        !widget.state.hasSession ||
        widget.state.sessionExpired ||
        WaterCodeSessionCache.instance.coldStartWarmupAttempted) {
      return;
    }
    _waterWarmupScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          !widget.active ||
          !widget.state.hasSession ||
          widget.state.sessionExpired) {
        return;
      }
      _waterWarmupTimer?.cancel();
      _waterWarmupTimer = Timer(
        WaterCodeSessionCache.coldStartWarmupDelay,
        () {
          if (!mounted ||
              !widget.active ||
              !widget.state.hasSession ||
              widget.state.sessionExpired) {
            return;
          }
          unawaited(
            WaterCodeSessionCache.instance.runColdStartWarmupIfEligible(),
          );
        },
      );
    });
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
    _waterWarmupTimer?.cancel();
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
    final weekLabel = state.inTerm(week) ? '第$week周' : '非教学周';
    final date = '${now.month}月${now.day}日 ${_weekdayShort[now.weekday - 1]}';
    final colors = Theme.of(context).colorScheme;

    final mediaPadding = MediaQuery.paddingOf(context);
    final examBanner = _resolveExamBanner(state, now);
    final finishedTodayCount = _finishedTodayCount(state, now);
    final showAndroidTopActions =
        !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

    final page = WarmScrollEdgeFade(
      topKey: const ValueKey('today-top-fade'),
      bottomKey: const ValueKey('today-bottom-fade'),
      child: WarmPullToRefresh(
        topOffset: mediaPadding.top + 8,
        busy: state.busy,
        onRefresh: () => runPortalAction(
          context,
          state,
          _refreshToday,
          success: '今日课表与考试已刷新',
        ),
        child: SingleChildScrollView(
          physics: const TautBouncingScrollPhysics.pullToRefresh(),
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
                    subtitleAccessory: finishedTodayCount == null
                        ? null
                        : _TodayFinishedStatus(count: finishedTodayCount),
                    state: state,
                    refresh: _refreshToday,
                    refreshSuccess: '今日课表与考试已刷新',
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 6, 20, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (showAndroidTopActions)
                          WaterCodeAction(
                            bridge: widget.assistBridge,
                            builder: (water) => _TopActionRow(
                              water: water,
                              onOpen: widget.onOpen,
                              onOpenExpress: widget.onOpenExpress,
                            ),
                          ),
                        if (examBanner != null) ...[
                          if (showAndroidTopActions) const SizedBox(height: 22),
                          const _GroupHeading(
                            key: ValueKey('today-exam-group-heading'),
                            title: '近期考试',
                          ),
                          const SizedBox(height: 8),
                          _ExamBannerCard(
                            banner: examBanner,
                            onTap:
                                widget.onRecentExams ??
                                () => widget.onOpen(TodayDestination.exams),
                          ),
                          const SizedBox(height: 20),
                        ] else if (showAndroidTopActions) ...[
                          const SizedBox(height: 22),
                        ],
                        _TodayScheduleCard(
                          state: state,
                          now: now,
                          onOpenTimetable: () =>
                              widget.onOpen(TodayDestination.timetable),
                        ),
                        if (!state.hasSession) ...[
                          const SizedBox(height: 12),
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
                        ],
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
    // The shared tab stack paints a warm background for every palette.
    return (isWarmToday(context) || AmbientSurfaceScope.of(context))
        ? page
        : ColoredBox(color: colors.surface, child: page);
  }
}

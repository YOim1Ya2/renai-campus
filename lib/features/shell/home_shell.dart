import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter, lerpDouble;

import 'package:flutter/material.dart';

import '../../core/app_state.dart';
import '../../core/exam_reminders.dart';
import '../../core/ui/actions.dart';
import '../../core/ui/fade_indexed_stack.dart';
import '../../core/ui/prism_liquid_dock.dart';
import '../../core/ui/reduced_glass.dart';
import '../campus/campus_screen.dart';
import '../exams/exam_screen.dart';
import '../express/express_dock.dart';
import '../grades/grades_screen.dart';
import '../schedule/timetable_screen.dart';
import '../schedule/today_screen.dart';
import '../settings/settings_screen.dart';
import '../water/water_code_cache.dart';
import 'onboarding_overview_sheet.dart';

part 'exam_reminder.dart';
part 'exam_cards.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({
    super.key,
    required this.state,
    this.showOnboardingOverview = false,
  });
  final AppState state;
  final bool showOnboardingOverview;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  final _reminder = GlobalKey<_ReminderHostState>();
  final _express = GlobalKey<ExpressDockState>();
  final _index = ValueNotifier(0);
  Timer? _midnight;
  Timer? _onboardingTimer;
  late final AppLifecycleListener _lifecycle;
  bool _expiryDialogOpen = false;
  bool _onboardingTriggered = false;
  late bool _hadSession;

  AppState get state => widget.state;

  @override
  void initState() {
    super.initState();
    _hadSession = state.hasSession;
    state.addListener(_onState);
    _lifecycle = AppLifecycleListener(
      onResume: () {
        _scheduleMidnight();
        unawaited(state.resumeCalendar());
      },
      onPause: () => _midnight?.cancel(),
    );
    _scheduleMidnight();
    if (widget.showOnboardingOverview && !state.onboardingOverviewSeen) {
      _onboardingTimer = Timer(
        const Duration(milliseconds: 350),
        _maybeShowOnboardingOverview,
      );
    }
  }

  void _maybeShowOnboardingOverview() {
    if (!mounted || _onboardingTriggered || state.onboardingOverviewSeen) {
      return;
    }
    _onboardingTriggered = true;
    unawaited(showOnboardingOverviewSheet(context, state));
  }

  void _scheduleMidnight() {
    _midnight?.cancel();
    final now = state.now();
    final tomorrow = DateTime(now.year, now.month, now.day + 1);
    _midnight = Timer(tomorrow.difference(now), _updateDate);
  }

  void _updateDate() {
    _scheduleMidnight();
    unawaited(state.calendarTick());
  }

  @override
  void dispose() {
    _midnight?.cancel();
    _onboardingTimer?.cancel();
    _lifecycle.dispose();
    _index.dispose();
    state.removeListener(_onState);
    super.dispose();
  }

  void _onState() {
    if (state.hasSession != _hadSession) {
      _hadSession = state.hasSession;
      WaterCodeSessionCache.instance.clearAndBumpGeneration();
    }
    if (state.sessionExpired && !_expiryDialogOpen && mounted) {
      _expiryDialogOpen = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _showExpiredDialog());
    }
  }

  Future<void> _showExpiredDialog() async {
    if (!mounted) {
      _expiryDialogOpen = false;
      return;
    }
    final retry = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialog) => AlertDialog(
        icon: const Icon(Icons.lock_clock_outlined),
        title: const Text('教务登录已过期'),
        content: const Text('学校教务返回了登录页。本地缓存仍然保留，可稍后重试或现在重新登录。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('稍后'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('重新登录'),
          ),
        ],
      ),
    );
    _expiryDialogOpen = false;
    if (!mounted) return;
    if (retry == true) {
      await openPortalLogin(context, state);
    } else {
      state.acknowledgeExpiry();
    }
  }

  void _selectTab(int index) => _index.value = index;

  void _openTodayDestination(TodayDestination destination) {
    switch (destination) {
      case TodayDestination.timetable:
        _selectTab(1);
      case TodayDestination.express:
        _express.currentState?.open();
      case TodayDestination.grades:
      case TodayDestination.exams:
        Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (_) => ListenableBuilder(
              listenable: state,
              builder: (context, child) =>
                  destination == TodayDestination.grades
                  ? GradesScreen(state: state)
                  : ExamScreen(state: state),
            ),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      TimetableScreen(state: state),
      CampusScreen(
        state: state,
        onOpenExpress: (source) =>
            _express.currentState?.open(source: source) ?? Future<void>.value(),
      ),
      SettingsScreen(state: state),
    ];
    final shell = _LockShellBottomInsets(
      child: RepaintBoundary(
        child: Scaffold(
          extendBody: true,
          resizeToAvoidBottomInset: false,
          body: RepaintBoundary(
            child: ValueListenableBuilder<int>(
              valueListenable: _index,
              builder: (context, index, _) => FadeIndexedStack(
                index: index,
                backgroundColor: Theme.of(context).colorScheme.surface,
                children: [
                  TodayScreen(
                    state: state,
                    active: index == 0,
                    onOpen: _openTodayDestination,
                    onOpenExpress: (source) =>
                        _express.currentState?.open(source: source) ??
                        Future<void>.value(),
                    onRecentExams: () {
                      if (_reminder.currentState?.openRecent() != true) {
                        _openTodayDestination(TodayDestination.exams);
                      }
                    },
                  ),
                  ...pages,
                ],
              ),
            ),
          ),
          bottomNavigationBar: ExpressDock(
            key: _express,
            dock: PrismLiquidDock.controlled(
              selection: _index,
              onChanged: _selectTab,
              brightness: Theme.of(context).brightness,
              items: const [
                (
                  icon: Icons.wb_sunny_outlined,
                  activeIcon: Icons.wb_sunny_rounded,
                  label: '今日',
                ),
                (
                  icon: Icons.calendar_month_outlined,
                  activeIcon: Icons.calendar_month_rounded,
                  label: '课表',
                ),
                (
                  icon: Icons.account_balance_outlined,
                  activeIcon: Icons.account_balance_rounded,
                  label: '校园',
                ),
                (
                  icon: Icons.settings_outlined,
                  activeIcon: Icons.settings_rounded,
                  label: '设置',
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return _ReminderHost(
      key: _reminder,
      state: state,
      onOpenExams: () => _openTodayDestination(TodayDestination.exams),
      child: Stack(
        fit: StackFit.expand,
        children: [
          const Positioned.fill(child: WaterWarmupHost()),
          shell,
        ],
      ),
    );
  }
}

/// Shields the persistent HomeShell route from transient IME bottom insets so
/// neither Scaffold nor any of the 4 underlying tabs / PrismLiquidDock rebuild
/// or shift when a modal dialog/sheet opens the soft keyboard above HomeShell.
class _LockShellBottomInsets extends StatelessWidget {
  const _LockShellBottomInsets({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final data = MediaQuery.of(context);
    return MediaQuery(
      data: data.copyWith(
        viewInsets: data.viewInsets.copyWith(bottom: 0),
        padding: data.padding.copyWith(bottom: data.viewPadding.bottom),
      ),
      child: child,
    );
  }
}

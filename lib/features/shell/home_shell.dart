import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter, lerpDouble;

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/app_state.dart';
import '../../core/exam_reminders.dart';
import '../../core/ui/actions.dart';
import '../../core/ui/app_update_dialog.dart';
import '../../core/ui/fade_indexed_stack.dart';
import '../../core/ui/portal_expired_banner.dart';
import '../../core/ui/prism_liquid_dock.dart';
import '../../core/ui/reduced_glass.dart';
import '../../data/app_update_service.dart';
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
    this.updateService,
    this.silentUpdateCheckDelay = const Duration(milliseconds: 1500),
  });
  final AppState state;
  final bool showOnboardingOverview;
  final AppUpdateService? updateService;
  final Duration silentUpdateCheckDelay;

  static bool _sessionUpdateChecked = false;

  @visibleForTesting
  static void resetSessionUpdateCheckForTesting() {
    _sessionUpdateChecked = false;
  }

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  final _reminder = GlobalKey<_ReminderHostState>();
  final _express = GlobalKey<ExpressDockState>();
  final _index = ValueNotifier(0);
  static const _nativeChannel = MethodChannel('newclass/native');
  Timer? _midnight;
  Timer? _onboardingTimer;
  Timer? _updateCheckTimer;
  late final AppLifecycleListener _lifecycle;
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
    _nativeChannel.setMethodCallHandler(_handleNativeCall);
    unawaited(_consumePendingNativeRoute());
    if (widget.showOnboardingOverview && !state.onboardingOverviewSeen) {
      _onboardingTimer = Timer(
        const Duration(milliseconds: 350),
        _maybeShowOnboardingOverview,
      );
    }
    if (!HomeShell._sessionUpdateChecked) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || HomeShell._sessionUpdateChecked) return;
        _updateCheckTimer = Timer(
          widget.silentUpdateCheckDelay,
          _runSilentUpdateCheck,
        );
      });
    }
  }

  Future<void> _runSilentUpdateCheck() async {
    if (!mounted || HomeShell._sessionUpdateChecked) return;
    if (widget.showOnboardingOverview && !state.onboardingOverviewSeen) return;
    if (ModalRoute.of(context)?.isCurrent != true) return;
    HomeShell._sessionUpdateChecked = true;
    final service = widget.updateService ?? AppUpdateService();
    final result = await service.checkForUpdate(silent: true);
    if (!mounted || !result.hasUpdate || result.remoteInfo == null) return;
    if (ModalRoute.of(context)?.isCurrent != true) return;
    await showAppUpdateDialog(
      context,
      info: result.remoteInfo!,
      currentVersion: result.currentVersion,
      allowIgnore: true,
      service: service,
    );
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

  Future<void> _handleNativeCall(MethodCall call) async {
    if (call.method == 'openRoute' && call.arguments == 'schedule') {
      if (mounted) _selectTab(1);
    }
  }

  Future<void> _consumePendingNativeRoute() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      final route = await _nativeChannel.invokeMethod<String>(
        'consumePendingRoute',
      );
      if (mounted && route == 'schedule') {
        _selectTab(1);
      }
    } on MissingPluginException {
      // Non-Android / widget-test environment without native channel.
    } on PlatformException {
      // Keep default startup tab if the route handoff fails.
    }
  }

  @override
  void dispose() {
    _nativeChannel.setMethodCallHandler(null);
    _midnight?.cancel();
    _onboardingTimer?.cancel();
    _updateCheckTimer?.cancel();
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
      CampusScreen(state: state, onOpenTimetable: () => _selectTab(1)),
      SettingsScreen(state: state, updateService: widget.updateService),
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
                  icon: CupertinoIcons.sun_max,
                  activeIcon: CupertinoIcons.sun_max_fill,
                  label: '今日',
                ),
                (
                  icon: CupertinoIcons.calendar,
                  activeIcon: CupertinoIcons.calendar_today,
                  label: '课表',
                ),
                (
                  icon: CupertinoIcons.compass,
                  activeIcon: CupertinoIcons.compass_fill,
                  label: '校园',
                ),
                (
                  icon: CupertinoIcons.gear_alt,
                  activeIcon: CupertinoIcons.gear_alt_fill,
                  label: '设置',
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return Stack(
      fit: StackFit.expand,
      children: [
        _ReminderHost(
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
        ),
        Positioned.fill(child: PortalExpiredBannerHost(state: state)),
      ],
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

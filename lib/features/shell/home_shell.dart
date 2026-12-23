import 'package:flutter/material.dart';

import '../../core/app_state.dart';
import '../../core/ui/actions.dart';
import '../../core/ui/fade_indexed_stack.dart';
import '../../core/ui/prism_liquid_dock.dart';
import '../campus/campus_screen.dart';
import '../exams/exam_screen.dart';
import '../express/express_dock.dart';
import '../grades/grades_screen.dart';
import '../schedule/timetable_screen.dart';
import '../schedule/today_screen.dart';
import '../settings/settings_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.state});
  final AppState state;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  final _express = GlobalKey<ExpressDockState>();
  final _index = ValueNotifier(0);
  bool _expiryDialogOpen = false;

  AppState get state => widget.state;

  @override
  void initState() {
    super.initState();
    state.addListener(_onState);
  }

  @override
  void dispose() {
    _index.dispose();
    state.removeListener(_onState);
    super.dispose();
  }

  void _onState() {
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
          TextButton(onPressed: () => Navigator.pop(dialog, false), child: const Text('稍后')),
          FilledButton(onPressed: () => Navigator.pop(dialog, true), child: const Text('重新登录')),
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
              builder: (context, child) => destination == TodayDestination.grades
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
      CampusScreen(state: state),
      SettingsScreen(state: state),
    ];
    return Scaffold(
      extendBody: true,
      body: ValueListenableBuilder<int>(
        valueListenable: _index,
        builder: (context, index, _) => FadeIndexedStack(
          index: index,
          children: [
            TodayScreen(
              state: state,
              active: index == 0,
              onOpen: _openTodayDestination,
            ),
            ...pages,
          ],
        ),
      ),
      bottomNavigationBar: ExpressDock(
        key: _express,
        dock: PrismLiquidDock.controlled(
          selection: _index,
          onChanged: _selectTab,
          items: const [
            (icon: Icons.today_outlined, label: '今日'),
            (icon: Icons.grid_view_outlined, label: '课表'),
            (icon: Icons.account_balance_outlined, label: '校园'),
            (icon: Icons.settings_outlined, label: '设置'),
          ],
        ),
      ),
    );
  }
}

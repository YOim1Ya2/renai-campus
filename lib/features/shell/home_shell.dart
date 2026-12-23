import 'package:flutter/material.dart';

import '../../core/app_state.dart';
import '../../core/ui/actions.dart';
import '../../core/ui/prism_liquid_dock.dart';
import '../campus/campus_screen.dart';
import '../exams/exam_screen.dart';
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
  int _index = 0;
  bool _expiryDialogOpen = false;

  AppState get state => widget.state;

  @override
  void initState() {
    super.initState();
    state.addListener(_onState);
  }

  @override
  void dispose() {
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

  void _selectTab(int index) => setState(() => _index = index);

  void _openTodayDestination(TodayDestination destination) {
    switch (destination) {
      case TodayDestination.timetable:
        _selectTab(1);
      case TodayDestination.campus:
        _selectTab(2);
      case TodayDestination.settings:
        _selectTab(3);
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
      TodayScreen(
        state: state,
        active: _index == 0,
        onOpen: _openTodayDestination,
      ),
      TimetableScreen(state: state),
      CampusScreen(state: state),
      SettingsScreen(state: state),
    ];
    return Scaffold(
      extendBody: true,
      body: IndexedStack(index: _index, children: pages),
      // Scaffold passes this height (24 + 64 + 12) and the system inset
      // to each page via MediaQuery.padding.bottom.
      bottomNavigationBar: Padding(
        padding: const EdgeInsets.only(top: 24),
        child: PrismLiquidDock(
          index: _index,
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

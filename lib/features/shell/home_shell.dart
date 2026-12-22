import 'package:flutter/material.dart';

import '../../core/app_state.dart';
import '../../core/ui/actions.dart';
import '../campus/campus_screen.dart';
import '../exams/exam_screen.dart';
import '../grades/grades_screen.dart';
import '../schedule/timetable_screen.dart';
import '../schedule/today_screen.dart';
import '../settings/settings_screen.dart';
import '../study/study_screen.dart';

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
      case TodayDestination.study:
        _selectTab(2);
      case TodayDestination.campus:
        _selectTab(3);
      case TodayDestination.settings:
        _selectTab(4);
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
      StudyScreen(state: state),
      CampusScreen(state: state),
      SettingsScreen(state: state),
    ];
    return Scaffold(
      body: IndexedStack(index: _index, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: _selectTab,
        destinations: const [
          NavigationDestination(icon: Icon(Icons.today_outlined), selectedIcon: Icon(Icons.today_rounded), label: '今日'),
          NavigationDestination(icon: Icon(Icons.grid_view_outlined), selectedIcon: Icon(Icons.grid_view_rounded), label: '课表'),
          NavigationDestination(icon: Icon(Icons.menu_book_outlined), selectedIcon: Icon(Icons.menu_book_rounded), label: '学习'),
          NavigationDestination(icon: Icon(Icons.account_balance_outlined), selectedIcon: Icon(Icons.account_balance_rounded), label: '校园'),
          NavigationDestination(icon: Icon(Icons.settings_outlined), selectedIcon: Icon(Icons.settings_rounded), label: '设置'),
        ],
      ),
    );
  }
}

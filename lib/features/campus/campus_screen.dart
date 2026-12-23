import 'package:flutter/material.dart';

import '../../core/app_state.dart';
import '../exams/exam_screen.dart';
import '../grades/grades_screen.dart';
import 'yixiaoyuan_shortcuts.dart';

class CampusScreen extends StatelessWidget {
  const CampusScreen({super.key, required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    Widget portalCard({required Key key, required IconData icon, required String title, required String subtitle, required VoidCallback onTap}) => Card(
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        key: key,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        leading: Container(width: 44, height: 44, decoration: BoxDecoration(color: colors.primaryContainer, borderRadius: BorderRadius.circular(14)), child: Icon(icon, color: colors.onPrimaryContainer)),
        title: Text(title, style: Theme.of(context).textTheme.titleMedium),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: onTap,
      ),
    );
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: EdgeInsets.fromLTRB(20, 16, 20, MediaQuery.paddingOf(context).bottom + 4),
        children: [
          Text('校园', style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 20),
          Text('教务查询', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          portalCard(key: const ValueKey('open-grades'), icon: Icons.assessment_outlined, title: '成绩查询', subtitle: state.gradeMeta?.termLabel ?? state.defaultSemester.label, onTap: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => GradesScreen(state: state)))),
          const SizedBox(height: 8),
          portalCard(key: const ValueKey('open-exams'), icon: Icons.event_note_outlined, title: '考试安排', subtitle: state.examMeta?.termLabel ?? state.defaultSemester.label, onTap: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => ExamScreen(state: state)))),
          const SizedBox(height: 22),
          Text('校园生活', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          const YixiaoyuanShortcuts(),
        ],
      ),
    );
  }
}

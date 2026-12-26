import 'package:flutter/material.dart';

import '../../core/app_state.dart';
import '../../core/ui/paper_pressable.dart';
import '../../core/ui/portal_widgets.dart';
import '../../theme/palette.dart';
import '../exams/exam_screen.dart';
import '../grades/grades_screen.dart';
import 'yixiaoyuan_shortcuts.dart';

class CampusScreen extends StatelessWidget {
  const CampusScreen({super.key, required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final warm = isWarmToday(context);
    final sectionStyle = theme.textTheme.labelMedium?.copyWith(
      fontSize: 13,
      fontWeight: FontWeight.w700,
      letterSpacing: 0.8,
      color: warm ? WarmPaper.inkSecondary : colors.onSurfaceVariant,
    );

    Widget portalCard({
      required Key key,
      required IconData icon,
      required String title,
      required String subtitle,
      required Color badgeBg,
      required Color badgeFg,
      required VoidCallback onTap,
    }) => PaperPressable(
      key: key,
      weight: PressWeight.heavy,
      borderRadius: BorderRadius.circular(22),
      onTap: onTap,
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          leading: Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: badgeBg,
              borderRadius: BorderRadius.circular(11),
              border: dark
                  ? null
                  : Border.all(
                      color: badgeFg.withValues(alpha: 0.14),
                      width: 0.6,
                    ),
            ),
            child: Icon(icon, size: 19, color: badgeFg),
          ),
          title: Text(
            title,
            style: theme.textTheme.titleMedium?.copyWith(
              color: warm ? WarmPaper.ink : colors.onSurface,
            ),
          ),
          subtitle: Text(
            subtitle,
            style: theme.textTheme.bodySmall?.copyWith(
              fontSize: 12.5,
              color: warm ? WarmPaper.inkMuted : colors.onSurfaceVariant,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          trailing: Icon(
            Icons.chevron_right_rounded,
            size: 18,
            color: warm
                ? WarmPaper.inkMuted.withValues(alpha: 0.55)
                : colors.onSurfaceVariant,
          ),
        ),
      ),
    );

    return SafeArea(
      bottom: false,
      child: ListView(
        physics: const BouncingScrollPhysics(
          parent: AlwaysScrollableScrollPhysics(),
        ),
        padding: EdgeInsets.fromLTRB(
          20,
          16,
          20,
          MediaQuery.paddingOf(context).bottom + 4,
        ),
        children: [
          Text('校园', style: theme.textTheme.headlineSmall),
          const SizedBox(height: 20),
          Text('教务查询', style: sectionStyle),
          const SizedBox(height: 10),
          portalCard(
            key: const ValueKey('open-grades'),
            icon: Icons.assessment_outlined,
            title: '成绩查询',
            subtitle: state.gradeMeta?.termLabel ?? state.defaultSemester.label,
            badgeBg: warm
                ? const Color(0xFFF2ECE1)
                : (dark ? const Color(0xFF30281F) : colors.primaryContainer),
            badgeFg: warm
                ? const Color(0xFF7A5C38)
                : (dark ? const Color(0xFFDFBA88) : colors.onPrimaryContainer),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute<void>(builder: (_) => GradesScreen(state: state)),
            ),
          ),
          const SizedBox(height: 10),
          portalCard(
            key: const ValueKey('open-exams'),
            icon: Icons.event_note_outlined,
            title: '考试安排',
            subtitle: state.examMeta?.termLabel ?? state.defaultSemester.label,
            badgeBg: warm
                ? WarmPaper.examBackground
                : (dark ? const Color(0xFF3A2418) : colors.primaryContainer),
            badgeFg: warm
                ? WarmPaper.exam
                : (dark ? const Color(0xFFFDBA74) : colors.onPrimaryContainer),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute<void>(builder: (_) => ExamScreen(state: state)),
            ),
          ),
          const SizedBox(height: 20),
          Text('校园生活', style: sectionStyle),
          const SizedBox(height: 10),
          const YixiaoyuanShortcuts(),
        ],
      ),
    );
  }
}

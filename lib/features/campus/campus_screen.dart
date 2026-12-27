import 'package:flutter/material.dart';

import '../../core/app_state.dart';
import '../../core/exam_reminders.dart';
import '../../core/ui/paper_haptics.dart';
import '../../core/ui/paper_pressable.dart';
import '../../core/ui/portal_widgets.dart';
import '../../core/ui/taut_bouncing_scroll_physics.dart';
import '../../core/ui/warm_grouped_card.dart';
import '../../core/ui/warm_scroll_edge_fade.dart';
import '../../data/tjrac_models.dart';
import '../../theme/palette.dart';
import '../exams/exam_screen.dart';
import '../grades/grades_screen.dart';
import 'yixiaoyuan_shortcuts.dart';

part 'campus_widgets.dart';

class CampusScreen extends StatelessWidget {
  const CampusScreen({
    super.key,
    required this.state,
    this.onOpenTimetable,
  });

  final AppState state;
  final VoidCallback? onOpenTimetable;

  @override
  Widget build(BuildContext context) {
    final mediaPadding = MediaQuery.paddingOf(context);
    final now = state.now();

    return WarmScrollEdgeFade(
      topKey: const ValueKey('campus-top-fade'),
      bottomKey: const ValueKey('campus-bottom-fade'),
      child: ListView(
        physics: const TautBouncingScrollPhysics(
          parent: AlwaysScrollableScrollPhysics(),
        ),
        padding: EdgeInsets.fromLTRB(
          20,
          mediaPadding.top + 16,
          20,
          mediaPadding.bottom + 12,
        ),
        children: [
          Text('校园', style: warmPageTitleStyle(context)),
          const SizedBox(height: 22),
          Text('学业速览', style: warmSectionTitleStyle(context)),
          const SizedBox(height: 10),
          WarmGroupedCard(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _GradesOverviewBlock(
                  state: state,
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => GradesScreen(state: state),
                    ),
                  ),
                ),
                const WarmCardDivider(indent: 16, endIndent: 16),
                _ExamsOverviewBlock(
                  state: state,
                  now: now,
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => ExamScreen(state: state),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          Text('本学期进度', style: warmSectionTitleStyle(context)),
          const SizedBox(height: 10),
          _SemesterProgressCard(
            state: state,
            onTap: onOpenTimetable,
          ),
          const SizedBox(height: 22),
          Text('外部校园应用', style: warmSectionTitleStyle(context)),
          const SizedBox(height: 10),
          const WarmGroupedCard(
            child: YixiaoyuanExternalRow(),
          ),
        ],
      ),
    );
  }
}

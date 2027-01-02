import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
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
import 'academic_notices_screen.dart';
import 'campus_external_links.dart';
import 'campus_map_screen.dart';
import 'empty_classroom_screen.dart';
import 'school_calendar_screen.dart';
import 'semester_fluid_card.dart';
import 'yixiaoyuan_shortcuts.dart';

part 'campus_widgets.dart';

class CampusScreen extends StatelessWidget {
  const CampusScreen({
    super.key,
    required this.state,
    this.onOpenTimetable,
    this.urlLauncher,
  });

  final AppState state;
  final VoidCallback? onOpenTimetable;
  final CampusUrlLauncher? urlLauncher;

  @override
  Widget build(BuildContext context) {
    final mediaPadding = MediaQuery.paddingOf(context);
    final now = state.now();
    final defaultCalendarSemester =
        (state.selectedSemester ?? state.defaultSemester).isSecond ? 2 : 1;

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
          mediaPadding.bottom + 88,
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
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) => SchoolCalendarScreen(
                  initialSemester: defaultCalendarSemester,
                ),
              ),
            ),
          ),
          const SizedBox(height: 22),
          Text('校园工具', style: warmSectionTitleStyle(context)),
          const SizedBox(height: 10),
          WarmGroupedCard(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _CampusCompactActionRow(
                  rowKey: const ValueKey('campus-empty-rooms'),
                  icon: CupertinoIcons.square_grid_2x2,
                  warmForeground: const Color(0xFF2B6E4A),
                  darkForeground: const Color(0xFF7FD1A0),
                  title: '空教室查询',
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => EmptyClassroomScreen(state: state),
                    ),
                  ),
                ),
                const WarmCardDivider(),
                _CampusCompactActionRow(
                  rowKey: const ValueKey('campus-notices'),
                  icon: CupertinoIcons.news,
                  warmForeground: const Color(0xFF3E5C76),
                  darkForeground: const Color(0xFF9EC5E5),
                  title: '教务公告',
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => const AcademicNoticesScreen(),
                    ),
                  ),
                ),
                const WarmCardDivider(),
                _CampusCompactActionRow(
                  rowKey: const ValueKey('campus-map'),
                  icon: CupertinoIcons.map,
                  warmForeground: const Color(0xFF8A5A3B),
                  darkForeground: const Color(0xFFE2B48D),
                  title: '校园地图',
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => const CampusMapScreen(),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          Text('校园直达', style: warmSectionTitleStyle(context)),
          const SizedBox(height: 10),
          WarmGroupedCard(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) ...[
                  const YixiaoyuanExternalRow(),
                  const WarmCardDivider(),
                ],
                _CampusCompactActionRow(
                  rowKey: const ValueKey('campus-jwxt'),
                  icon: CupertinoIcons.desktopcomputer,
                  warmForeground: const Color(0xFF4A5568),
                  darkForeground: const Color(0xFFB3C0D4),
                  title: '教务系统',
                  external: true,
                  onTap: () => openCampusExternalUrl(
                    context,
                    campusJwxtUrl,
                    launcher: urlLauncher,
                  ),
                ),
                const WarmCardDivider(),
                _CampusCompactActionRow(
                  rowKey: const ValueKey('campus-website'),
                  icon: CupertinoIcons.globe,
                  warmForeground: const Color(0xFF3B6B6B),
                  darkForeground: const Color(0xFF8CCACA),
                  title: '学校官网',
                  external: true,
                  onTap: () => openCampusExternalUrl(
                    context,
                    campusOfficialWebsiteUrl,
                    launcher: urlLauncher,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

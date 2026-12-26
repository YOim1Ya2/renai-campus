import 'package:flutter/material.dart';

import '../../core/app_state.dart';
import '../../core/exam_reminders.dart';
import '../../core/semester.dart';
import '../../core/ui/actions.dart';
import '../../core/ui/dot_matrix_loader.dart';
import '../../core/ui/paper_haptics.dart';
import '../../core/ui/portal_widgets.dart';
import '../../theme/palette.dart';

class ExamScreen extends StatelessWidget {
  const ExamScreen({super.key, required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final warm = isWarmToday(context);
    final meta = state.examMeta;
    final selected = state.selectedSemester ?? state.defaultSemester;
    final choices = state.semesterChoices.toSet().toList();
    if (!choices.contains(selected)) choices.insert(0, selected);
    final now = state.now();
    final dark = colors.brightness == Brightness.dark;
    final badgeBg = warm
        ? WarmPaper.examBackground
        : (dark ? const Color(0xFF3A2418) : colors.primaryContainer);
    final badgeFg = warm
        ? WarmPaper.exam
        : (dark ? const Color(0xFFFDBA74) : colors.onPrimaryContainer);
    final secondaryColor = warm
        ? WarmPaper.inkSecondary
        : colors.onSurfaceVariant;
    final mutedColor = warm ? WarmPaper.inkMuted : colors.onSurfaceVariant;

    return Scaffold(
      appBar: AppBar(title: const Text('考试安排')),
      body: Column(
        children: [
          if (!state.hasSession)
            const NoticeBanner(text: '未登录教务：以下为本地缓存，联网后请刷新并登录。'),
          if (meta?.notice != null) NoticeBanner(text: meta!.notice!),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 4),
            child: DropdownButtonFormField<Semester>(
              initialValue: selected,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: '查询学期',
                isDense: true,
              ),
              items: [
                for (final term in choices)
                  DropdownMenuItem(value: term, child: Text(term.label)),
              ],
              onChanged: state.busy
                  ? null
                  : (term) async {
                      if (term == null) return;
                      PaperHaptics.tick();
                      await runPortalAction(
                        context,
                        state,
                        () => state.refreshExams(term: term),
                        success: '考试安排已刷新',
                      );
                    },
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 2),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    meta == null ? '尚未同步' : '共 ${state.exams.length} 场',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 12.5,
                      color: mutedColor,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                TextButton.icon(
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  onPressed: state.busy
                      ? null
                      : () {
                          PaperHaptics.tap();
                          runPortalAction(
                            context,
                            state,
                            state.refreshExams,
                            success: '考试安排已刷新',
                          );
                        },
                  icon: state.busy
                      ? DotMatrixLoader(
                          size: 16,
                          color: warm ? WarmPaper.ink : colors.primary,
                        )
                      : const Icon(Icons.refresh_rounded, size: 17),
                  label: const Text('刷新'),
                ),
              ],
            ),
          ),
          Expanded(
            child: meta == null
                ? LoginHint(state: state, message: '登录教务后刷新即可查看考试安排')
                : state.exams.isEmpty
                ? const EmptyHint(
                    icon: Icons.event_available_outlined,
                    title: '暂无考试安排',
                    detail: '该学期可能尚未发布考试安排',
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                    itemCount: state.exams.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, i) {
                      final e = state.exams[i];
                      final start = examStart(e.time);
                      final pill = start == null
                          ? null
                          : _countdownPill(
                              context,
                              start: start,
                              now: now,
                              warm: warm,
                            );
                      return Card(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 14,
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                width: 36,
                                height: 36,
                                decoration: BoxDecoration(
                                  color: badgeBg,
                                  borderRadius: BorderRadius.circular(11),
                                  border: Border.all(
                                    color: badgeFg.withValues(alpha: 0.16),
                                    width: 0.6,
                                  ),
                                ),
                                child: Icon(
                                  Icons.event_note_outlined,
                                  size: 19,
                                  color: badgeFg,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Expanded(
                                          child: Text(
                                            e.name.isEmpty
                                                ? e.courseName
                                                : e.name,
                                            style: theme.textTheme.titleMedium
                                                ?.copyWith(
                                                  fontSize: 15.5,
                                                  fontWeight: FontWeight.w700,
                                                  height: 1.25,
                                                  color: warm
                                                      ? WarmPaper.ink
                                                      : colors.onSurface,
                                                ),
                                          ),
                                        ),
                                        if (pill != null) ...[
                                          const SizedBox(width: 8),
                                          pill,
                                        ],
                                      ],
                                    ),
                                    if (e.courseName.isNotEmpty &&
                                        e.name.isNotEmpty) ...[
                                      const SizedBox(height: 2),
                                      Text(
                                        e.courseName,
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                              fontSize: 12,
                                              color: mutedColor,
                                            ),
                                      ),
                                    ],
                                    const SizedBox(height: 8),
                                    Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Padding(
                                          padding: const EdgeInsets.only(
                                            top: 2,
                                          ),
                                          child: Icon(
                                            Icons.schedule_rounded,
                                            size: 13,
                                            color: mutedColor,
                                          ),
                                        ),
                                        const SizedBox(width: 5),
                                        Expanded(
                                          child: Text(
                                            e.time.isEmpty ? '待通知' : e.time,
                                            style: theme.textTheme.bodySmall
                                                ?.copyWith(
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.w600,
                                                  height: 1.25,
                                                  color: secondaryColor,
                                                  fontFeatures: const [
                                                    FontFeature.tabularFigures(),
                                                  ],
                                                ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Padding(
                                          padding: const EdgeInsets.only(
                                            top: 2,
                                          ),
                                          child: Icon(
                                            Icons.location_on_outlined,
                                            size: 13,
                                            color: mutedColor,
                                          ),
                                        ),
                                        const SizedBox(width: 5),
                                        Expanded(
                                          child: Text(
                                            e.room.isEmpty ? '待通知' : e.room,
                                            style: theme.textTheme.bodySmall
                                                ?.copyWith(
                                                  fontSize: 12,
                                                  height: 1.25,
                                                  color: mutedColor,
                                                  fontFeatures: const [
                                                    FontFeature.tabularFigures(),
                                                  ],
                                                ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    if (e.seat.isNotEmpty) ...[
                                      const SizedBox(height: 4),
                                      Text(
                                        e.seat,
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                              fontSize: 11.5,
                                              color: mutedColor,
                                              fontFeatures: const [
                                                FontFeature.tabularFigures(),
                                              ],
                                            ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _countdownPill(
    BuildContext context, {
    required DateTime start,
    required DateTime now,
    required bool warm,
  }) {
    final colors = Theme.of(context).colorScheme;
    final ended = !start.isAfter(now);
    final days = examDays(start, now);
    final soon = !ended && days <= 7;
    final label = ended
        ? '已结束'
        : switch (days) {
            0 => '今天',
            1 => '明天',
            _ => '还有 $days 天',
          };
    final dark = colors.brightness == Brightness.dark;
    final fg = soon
        ? (warm
              ? WarmPaper.exam
              : (dark ? const Color(0xFFFDBA74) : colors.onPrimaryContainer))
        : (warm ? WarmPaper.inkSecondary : colors.onSurfaceVariant);
    final bg = soon
        ? (warm
              ? WarmPaper.examBackground
              : (dark ? const Color(0xFF3A2418) : colors.primaryContainer))
        : (warm ? WarmPaper.groove : colors.surfaceContainerHighest);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            height: 1.15,
            color: fg,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ),
    );
  }
}

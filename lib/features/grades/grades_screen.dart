import 'package:flutter/material.dart';

import '../../core/app_state.dart';
import '../../core/semester.dart';
import '../../core/ui/actions.dart';
import '../../core/ui/dot_matrix_loader.dart';
import '../../core/ui/paper_haptics.dart';
import '../../core/ui/portal_widgets.dart';
import '../../theme/palette.dart';

class GradesScreen extends StatelessWidget {
  const GradesScreen({super.key, required this.state});
  final AppState state;

  Future<void> _select(BuildContext context, String value) => runPortalAction(
    context,
    state,
    () => value == 'all'
        ? state.refreshGrades(allTerms: true)
        : state.refreshGrades(requested: _byKey(value)),
    success: '成绩已刷新',
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final warm = isWarmToday(context);
    final meta = state.gradeMeta;
    final selected = meta?.allTerms == true
        ? 'all'
        : (meta?.termKey ?? state.defaultSemester.key);
    final choices = state.semesterChoices.toList();
    if (!choices.any((s) => s.key == selected)) {
      choices.insert(0, state.defaultSemester);
    }

    return Scaffold(
      appBar: AppBar(title: const Text('成绩查询')),
      body: Column(
        children: [
          if (!state.hasSession)
            const NoticeBanner(text: '未登录教务：以下为本地缓存，联网后请刷新并登录。'),
          if (meta?.notice != null) NoticeBanner(text: meta!.notice!),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 4),
            child: DropdownButtonFormField<String>(
              initialValue: selected,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: '查询学期',
                isDense: true,
              ),
              items: [
                const DropdownMenuItem(value: 'all', child: Text('全部学期')),
                for (final term in choices)
                  DropdownMenuItem(value: term.key, child: Text(term.label)),
              ],
              onChanged: state.busy
                  ? null
                  : (value) {
                      if (value != null) {
                        PaperHaptics.tick();
                        _select(context, value);
                      }
                    },
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 2),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    meta == null
                        ? '尚未同步'
                        : '${meta.termLabel} · ${state.grades.length} 门',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 12.5,
                      color: warm
                          ? WarmPaper.inkMuted
                          : colors.onSurfaceVariant,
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
                            state.refreshGrades,
                            success: '成绩已刷新',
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
                ? LoginHint(state: state, message: '登录教务后刷新即可查看成绩')
                : state.grades.isEmpty
                ? const EmptyHint(
                    icon: Icons.assignment_outlined,
                    title: '暂无成绩记录',
                    detail: '该学期可能尚未公布成绩，或还未参加考试',
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                    itemCount: state.grades.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, i) {
                      final g = state.grades[i];
                      final rawScore = g.score.trim();
                      final numeric = double.tryParse(rawScore);
                      final isNumeric = numeric != null || rawScore.isEmpty;
                      final failing = numeric != null && numeric < 60;
                      final metaText = [
                        g.nature,
                        g.examType,
                        g.teacher,
                      ].where((e) => e.isNotEmpty).join(' · ');

                      return Card(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 14,
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      g.courseName,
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
                                    const SizedBox(height: 6),
                                    Text(
                                      '${g.credit.isEmpty ? '—' : '${g.credit} 学分'} · 绩点 ${g.gpa.isEmpty ? '—' : g.gpa}',
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w600,
                                            color: warm
                                                ? WarmPaper.inkSecondary
                                                : colors.onSurfaceVariant,
                                            fontFeatures: const [
                                              FontFeature.tabularFigures(),
                                            ],
                                          ),
                                    ),
                                    if (metaText.isNotEmpty) ...[
                                      const SizedBox(height: 3),
                                      Text(
                                        metaText,
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                              fontSize: 11.5,
                                              color: warm
                                                  ? WarmPaper.inkMuted
                                                  : colors.onSurfaceVariant,
                                            ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              const SizedBox(width: 12),
                              Text(
                                rawScore.isEmpty ? '—' : rawScore,
                                style: isNumeric
                                    ? TextStyle(
                                        fontSize: 22,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: -0.4,
                                        color: failing
                                            ? colors.error
                                            : (warm
                                                  ? WarmPaper.ink
                                                  : colors.primary),
                                        fontFeatures: const [
                                          FontFeature.tabularFigures(),
                                        ],
                                      )
                                    : TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.w700,
                                        color: warm
                                            ? WarmPaper.ink
                                            : colors.primary,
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
}

Semester _byKey(String key) {
  final value = Semester.fromKey(key);
  if (value == null) throw StateError('bad semester');
  return value;
}

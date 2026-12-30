import 'dart:math' as math;

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';

import '../../core/app_state.dart';
import '../../core/semester.dart';
import '../../core/ui/actions.dart';
import '../../core/ui/paper_haptics.dart';
import '../../core/ui/portal_widgets.dart';
import '../../core/ui/semester_wheel_sheet.dart';
import '../../core/ui/taut_bouncing_scroll_physics.dart';
import '../../core/ui/warm_grouped_card.dart';
import '../../core/ui/warm_pull_to_refresh.dart';
import '../../data/tjrac_models.dart';
import '../../theme/palette.dart';

/// Credit-weighted summary metrics displayed above the grades list.
@visibleForTesting
class GradeSummaryStats {
  const GradeSummaryStats({
    required this.weightedGpa,
    required this.totalCredit,
    required this.count,
  });

  final double? weightedGpa;
  final double? totalCredit;
  final int count;

  String get gpaText =>
      weightedGpa == null ? '—' : weightedGpa!.toStringAsFixed(2);
  String get creditText =>
      totalCredit == null ? '—' : totalCredit!.toStringAsFixed(1);

  static bool isFailingScore(String rawScore) {
    final s = rawScore.trim();
    if (s.isEmpty || s == '—' || s == '缓考') return false;
    final numeric = double.tryParse(s);
    if (numeric != null) return numeric < 60;
    final upper = s.toUpperCase();
    return upper == 'F' ||
        s.contains('不及格') ||
        s.contains('不通过') ||
        s.contains('不合格') ||
        s.contains('缺考') ||
        s.contains('作弊');
  }

  static double _gradeRank(GradeRecord g) {
    final passingBonus = isFailingScore(g.score) ? 0.0 : 1000.0;
    final gpa = double.tryParse(g.gpa.trim());
    if (gpa != null) return passingBonus + 100.0 + gpa;
    final score = double.tryParse(g.score.trim());
    if (score != null) return passingBonus + score;
    return passingBonus;
  }

  static List<GradeRecord> _dedupeByCourse(List<GradeRecord> grades) {
    final order = <String>[];
    final best = <String, GradeRecord>{};
    for (var i = 0; i < grades.length; i++) {
      final g = grades[i];
      final code = g.courseCode.trim();
      final name = g.courseName.trim();
      final key = code.isNotEmpty && name.isNotEmpty
          ? 'course:$code::$name'
          : (code.isNotEmpty
                ? 'code:$code'
                : (name.isNotEmpty ? 'name:$name' : 'idx:$i'));
      final existing = best[key];
      if (existing == null) {
        order.add(key);
        best[key] = g;
      } else if (_gradeRank(g) >= _gradeRank(existing)) {
        best[key] = g;
      }
    }
    return [for (final k in order) best[k]!];
  }

  factory GradeSummaryStats.fromGrades(List<GradeRecord> grades) {
    final effective = _dedupeByCourse(grades);
    var weightedSum = 0.0;
    var weightedCredit = 0.0;
    var earnedCreditSum = 0.0;
    var hasCredit = false;

    for (final g in effective) {
      final credit = double.tryParse(g.credit.trim());
      if (credit != null && credit >= 0) {
        hasCredit = true;
        if (!isFailingScore(g.score)) {
          earnedCreditSum += credit;
        }
      }
      if (credit != null && credit > 0) {
        final gpa = double.tryParse(g.gpa.trim());
        if (gpa != null) {
          weightedSum += credit * gpa;
          weightedCredit += credit;
        }
      }
    }

    return GradeSummaryStats(
      weightedGpa: weightedCredit > 0 ? weightedSum / weightedCredit : null,
      totalCredit: hasCredit ? earnedCreditSum : null,
      count: effective.length,
    );
  }
}

/// Resolves semantic foreground color for a score string across all 7 themes.
///
/// Strictly switches by [dark] without consulting `isWarmToday` so every light
/// and dark theme uses consistent semantic color contrast.
@visibleForTesting
Color gradeScoreColor(
  String rawScore, {
  required bool dark,
  required ColorScheme colors,
}) {
  final s = rawScore.trim();
  if (s.isEmpty || s == '—' || s == '缓考') {
    return colors.onSurfaceVariant;
  }

  final numeric = double.tryParse(s);
  if (numeric != null) {
    if (numeric >= 90) {
      return dark ? const Color(0xFF86EFAC) : const Color(0xFF15803D);
    }
    if (numeric >= 70) {
      return colors.onSurface;
    }
    if (numeric >= 60) {
      return dark ? const Color(0xFFE5C494) : const Color(0xFF8C5E2A);
    }
    return dark ? const Color(0xFFFFB4AB) : const Color(0xFFA52E2A);
  }

  final upper = s.toUpperCase();
  if (upper == 'F' ||
      s.contains('不及格') ||
      s.contains('不通过') ||
      s.contains('不合格') ||
      s.contains('缺考') ||
      s.contains('作弊')) {
    return dark ? const Color(0xFFFFB4AB) : const Color(0xFFA52E2A);
  }
  if (upper == 'A+' ||
      upper == 'A' ||
      upper == 'A-' ||
      s == '优秀' ||
      s == '优') {
    return dark ? const Color(0xFF86EFAC) : const Color(0xFF15803D);
  }
  if (upper == 'B' ||
      upper == 'B+' ||
      upper == 'B-' ||
      s == '良好' ||
      s == '良' ||
      s == '通过' ||
      s == '合格' ||
      s == '免修') {
    return colors.onSurface;
  }
  if (upper == 'C' ||
      upper == 'C+' ||
      upper == 'C-' ||
      upper == 'D' ||
      upper == 'D+' ||
      upper == 'D-' ||
      s == '中等' ||
      s == '中' ||
      s == '及格') {
    return dark ? const Color(0xFFE5C494) : const Color(0xFF8C5E2A);
  }
  return colors.onSurface;
}

class GradesScreen extends StatelessWidget {
  const GradesScreen({super.key, required this.state});
  final AppState state;

  Future<void> _refresh(
    BuildContext context, {
    required CacheMeta? meta,
    required Semester currentSemester,
  }) => runPortalAction(context, state, () {
    if (meta == null) return state.refreshGrades();
    if (meta.allTerms) return state.refreshGrades(allTerms: true);
    return state.refreshGrades(requested: currentSemester);
  }, success: '成绩已刷新');

  Future<void> _openSemesterPicker(
    BuildContext context, {
    required Semester currentSemester,
    required bool isAllTerms,
  }) async {
    final current = isAllTerms
        ? const SemesterSelection.allTerms()
        : SemesterSelection.semester(currentSemester);
    final result = await showSemesterWheelSheet(
      context: context,
      choices: state.semesterChoices,
      initialSemester: currentSemester,
      initialAllTerms: isAllTerms,
      allowAllTerms: true,
    );
    if (!context.mounted || result == null || result == current) return;
    await runPortalAction(
      context,
      state,
      () => result.allTerms
          ? state.refreshGrades(allTerms: true)
          : state.refreshGrades(requested: result.semester),
      success: '成绩已刷新',
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) {
        final theme = Theme.of(context);
        final colors = theme.colorScheme;
        final dark = colors.brightness == Brightness.dark;
        final warm = isWarmToday(context);
        final meta = state.gradeMeta;
        final isAllTerms = meta?.allTerms == true;
        final selectedSemester = isAllTerms
            ? state.defaultSemester
            : (Semester.fromKey(meta?.termKey) ?? state.defaultSemester);
        final termLabel = isAllTerms
            ? (meta?.termLabel.trim().isNotEmpty == true
                  ? meta!.termLabel.trim()
                  : allTermsLabel)
            : (meta != null && meta.termLabel.trim().isNotEmpty
                  ? meta.termLabel.trim()
                  : selectedSemester.label);

        final rawNotice = meta?.notice?.trim();
        final showMetaNotice =
            rawNotice != null &&
            rawNotice.isNotEmpty &&
            !(state.grades.isEmpty && rawNotice.contains('暂无成绩'));
        final showSummary = meta != null && state.grades.isNotEmpty;
        final summary = showSummary
            ? GradeSummaryStats.fromGrades(state.grades)
            : null;
        final bottomInset = MediaQuery.paddingOf(context).bottom;

        return Scaffold(
          appBar: AppBar(
            title: const Text('成绩查询'),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 16),
                child: Center(
                  child: GlassRefreshButton(
                    key: const ValueKey('refresh-成绩查询'),
                    busy: state.busy,
                    onTap: () {
                      PaperHaptics.tap();
                      _refresh(
                        context,
                        meta: meta,
                        currentSemester: selectedSemester,
                      );
                    },
                  ),
                ),
              ),
            ],
          ),
          body: SafeArea(
            top: false,
            bottom: false,
            child: LayoutBuilder(
              builder: (context, constraints) => WarmPullToRefresh(
                topOffset: 8,
                busy: state.busy,
                onRefresh: () => _refresh(
                  context,
                  meta: meta,
                  currentSemester: selectedSemester,
                ),
                child: SingleChildScrollView(
                  physics: const TautBouncingScrollPhysics.pullToRefresh(),
                  padding: EdgeInsets.fromLTRB(20, 8, 20, bottomInset + 24),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 720),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (!state.hasSession)
                            const NoticeBanner(
                              margin: EdgeInsets.only(bottom: 10),
                              text: '未登录教务：以下为本地缓存，联网后请刷新并登录。',
                            ),
                          if (showMetaNotice)
                            NoticeBanner(
                              margin: const EdgeInsets.only(bottom: 10),
                              text: rawNotice,
                            ),
                          SemesterSelectorBar(
                            key: const ValueKey('grades-semester-selector'),
                            label: termLabel,
                            busy: state.busy,
                            onTap: () => _openSemesterPicker(
                              context,
                              currentSemester: selectedSemester,
                              isAllTerms: isAllTerms,
                            ),
                          ),
                          if (summary != null) ...[
                            const SizedBox(height: 12),
                            _GradeSummaryCard(stats: summary),
                          ],
                          const SizedBox(height: 14),
                          if (meta == null)
                            ConstrainedBox(
                              constraints: BoxConstraints(
                                minHeight: math.max(
                                  220,
                                  constraints.maxHeight - 160,
                                ),
                              ),
                              child: LoginHint(
                                state: state,
                                message: '登录教务后刷新即可查看成绩',
                              ),
                            )
                          else if (state.grades.isEmpty)
                            ConstrainedBox(
                              constraints: BoxConstraints(
                                minHeight: math.max(
                                  220,
                                  constraints.maxHeight - 160,
                                ),
                              ),
                              child: const EmptyHint(
                                icon: CupertinoIcons.doc_text,
                                title: '暂无成绩记录',
                                detail: '该学期可能尚未公布成绩，或还未参加考试',
                              ),
                            )
                          else if (isAllTerms &&
                              state.grades.any((g) => g.hasTermInfo))
                            ..._buildGroupedByTerm(
                              context,
                              state.grades,
                              dark: dark,
                              warm: warm,
                            )
                          else
                            WarmGroupedCard(
                              key: const ValueKey('grades-grouped-card'),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  for (
                                    var i = 0;
                                    i < state.grades.length;
                                    i++
                                  ) ...[
                                    if (i > 0)
                                      const WarmCardDivider(
                                        indent: 16,
                                        endIndent: 16,
                                      ),
                                    _GradeRow(
                                      record: state.grades[i],
                                      dark: dark,
                                      warm: warm,
                                    ),
                                  ],
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  List<Widget> _buildGroupedByTerm(
    BuildContext context,
    List<GradeRecord> grades, {
    required bool dark,
    required bool warm,
  }) {
    final grouped = <String, ({int sortKey, List<GradeRecord> items})>{};
    for (final g in grades) {
      final label = g.termLabel.isNotEmpty ? g.termLabel : '其他学期';
      final entry = grouped.putIfAbsent(
        label,
        () => (sortKey: g.termSortKey, items: <GradeRecord>[]),
      );
      entry.items.add(g);
    }
    final sections = grouped.entries.toList()
      ..sort((a, b) => b.value.sortKey.compareTo(a.value.sortKey));

    return [
      for (var s = 0; s < sections.length; s++) ...[
        if (s > 0) const SizedBox(height: 18),
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Text(
            sections[s].key,
            style: warmSectionTitleStyle(context),
          ),
        ),
        WarmGroupedCard(
          key: s == 0 ? const ValueKey('grades-grouped-card') : null,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < sections[s].value.items.length; i++) ...[
                if (i > 0) const WarmCardDivider(indent: 16, endIndent: 16),
                _GradeRow(
                  record: sections[s].value.items[i],
                  dark: dark,
                  warm: warm,
                ),
              ],
            ],
          ),
        ),
      ],
    ];
  }
}

class _GradeSummaryCard extends StatelessWidget {
  const _GradeSummaryCard({required this.stats});
  final GradeSummaryStats stats;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final warm = isWarmToday(context);
    final numberColor = warm ? WarmPaper.ink : colors.onSurface;
    final labelColor = warm ? WarmPaper.inkMuted : colors.onSurfaceVariant;
    final dividerColor = warmCardDividerColor(context);

    final numberStyle = TextStyle(
      fontSize: 19,
      fontWeight: FontWeight.w700,
      height: 1.15,
      letterSpacing: -0.3,
      color: numberColor,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final unitStyle = TextStyle(
      fontSize: 12.5,
      fontWeight: FontWeight.w600,
      height: 1.15,
      color: labelColor,
    );
    final labelStyle = theme.textTheme.bodySmall?.copyWith(
      fontSize: 11.5,
      fontWeight: FontWeight.w500,
      height: 1.2,
      color: labelColor,
    );

    Widget metric({required Widget value, required String label}) => Expanded(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          value,
          const SizedBox(height: 4),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: labelStyle,
          ),
        ],
      ),
    );

    Widget divider() => Container(
      width: 0.5,
      margin: const EdgeInsets.symmetric(vertical: 4),
      color: dividerColor,
    );

    return WarmGroupedCard(
      key: const ValueKey('grades-summary-card'),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
        child: IntrinsicHeight(
          child: Row(
            children: [
              metric(
                value: Text(stats.gpaText, maxLines: 1, style: numberStyle),
                label: '参考绩点',
              ),
              divider(),
              metric(
                value: Text(stats.creditText, maxLines: 1, style: numberStyle),
                label: '总学分',
              ),
              divider(),
              metric(
                value: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(text: '${stats.count}', style: numberStyle),
                      TextSpan(text: ' 门', style: unitStyle),
                    ],
                  ),
                  maxLines: 1,
                ),
                label: '课程门数',
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GradeRow extends StatelessWidget {
  const _GradeRow({
    required this.record,
    required this.dark,
    required this.warm,
  });

  final GradeRecord record;
  final bool dark;
  final bool warm;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final rawScore = record.score.trim();
    final numeric = double.tryParse(rawScore);
    final isNumeric = numeric != null || rawScore.isEmpty;
    final scoreColor = gradeScoreColor(rawScore, dark: dark, colors: colors);
    final credit = record.credit.trim();
    final gpa = record.gpa.trim();
    final metaText = [
      record.nature,
      record.examType,
      record.teacher,
    ].map((e) => e.trim()).where((e) => e.isNotEmpty && e != '无').join(' · ');

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  record.courseName,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w600,
                    height: 1.28,
                    color: warm ? WarmPaper.ink : colors.onSurface,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  '${credit.isEmpty ? '—' : '$credit 学分'} · 绩点 ${gpa.isEmpty ? '—' : gpa}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                    height: 1.25,
                    color: warm
                        ? WarmPaper.inkSecondary
                        : colors.onSurfaceVariant,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                if (metaText.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    metaText,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w400,
                      height: 1.25,
                      color: warm
                          ? WarmPaper.inkMuted
                          : colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 14),
          Text(
            rawScore.isEmpty ? '—' : rawScore,
            softWrap: false,
            style: isNumeric
                ? TextStyle(
                    fontSize: 25,
                    fontWeight: FontWeight.w700,
                    height: 1.1,
                    letterSpacing: -0.6,
                    color: scoreColor,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  )
                : TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    height: 1.15,
                    color: scoreColor,
                  ),
          ),
        ],
      ),
    );
  }
}

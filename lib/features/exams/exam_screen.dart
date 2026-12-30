import 'dart:math' as math;

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';

import '../../core/app_state.dart';
import '../../core/exam_reminders.dart';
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

class _ExamEntry {
  const _ExamEntry({
    required this.record,
    required this.start,
    required this.end,
    required this.ongoing,
    required this.originalIndex,
  });

  final ExamRecord record;
  final DateTime? start;
  final DateTime? end;
  final bool ongoing;
  final int originalIndex;
}

class ExamScreen extends StatelessWidget {
  const ExamScreen({super.key, required this.state});
  final AppState state;

  Future<void> _refresh(
    BuildContext context, {
    required CacheMeta? meta,
    required Semester currentSemester,
  }) => runPortalAction(context, state, () {
    if (meta == null && state.selectedSemester == null) {
      return state.refreshExams();
    }
    return state.refreshExams(term: currentSemester);
  }, success: '考试安排已刷新');

  Future<void> _openSemesterPicker(
    BuildContext context, {
    required Semester currentSemester,
  }) async {
    final result = await showSemesterWheelSheet(
      context: context,
      choices: state.semesterChoices,
      initialSemester: currentSemester,
      allowAllTerms: false,
    );
    if (!context.mounted ||
        result == null ||
        result.semester == null ||
        result.semester == currentSemester) {
      return;
    }
    await runPortalAction(
      context,
      state,
      () => state.refreshExams(term: result.semester),
      success: '考试安排已刷新',
    );
  }

  ({List<_ExamEntry> upcoming, List<_ExamEntry> ended}) _partitionExams(
    List<ExamRecord> source,
    DateTime now,
  ) {
    final upcoming = <_ExamEntry>[];
    final ended = <_ExamEntry>[];
    for (var i = 0; i < source.length; i++) {
      final record = source[i];
      final start = examStart(record.time);
      final end = examEnd(record.time);
      final ongoing = start != null && isExamOngoing(start, end, now);
      final entry = _ExamEntry(
        record: record,
        start: start,
        end: end,
        ongoing: ongoing,
        originalIndex: i,
      );
      if (start != null && isExamEnded(start, end, now)) {
        ended.add(entry);
      } else {
        upcoming.add(entry);
      }
    }

    upcoming.sort((a, b) {
      if (a.ongoing != b.ongoing) return a.ongoing ? -1 : 1;
      if (a.start != null && b.start != null) {
        final order = a.start!.compareTo(b.start!);
        return order != 0 ? order : a.originalIndex.compareTo(b.originalIndex);
      }
      if (a.start != null) return -1;
      if (b.start != null) return 1;
      return a.originalIndex.compareTo(b.originalIndex);
    });

    ended.sort((a, b) {
      final order = b.start!.compareTo(a.start!);
      return order != 0 ? order : a.originalIndex.compareTo(b.originalIndex);
    });

    return (upcoming: upcoming, ended: ended);
  }

  String _summaryText(int upcomingCount, int endedCount) {
    if (upcomingCount > 0 && endedCount > 0) {
      return '待考 $upcomingCount 场 · 已结束 $endedCount 场';
    }
    if (upcomingCount > 0) {
      return '待考 $upcomingCount 场';
    }
    return '已结束 $endedCount 场';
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
        final meta = state.examMeta;
        final selected =
            Semester.fromKey(meta?.termKey) ??
            state.selectedSemester ??
            state.defaultSemester;
        final termLabel = meta != null && meta.termLabel.trim().isNotEmpty
            ? meta.termLabel.trim()
            : selected.label;
        final now = state.now();

        final rawNotice = meta?.notice?.trim();
        final showMetaNotice =
            rawNotice != null &&
            rawNotice.isNotEmpty &&
            !(state.exams.isEmpty && rawNotice.contains('暂无考试'));

        final sections = meta != null && state.exams.isNotEmpty
            ? _partitionExams(state.exams, now)
            : (upcoming: const <_ExamEntry>[], ended: const <_ExamEntry>[]);
        final bottomInset = MediaQuery.paddingOf(context).bottom;
        final mutedColor = warm ? WarmPaper.inkMuted : colors.onSurfaceVariant;

        return Scaffold(
          appBar: AppBar(
            title: const Text('考试安排'),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 16),
                child: Center(
                  child: GlassRefreshButton(
                    key: const ValueKey('refresh-考试安排'),
                    busy: state.busy,
                    onTap: () {
                      PaperHaptics.tap();
                      _refresh(context, meta: meta, currentSemester: selected);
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
                onRefresh: () =>
                    _refresh(context, meta: meta, currentSemester: selected),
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
                            key: const ValueKey('exams-semester-selector'),
                            label: termLabel,
                            busy: state.busy,
                            onTap: () => _openSemesterPicker(
                              context,
                              currentSemester: selected,
                            ),
                          ),
                          if (meta != null && state.exams.isNotEmpty) ...[
                            const SizedBox(height: 10),
                            Padding(
                              padding: const EdgeInsets.only(left: 4),
                              child: Text(
                                _summaryText(
                                  sections.upcoming.length,
                                  sections.ended.length,
                                ),
                                key: const ValueKey('exams-summary-line'),
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w500,
                                  color: mutedColor,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ),
                          ],
                          if (meta == null) ...[
                            const SizedBox(height: 14),
                            ConstrainedBox(
                              constraints: BoxConstraints(
                                minHeight: math.max(
                                  220,
                                  constraints.maxHeight - 160,
                                ),
                              ),
                              child: LoginHint(
                                state: state,
                                message: '登录教务后刷新即可查看考试安排',
                              ),
                            ),
                          ] else if (state.exams.isEmpty) ...[
                            const SizedBox(height: 14),
                            ConstrainedBox(
                              constraints: BoxConstraints(
                                minHeight: math.max(
                                  220,
                                  constraints.maxHeight - 160,
                                ),
                              ),
                              child: const EmptyHint(
                                icon: CupertinoIcons.calendar_badge_minus,
                                title: '暂无考试安排',
                                detail: '该学期可能尚未发布考试安排',
                              ),
                            ),
                          ] else ...[
                            if (sections.upcoming.isNotEmpty) ...[
                              const SizedBox(height: 16),
                              Padding(
                                padding: const EdgeInsets.only(
                                  left: 4,
                                  bottom: 10,
                                ),
                                child: Text(
                                  '即将考试',
                                  style: warmSectionTitleStyle(context),
                                ),
                              ),
                              for (
                                var i = 0;
                                i < sections.upcoming.length;
                                i++
                              ) ...[
                                if (i > 0) const SizedBox(height: 11),
                                _ExamCard(
                                  entry: sections.upcoming[i],
                                  now: now,
                                  ended: false,
                                  dark: dark,
                                  warm: warm,
                                ),
                              ],
                            ],
                            if (sections.ended.isNotEmpty) ...[
                              SizedBox(
                                height: sections.upcoming.isNotEmpty ? 22 : 16,
                              ),
                              Padding(
                                padding: const EdgeInsets.only(
                                  left: 4,
                                  bottom: 10,
                                ),
                                child: Text(
                                  '已结束',
                                  style: warmSectionTitleStyle(context),
                                ),
                              ),
                              for (
                                var i = 0;
                                i < sections.ended.length;
                                i++
                              ) ...[
                                if (i > 0) const SizedBox(height: 11),
                                Opacity(
                                  opacity: 0.62,
                                  child: _ExamCard(
                                    entry: sections.ended[i],
                                    now: now,
                                    ended: true,
                                    dark: dark,
                                    warm: warm,
                                  ),
                                ),
                              ],
                            ],
                          ],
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
}

class _ExamCard extends StatelessWidget {
  const _ExamCard({
    required this.entry,
    required this.now,
    required this.ended,
    required this.dark,
    required this.warm,
  });

  final _ExamEntry entry;
  final DateTime now;
  final bool ended;
  final bool dark;
  final bool warm;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final e = entry.record;
    final start = entry.start;

    final courseName = e.courseName.trim();
    final batchName = e.name.trim();
    final title = courseName.isNotEmpty
        ? courseName
        : (batchName.isNotEmpty ? batchName : '未命名考试');
    final showSubtitle = batchName.isNotEmpty && batchName != title;

    final days = start != null ? examDays(start, now) : null;
    final urgent = !ended && (entry.ongoing || (days != null && days <= 7));
    final distant = !ended && !entry.ongoing && days != null && days > 7;

    final timeText = e.time.trim().isEmpty ? '待安排' : e.time.trim();
    final location = e.displayLocation;
    final locationText = location.isEmpty ? '待安排' : location;

    final inkColor = warm ? WarmPaper.ink : colors.onSurface;
    final secondaryColor = warm
        ? WarmPaper.inkSecondary
        : colors.onSurfaceVariant;
    final mutedColor = warm ? WarmPaper.inkMuted : colors.onSurfaceVariant;

    final clockColor = urgent
        ? (dark ? const Color(0xFFFDBA74) : const Color(0xFFC2410C))
        : distant
        ? (dark ? const Color(0xFFE5C494) : const Color(0xFF8C5E2A))
        : mutedColor;

    return WarmGroupedCard(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        title,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          height: 1.25,
                          color: inkColor,
                        ),
                      ),
                      if (showSubtitle) ...[
                        const SizedBox(height: 3),
                        Text(
                          batchName,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontSize: 12,
                            fontWeight: FontWeight.w400,
                            height: 1.25,
                            color: mutedColor,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                _ExamCountdownText(
                  start: start,
                  now: now,
                  ongoing: entry.ongoing,
                  ended: ended,
                  dark: dark,
                  warm: warm,
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 1.5),
                  child: Icon(
                    CupertinoIcons.clock,
                    size: 15,
                    color: clockColor,
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    timeText,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      height: 1.3,
                      color: ended ? secondaryColor : inkColor,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 5),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 1.5),
                  child: Icon(
                    CupertinoIcons.location,
                    size: 15,
                    color: mutedColor,
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    locationText,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      height: 1.3,
                      color: secondaryColor,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ExamCountdownText extends StatelessWidget {
  const _ExamCountdownText({
    required this.start,
    required this.now,
    required this.ongoing,
    required this.ended,
    required this.dark,
    required this.warm,
  });

  final DateTime? start;
  final DateTime now;
  final bool ongoing;
  final bool ended;
  final bool dark;
  final bool warm;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final inactive = dark
        ? colors.onSurfaceVariant
        : (warm ? WarmPaper.inkMuted : colors.onSurfaceVariant);

    if (start == null) {
      return _plain('待安排', inactive);
    }
    if (ended) return _plain('已结束', inactive);
    if (ongoing) {
      final fg = dark ? const Color(0xFFFDBA74) : const Color(0xFFC2410C);
      return Text(
        '进行中',
        maxLines: 1,
        softWrap: false,
        style: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w700,
          height: 1.15,
          color: fg,
        ),
      );
    }

    final days = examDays(start!, now);
    final urgent = days <= 7;
    final fg = urgent
        ? (dark ? const Color(0xFFFDBA74) : const Color(0xFFC2410C))
        : (dark ? const Color(0xFFE5C494) : const Color(0xFF8C5E2A));
    if (days <= 1) {
      return Text(
        days == 0 ? '今天' : '明天',
        maxLines: 1,
        softWrap: false,
        style: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w700,
          height: 1.15,
          color: fg,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      );
    }
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: '$days',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              height: 1.0,
              color: fg,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          TextSpan(
            text: ' 天后',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w500,
              height: 1.0,
              color: urgent ? fg : inactive,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
      maxLines: 1,
      softWrap: false,
    );
  }

  Widget _plain(String label, Color color) => Text(
    label,
    maxLines: 1,
    softWrap: false,
    style: TextStyle(
      fontSize: 13,
      fontWeight: FontWeight.w600,
      height: 1.2,
      color: color,
      fontFeatures: const [FontFeature.tabularFigures()],
    ),
  );
}

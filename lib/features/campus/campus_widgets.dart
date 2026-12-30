part of 'campus_screen.dart';

String _campusTwoDigits(int value) => value.toString().padLeft(2, '0');

class _CampusPressableBlock extends StatefulWidget {
  const _CampusPressableBlock({
    super.key,
    required this.onTap,
    required this.child,
  });

  final VoidCallback onTap;
  final Widget child;

  @override
  State<_CampusPressableBlock> createState() => _CampusPressableBlockState();
}

class _CampusPressableBlockState extends State<_CampusPressableBlock> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed != value && mounted) {
      setState(() => _pressed = value);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final highlightColor = dark
        ? const Color(0x0FFFFFFF)
        : const Color(0x0A181816);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _setPressed(true),
      onTapUp: (_) => _setPressed(false),
      onTapCancel: () => _setPressed(false),
      onTap: () {
        PaperHaptics.tap();
        widget.onTap();
      },
      child: ColoredBox(
        color: _pressed ? highlightColor : Colors.transparent,
        child: reduced
            ? widget.child
            : AnimatedScale(
                scale: _pressed ? 0.988 : 1.0,
                duration: Duration(milliseconds: _pressed ? 85 : 220),
                curve: _pressed
                    ? PaperPressable.curve
                    : PaperPressable.releaseCurve,
                child: widget.child,
              ),
      ),
    );
  }
}

class _GradesOverviewBlock extends StatelessWidget {
  const _GradesOverviewBlock({required this.state, required this.onTap});

  final AppState state;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final warm = isWarmToday(context);
    final ink = warm ? WarmPaper.ink : colors.onSurface;
    final muted = warm ? WarmPaper.inkMuted : colors.onSurfaceVariant;
    final grades = state.grades;
    final hasGrades = grades.isNotEmpty;
    // 全部学期模式下若含学年学期信息，优先按最新学期排序后取前 2 条展示。
    final orderedGrades =
        state.gradeMeta?.allTerms == true && grades.any((g) => g.hasTermInfo)
        ? (List<GradeRecord>.of(grades)
            ..sort((a, b) => b.termSortKey.compareTo(a.termSortKey)))
        : grades;
    final preview = orderedGrades.take(2).toList(growable: false);

    return _CampusPressableBlock(
      key: const ValueKey('open-grades'),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                WarmIconBadge(
                  icon: CupertinoIcons.chart_bar,
                  background: warm
                      ? const Color(0xFFF2ECE1)
                      : (dark
                            ? const Color(0xFF30281F)
                            : colors.primaryContainer),
                  foreground: warm
                      ? const Color(0xFF7A5C38)
                      : (dark
                            ? const Color(0xFFDFBA88)
                            : colors.onPrimaryContainer),
                ),
                const SizedBox(width: 12),
                Text(
                  '成绩查询',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w600,
                    height: 1.25,
                    color: ink,
                  ),
                ),
                const SizedBox(width: 10),
                const Spacer(),
                const WarmChevron(),
              ],
            ),
            const SizedBox(height: 12),
            if (hasGrades) ...[
              for (var i = 0; i < preview.length; i++) ...[
                if (i > 0) const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        preview[i].courseName.trim().isEmpty
                            ? '未命名课程'
                            : preview[i].courseName.trim(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w500,
                          height: 1.25,
                          color: ink,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      preview[i].score.trim().isEmpty
                          ? '—'
                          : preview[i].score.trim(),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        height: 1.25,
                        // ignore: invalid_use_of_visible_for_testing_member
                        color: gradeScoreColor(
                          preview[i].score,
                          dark: dark,
                          colors: colors,
                        ),
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ],
            ] else
              Text(
                '暂未同步成绩，点击进入查询',
                style: theme.textTheme.bodySmall?.copyWith(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w400,
                  color: muted,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _CampusExamEntry {
  const _CampusExamEntry({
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

({List<_CampusExamEntry> upcoming, List<_CampusExamEntry> ended})
_partitionCampusExams(List<ExamRecord> source, DateTime now) {
  final upcoming = <_CampusExamEntry>[];
  final ended = <_CampusExamEntry>[];
  for (var i = 0; i < source.length; i++) {
    final record = source[i];
    final start = examStart(record.time);
    final end = examEnd(record.time);
    final ongoing = start != null && isExamOngoing(start, end, now);
    final entry = _CampusExamEntry(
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

  return (upcoming: upcoming, ended: ended);
}

class _ExamsOverviewBlock extends StatelessWidget {
  const _ExamsOverviewBlock({
    required this.state,
    required this.now,
    required this.onTap,
  });

  final AppState state;
  final DateTime now;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final warm = isWarmToday(context);
    final ink = warm ? WarmPaper.ink : colors.onSurface;
    final muted = warm ? WarmPaper.inkMuted : colors.onSurfaceVariant;

    final partitioned = _partitionCampusExams(state.exams, now);
    final upcoming = partitioned.upcoming;
    final ended = partitioned.ended;

    Widget previewContent;
    if (upcoming.isNotEmpty) {
      final next = upcoming.first;
      final title = next.record.courseName.trim().isNotEmpty
          ? next.record.courseName.trim()
          : (next.record.name.trim().isNotEmpty
                ? next.record.name.trim()
                : '近期考试');
      final location = next.record.displayLocation;
      final rawTime = next.record.time.trim();
      final String timeLabel;
      final int? countdownDays;
      if (next.start != null) {
        final start = next.start!;
        timeLabel =
            '${_campusTwoDigits(next.start!.month)}-${_campusTwoDigits(next.start!.day)} '
            '${_campusTwoDigits(next.start!.hour)}:${_campusTwoDigits(next.start!.minute)}';
        countdownDays = examDays(start, now);
      } else {
        timeLabel = rawTime.isNotEmpty ? rawTime : '时间待公布';
        countdownDays = null;
      }
      previewContent = _CampusExamPreview(
        title: title,
        timeLabel: timeLabel,
        roomLabel: location.isEmpty ? null : location,
        countdownDays: countdownDays,
        ongoing: next.ongoing,
      );
    } else if (ended.isNotEmpty) {
      previewContent = Text(
        '本学期共 ${ended.length} 场考试，已全部结束',
        style: theme.textTheme.bodySmall?.copyWith(
          fontSize: 12.5,
          fontWeight: FontWeight.w400,
          color: muted,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      );
    } else {
      previewContent = Text(
        '暂无考试安排，点击进入刷新',
        style: theme.textTheme.bodySmall?.copyWith(
          fontSize: 12.5,
          fontWeight: FontWeight.w400,
          color: muted,
        ),
      );
    }

    return _CampusPressableBlock(
      key: const ValueKey('open-exams'),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                WarmIconBadge(
                  icon: CupertinoIcons.doc_text,
                  background: warm
                      ? WarmPaper.examBackground
                      : (dark
                            ? const Color(0xFF3A2418)
                            : colors.primaryContainer),
                  foreground: warm
                      ? WarmPaper.exam
                      : (dark
                            ? const Color(0xFFFDBA74)
                            : colors.onPrimaryContainer),
                ),
                const SizedBox(width: 12),
                Text(
                  '考试安排',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w600,
                    height: 1.25,
                    color: ink,
                  ),
                ),
                const SizedBox(width: 10),
                const Spacer(),
                const WarmChevron(),
              ],
            ),
            const SizedBox(height: 12),
            previewContent,
          ],
        ),
      ),
    );
  }
}

/// Tomorrow-page exam grammar reused inside Campus: title + compact icon meta
/// on the left, with a tabular right-aligned countdown and no tinted container.
class _CampusExamPreview extends StatelessWidget {
  const _CampusExamPreview({
    required this.title,
    required this.timeLabel,
    required this.roomLabel,
    required this.countdownDays,
    this.ongoing = false,
  });

  final String title;
  final String timeLabel;
  final String? roomLabel;
  final int? countdownDays;
  final bool ongoing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final warm = isWarmToday(context);
    final ink = warm ? WarmPaper.ink : colors.onSurface;
    final muted = warm ? WarmPaper.inkMuted : colors.onSurfaceVariant;
    final days = countdownDays;
    final urgent = ongoing || (days != null && days <= 3);
    final countdownColor = urgent
        ? (dark ? const Color(0xFFFDBA74) : WarmPaper.exam)
        : ink;
    final unitColor = urgent ? countdownColor : muted;

    final Widget countdown;
    if (ongoing) {
      countdown = Text(
        '进行中',
        maxLines: 1,
        softWrap: false,
        style: theme.textTheme.titleMedium?.copyWith(
          fontSize: 15,
          fontWeight: FontWeight.w700,
          height: 1.15,
          color: countdownColor,
        ),
      );
    } else if (days == null) {
      countdown = Text(
        '待公布',
        maxLines: 1,
        softWrap: false,
        style: theme.textTheme.labelMedium?.copyWith(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          height: 1.2,
          color: muted,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      );
    } else if (days <= 1) {
      countdown = Text(
        days == 0 ? '今天' : '明天',
        maxLines: 1,
        softWrap: false,
        style: theme.textTheme.titleMedium?.copyWith(
          fontSize: 16,
          fontWeight: FontWeight.w700,
          height: 1.15,
          color: countdownColor,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      );
    } else {
      countdown = Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: '$days',
              style: theme.textTheme.titleLarge?.copyWith(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                height: 1.0,
                color: countdownColor,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            TextSpan(
              text: ' 天后',
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
                height: 1.0,
                color: unitColor,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        maxLines: 1,
        softWrap: false,
      );
    }

    final metaStyle = theme.textTheme.bodySmall?.copyWith(
      fontSize: 12,
      fontWeight: FontWeight.w400,
      height: 1.25,
      color: muted,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final room = roomLabel;
    final meta = LayoutBuilder(
      builder: (context, constraints) {
        final painter = TextPainter(
          text: TextSpan(text: timeLabel, style: metaStyle),
          maxLines: 1,
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          locale: Localizations.localeOf(context),
        )..layout();
        final naturalTimeWidth = painter.width.ceilToDouble();
        painter.dispose();
        final fixedWidth = 15.0 + (room == null ? 0.0 : 25.0);
        final available = (constraints.maxWidth - fixedWidth)
            .clamp(0.0, double.infinity)
            .toDouble();
        final roomReserve = room == null
            ? 0.0
            : (available * 0.32).clamp(0.0, 64.0).toDouble();
        final maxTimeWidth = (available - roomReserve)
            .clamp(0.0, double.infinity)
            .toDouble();
        final timeWidth = naturalTimeWidth < maxTimeWidth
            ? naturalTimeWidth
            : maxTimeWidth;
        return Row(
          children: [
            Icon(CupertinoIcons.clock, size: 12, color: muted),
            const SizedBox(width: 3),
            SizedBox(
              width: timeWidth,
              child: Text(
                timeLabel,
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.ellipsis,
                style: metaStyle,
              ),
            ),
            if (room != null) ...[
              const SizedBox(width: 10),
              Icon(CupertinoIcons.location, size: 12, color: muted),
              const SizedBox(width: 3),
              Expanded(
                child: Text(
                  room,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: metaStyle,
                ),
              ),
            ],
          ],
        );
      },
    );

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w600,
                  height: 1.25,
                  color: ink,
                ),
              ),
              const SizedBox(height: 4),
              meta,
            ],
          ),
        ),
        const SizedBox(width: 8),
        countdown,
      ],
    );
  }
}

class _SemesterProgressCard extends StatelessWidget {
  const _SemesterProgressCard({required this.state, this.onTap});

  final AppState state;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final schedule = state.schedule;
    final termLabel =
        state.scheduleMeta?.termLabel ?? state.defaultSemester.label;
    final week = state.currentWeek;
    final inTerm = state.inTerm(week);
    final totalWeeks = schedule?.maxWeek ?? 0;
    final hasSchedule = schedule != null && totalWeeks > 0;
    final finished = hasSchedule && week > totalWeeks;

    return SemesterFluidCard(
      key: const ValueKey('campus-semester-progress'),
      termLabel: termLabel,
      currentWeek: week,
      totalWeeks: totalWeeks,
      inTerm: inTerm,
      finished: finished,
      palette: state.palette,
      reducedEffects: state.reduceGlass,
      onTap: onTap,
    );
  }
}

class _CampusCompactActionRow extends StatelessWidget {
  const _CampusCompactActionRow({
    required this.rowKey,
    required this.icon,
    required this.warmForeground,
    required this.darkForeground,
    required this.title,
    required this.onTap,
    this.external = false,
  });

  final Key rowKey;
  final IconData icon;
  final Color warmForeground;
  final Color darkForeground;
  final String title;
  final VoidCallback onTap;
  final bool external;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final warm = isWarmToday(context);
    final ink = warm ? WarmPaper.ink : colors.onSurface;
    final arrowColor = dark
        ? colors.onSurfaceVariant.withValues(alpha: 0.35)
        : (warm
              ? WarmPaper.inkMuted.withValues(alpha: 0.38)
              : colors.onSurfaceVariant.withValues(alpha: 0.38));

    return WarmGroupRow(
      key: rowKey,
      minHeight: 54,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      leading: WarmIconBadge(
        icon: icon,
        background: Colors.transparent,
        foreground: warm
            ? warmForeground
            : (dark ? darkForeground : colors.onPrimaryContainer),
      ),
      title: Text(
        title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.titleMedium?.copyWith(
          fontSize: 15.5,
          fontWeight: FontWeight.w600,
          height: 1.25,
          color: ink,
        ),
      ),
      trailing: external
          ? Icon(CupertinoIcons.arrow_up_right, size: 15, color: arrowColor)
          : const WarmChevron(),
      onTap: onTap,
    );
  }
}

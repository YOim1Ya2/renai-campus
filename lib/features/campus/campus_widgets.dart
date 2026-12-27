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

class _CampusRecessBox extends StatelessWidget {
  const _CampusRecessBox({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: dark ? const Color(0xFF161615) : const Color(0xFFF2EFE8),
        shape: RoundedSuperellipseBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: child,
      ),
    );
  }
}

class _GradesOverviewBlock extends StatelessWidget {
  const _GradesOverviewBlock({
    required this.state,
    required this.onTap,
  });

  final AppState state;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final warm = isWarmToday(context);
    final ink = warm ? WarmPaper.ink : colors.onSurface;
    final secondary = warm ? WarmPaper.inkSecondary : colors.onSurfaceVariant;
    final muted = warm ? WarmPaper.inkMuted : colors.onSurfaceVariant;
    final grades = state.grades;
    final hasGrades = grades.isNotEmpty;
    final termLabel = state.gradeMeta?.termLabel ?? state.defaultSemester.label;
    final dividerColor = dark
        ? Colors.white.withValues(alpha: 0.08)
        : WarmPaper.border.withValues(alpha: 0.55);

    // ignore: invalid_use_of_visible_for_testing_member
    final stats = hasGrades ? GradeSummaryStats.fromGrades(grades) : null;
    // GradeRecord 不含发布时间字段，按教务接口返回原序取前 2 条展示。
    final preview = grades.take(2).toList(growable: false);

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
                  icon: Icons.assessment_outlined,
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
                Expanded(
                  child: hasGrades
                      ? Text(
                          termLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.right,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontSize: 12,
                            fontWeight: FontWeight.w400,
                            color: muted,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        )
                      : const SizedBox.shrink(),
                ),
                const SizedBox(width: 6),
                const WarmChevron(),
              ],
            ),
            const SizedBox(height: 12),
            _CampusRecessBox(
              child: hasGrades
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '已出 ${stats!.count} 门 · ${stats.creditText} 学分 · 均绩 ${stats.gpaText}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            height: 1.25,
                            color: secondary,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        Container(
                          height: 0.5,
                          margin: const EdgeInsets.symmetric(vertical: 8),
                          color: dividerColor,
                        ),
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
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    )
                  : Text(
                      '暂未同步成绩，点击进入查询',
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w400,
                        color: muted,
                      ),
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
    required this.originalIndex,
  });

  final ExamRecord record;
  final DateTime? start;
  final int originalIndex;
}

({List<_CampusExamEntry> upcoming, List<_CampusExamEntry> ended})
_partitionCampusExams(List<ExamRecord> source, DateTime now) {
  final upcoming = <_CampusExamEntry>[];
  final ended = <_CampusExamEntry>[];
  for (var i = 0; i < source.length; i++) {
    final record = source[i];
    final start = examStart(record.time);
    final entry = _CampusExamEntry(
      record: record,
      start: start,
      originalIndex: i,
    );
    if (start != null && !start.isAfter(now)) {
      ended.add(entry);
    } else {
      upcoming.add(entry);
    }
  }

  upcoming.sort((a, b) {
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
    final secondary = warm ? WarmPaper.inkSecondary : colors.onSurfaceVariant;
    final muted = warm ? WarmPaper.inkMuted : colors.onSurfaceVariant;
    final amber = dark ? const Color(0xFFF59E0B) : WarmPaper.exam;

    final partitioned = _partitionCampusExams(state.exams, now);
    final upcoming = partitioned.upcoming;
    final ended = partitioned.ended;

    String? countLabel;
    if (upcoming.isNotEmpty && ended.isNotEmpty) {
      countLabel = '待考 ${upcoming.length} · 已结束 ${ended.length}';
    } else if (upcoming.isNotEmpty) {
      countLabel = '待考 ${upcoming.length} 场';
    } else if (ended.isNotEmpty) {
      countLabel = '已结束 ${ended.length} 场';
    }

    Widget recessContent;
    if (upcoming.isNotEmpty) {
      final next = upcoming.first;
      final title = next.record.courseName.trim().isNotEmpty
          ? next.record.courseName.trim()
          : (next.record.name.trim().isNotEmpty
                ? next.record.name.trim()
                : '近期考试');
      final String badgeLabel;
      final String metaText;
      final room = next.record.room.trim();
      if (next.start != null) {
        final days = examDays(next.start!, now);
        badgeLabel = switch (days) {
          0 => '今天',
          1 => '明天',
          final int d => '$d 天后',
        };
        final dateTime =
            '${_campusTwoDigits(next.start!.month)}-${_campusTwoDigits(next.start!.day)} '
            '${_campusTwoDigits(next.start!.hour)}:${_campusTwoDigits(next.start!.minute)}';
        metaText = [dateTime, if (room.isNotEmpty) room].join(' · ');
      } else {
        badgeLabel = '待公布';
        final rawTime = next.record.time.trim();
        metaText = [
          if (rawTime.isNotEmpty) rawTime,
          if (room.isNotEmpty) room,
          if (rawTime.isEmpty && room.isEmpty) '时间待公布',
        ].join(' · ');
      }

      recessContent = IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              width: 3,
              decoration: BoxDecoration(
                color: amber,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            height: 1.25,
                            color: ink,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: amber.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7.5,
                            vertical: 2,
                          ),
                          child: Text(
                            badgeLabel,
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              height: 1.15,
                              color: amber,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (metaText.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      metaText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 12,
                        fontWeight: FontWeight.w400,
                        height: 1.25,
                        color: secondary,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      );
    } else if (ended.isNotEmpty) {
      recessContent = Text(
        '本学期共 ${ended.length} 场考试，已全部结束',
        style: theme.textTheme.bodySmall?.copyWith(
          fontSize: 12.5,
          fontWeight: FontWeight.w400,
          color: muted,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      );
    } else {
      recessContent = Text(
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
                  icon: Icons.event_note_outlined,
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
                Expanded(
                  child: countLabel != null
                      ? Text(
                          countLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.right,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontSize: 12,
                            fontWeight: FontWeight.w400,
                            color: muted,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        )
                      : const SizedBox.shrink(),
                ),
                const SizedBox(width: 6),
                const WarmChevron(),
              ],
            ),
            const SizedBox(height: 12),
            _CampusRecessBox(child: recessContent),
          ],
        ),
      ),
    );
  }
}

class _SemesterProgressCard extends StatelessWidget {
  const _SemesterProgressCard({
    required this.state,
    this.onTap,
  });

  final AppState state;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final warm = isWarmToday(context);
    final isDarkNeutral =
        dark && HSLColor.fromColor(colors.primary).saturation < 0.15;
    final ink = warm ? WarmPaper.ink : colors.onSurface;
    final secondary = warm ? WarmPaper.inkSecondary : colors.onSurfaceVariant;
    final muted = warm ? WarmPaper.inkMuted : colors.onSurfaceVariant;

    final schedule = state.schedule;
    final termLabel =
        state.scheduleMeta?.termLabel ?? state.defaultSemester.label;
    final week = state.currentWeek;
    final inTerm = state.inTerm(week);
    final totalWeeks = schedule?.maxWeek ?? 0;
    final hasSchedule = schedule != null && totalWeeks > 0;
    final weekLessonCount = (inTerm && hasSchedule)
        ? schedule.coursesFor(week: week).length
        : 0;

    final bool finished = hasSchedule && week > totalWeeks;
    final double ratio;
    if (!hasSchedule) {
      ratio = 0.0;
    } else if (inTerm) {
      ratio = (week / totalWeeks).clamp(0.0, 1.0);
    } else if (finished) {
      ratio = 1.0;
    } else {
      ratio = 0.0;
    }

    final String statusLabel;
    final String footerText;
    if (!hasSchedule) {
      statusLabel = '待同步课表';
      footerText = '同步课表后显示本学期周次进度';
    } else if (inTerm) {
      statusLabel = '第 $week / $totalWeeks 周';
      footerText = '本周共 $weekLessonCount 节课 · 学期进度 ${(ratio * 100).round()}%';
    } else if (finished) {
      statusLabel = '当前非教学周';
      footerText = '本学期教学周已结束';
    } else {
      statusLabel = '当前非教学周';
      footerText = '本学期尚未开课';
    }

    final trackColor = dark
        ? const Color(0xFF161615)
        : const Color(0xFFEAE6DC);
    final Color fillColor;
    if (finished) {
      fillColor = dark ? const Color(0xFF4A4A46) : const Color(0xFFB5B0A6);
    } else if (dark) {
      fillColor = isDarkNeutral ? const Color(0xFF4ADE80) : colors.primary;
    } else {
      fillColor = warm ? WarmPaper.lesson : colors.primary;
    }

    final card = WarmGroupedCard(
      key: const ValueKey('campus-semester-progress'),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 15, 16, 15),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    termLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                      height: 1.25,
                      color: ink,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  statusLabel,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: inTerm ? secondary : muted,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                if (onTap != null) ...[
                  const SizedBox(width: 4),
                  const WarmChevron(),
                ],
              ],
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: Container(
                height: 7,
                color: trackColor,
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: ratio,
                  heightFactor: 1,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: fillColor,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              footerText,
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 12.5,
                fontWeight: FontWeight.w400,
                height: 1.25,
                color: muted,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );

    if (onTap == null) return card;
    return PaperPressable(
      weight: PressWeight.medium,
      borderRadius: BorderRadius.circular(22),
      onTap: onTap,
      child: card,
    );
  }
}

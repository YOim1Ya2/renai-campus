part of 'today_screen.dart';

class _TodayCourseEntry {
  const _TodayCourseEntry({
    required this.course,
    required this.timeRange,
    required this.sortKey,
    required this.ongoing,
  });

  final Course course;
  final String timeRange;
  final String sortKey;
  final bool ongoing;
}

List<_TodayCourseEntry> _todayCourseEntries(AppState state, DateTime now) {
  final lessons = state.lessonsOn(now);
  if (lessons == null || lessons.isEmpty) return const [];
  final clock = '${_twoDigits(now.hour)}:${_twoDigits(now.minute)}';
  final entries = <_TodayCourseEntry>[];
  for (final course in lessons) {
    final timeRange = state.timeRangeFor(course);
    final range = timeRange.split('-');
    final valid = range.length == 2 && range.first.compareTo(range.last) < 0;
    if (valid && range.last.compareTo(clock) <= 0) continue;
    final ongoing =
        valid &&
        range.first.compareTo(clock) <= 0 &&
        range.last.compareTo(clock) > 0;
    entries.add(
      _TodayCourseEntry(
        course: course,
        timeRange: timeRange,
        sortKey: valid ? range.first : '99:99',
        ongoing: ongoing,
      ),
    );
  }
  entries.sort((a, b) {
    final byTime = a.sortKey.compareTo(b.sortKey);
    if (byTime != 0) return byTime;
    final bySection = a.course.startSection.compareTo(b.course.startSection);
    if (bySection != 0) return bySection;
    return a.course.name.compareTo(b.course.name);
  });
  return entries;
}

class _TodayCoursesCard extends StatelessWidget {
  const _TodayCoursesCard({
    required this.entries,
    required this.onOpenTimetable,
  });

  final List<_TodayCourseEntry> entries;
  final VoidCallback onOpenTimetable;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final warm = isWarmToday(context);
    final ink = warm ? WarmPaper.ink : colors.onSurface;
    final secondary = warm ? WarmPaper.inkSecondary : colors.onSurfaceVariant;
    final muted = warm ? WarmPaper.inkMuted : colors.onSurfaceVariant;
    final ongoingDotColor = dark ? const Color(0xFF4ADE80) : WarmPaper.lesson;

    return WarmGroupedCard(
      key: const ValueKey('today-courses-card'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 11, 14, 4),
            child: Text(
              '今日课程',
              style: theme.textTheme.labelMedium?.copyWith(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: muted,
              ),
            ),
          ),
          for (var i = 0; i < entries.length; i++) ...[
            if (i > 0) const WarmCardDivider(indent: 14, endIndent: 14),
            _buildRow(
              theme: theme,
              entry: entries[i],
              ink: ink,
              secondary: secondary,
              muted: muted,
              ongoingDotColor: ongoingDotColor,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildRow({
    required ThemeData theme,
    required _TodayCourseEntry entry,
    required Color ink,
    required Color secondary,
    required Color muted,
    required Color ongoingDotColor,
  }) {
    final course = entry.course;
    final room = course.room.trim();
    final meta = [
      if (entry.timeRange.isNotEmpty) entry.timeRange,
      if (room.isNotEmpty) room,
    ].join(' · ');

    return WarmGroupRow(
      minHeight: 48,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      onTap: onOpenTimetable,
      title: Row(
        children: [
          if (entry.ongoing) ...[
            Container(
              key: const ValueKey('today-course-ongoing-dot'),
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                color: ongoingDotColor,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 6),
          ],
          Expanded(
            child: Text(
              course.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall?.copyWith(
                fontSize: 14.5,
                fontWeight: FontWeight.w600,
                height: 1.25,
                color: ink,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            course.periodLabel,
            style: theme.textTheme.bodySmall?.copyWith(
              fontSize: 11.5,
              fontWeight: FontWeight.w500,
              color: muted,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
      subtitle: meta.isEmpty
          ? null
          : Text(
              meta,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                height: 1.25,
                color: secondary,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
      trailing: const WarmChevron(),
    );
  }
}

String _twoDigits(int value) => value.toString().padLeft(2, '0');

String _nextLessonHint(AppState state, DateTime now) {
  const shortDays = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];
  for (var offset = 1; offset <= 14; offset++) {
    final day = DateTime(now.year, now.month, now.day + offset);
    final lessons = state.lessonsOn(day);
    if (lessons == null || lessons.isEmpty) continue;
    String? earliestStart;
    for (final course in lessons) {
      final range = state.timeRangeFor(course).split('-');
      if (range.length != 2 || range.first.compareTo(range.last) >= 0) {
        continue;
      }
      if (earliestStart == null || range.first.compareTo(earliestStart) < 0) {
        earliestStart = range.first;
      }
    }
    if (earliestStart != null) {
      return '下节：${shortDays[day.weekday - 1]} $earliestStart';
    }
  }
  return '全天自由安排';
}

Widget _lessonCard(
  AppState state,
  DateTime now,
  ValueChanged<TodayDestination> open,
) {
  final lessons = state.lessonsOn(now);
  void onTap() => open(TodayDestination.timetable);
  if (lessons == null || lessons.isEmpty) {
    final empty = lessons != null && lessons.isEmpty;
    return _SummaryCard(
      heading: const _LessonBadge('下一节课'),
      title: lessons == null ? '课表尚未同步' : '今天没有课程',
      time: empty ? _nextLessonHint(state, now) : null,
      timeLines: 1,
      timeSubtle: empty,
      onTap: onTap,
    );
  }

  final clock = '${_twoDigits(now.hour)}:${_twoDigits(now.minute)}';
  Course? next;
  String? start;
  bool unknown = false;
  for (final course in lessons) {
    final range = state.timeRangeFor(course).split('-');
    if (range.length != 2 || range.first.compareTo(range.last) >= 0) {
      unknown = true;
      continue;
    }
    if (range.last.compareTo(clock) <= 0) continue;
    if (start == null || range.first.compareTo(start) < 0) {
      next = course;
      start = range.first;
    }
  }
  final ongoing = start != null && start.compareTo(clock) <= 0;
  return _SummaryCard(
    heading: _LessonBadge(
      next == null ? '下一节课' : (ongoing ? '进行中' : '下一节课'),
      active: next != null,
    ),
    title: next?.name ?? (unknown ? '作息时间待确认' : '今日课程已结束'),
    time: next == null ? null : state.timeRangeFor(next),
    room: next?.room,
    onTap: onTap,
  );
}

Widget _examCard(AppState state, DateTime now, VoidCallback onTap) {
  ExamRecord? upcoming;
  DateTime? start;
  ExamRecord? pending;
  for (final exam in state.exams) {
    final time = examStart(exam.time);
    if (time == null) {
      pending ??= exam;
    } else if (time.isAfter(now) && (start == null || time.isBefore(start))) {
      start = time;
      upcoming = exam;
    }
  }
  final count = state.exams.length;
  String title(ExamRecord exam) => exam.courseName.trim().isNotEmpty
      ? exam.courseName.trim()
      : '共 $count 门考试';
  if (upcoming == null || start == null) {
    if (pending == null) {
      return _SummaryCard(
        heading: const _ExamBadge(),
        title: count == 0 ? '暂无考试安排' : '近期无待考',
        time: count == 0 ? null : '已结束 $count 门',
        onTap: onTap,
      );
    }
    final raw = pending.time.trim();
    final room = pending.room.trim();
    return _SummaryCard(
      heading: const _ExamBadge(),
      title: title(pending),
      time: raw.isNotEmpty ? raw : (room.isEmpty ? '时间待公布 · 共 $count 门' : null),
      room: room,
      onTap: onTap,
    );
  }

  final days = examDays(start, now);
  final clock = '${_twoDigits(start.hour)}:${_twoDigits(start.minute)}';
  return _SummaryCard(
    heading: _ExamBadge(days),
    title: title(upcoming),
    time: '${_twoDigits(start.month)}-${_twoDigits(start.day)} $clock',
    timeLines: 1,
    room: upcoming.room,
    onTap: onTap,
  );
}

class _LessonBadge extends StatelessWidget {
  const _LessonBadge(this.label, {this.active = false});
  final String label;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final warm = isWarmToday(context);
    if (active) {
      return _Badge(
        label,
        dark ? const Color(0xFF86EFAC) : WarmPaper.lesson,
        dark ? const Color(0xFF1A3324) : WarmPaper.lessonBackground,
      );
    }
    return _Badge(
      label,
      warm ? WarmPaper.inkSecondary : colors.onSurfaceVariant,
      warm ? WarmPaper.groove : colors.surfaceContainerHighest,
    );
  }
}

class _ExamBadge extends StatelessWidget {
  const _ExamBadge([this.days]);
  final int? days;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final warm = isWarmToday(context);
    final label = switch (days) {
      0 => '今天',
      1 => '明天',
      final int d => '$d 天后',
      null => '近期考试',
    };
    if (days == null) {
      return _Badge(
        label,
        warm ? WarmPaper.inkSecondary : colors.onSurfaceVariant,
        warm ? WarmPaper.groove : colors.surfaceContainerHighest,
      );
    }
    final urgent = days! <= 7;
    if (urgent) {
      return _Badge(
        label,
        dark ? const Color(0xFFFDBA74) : WarmPaper.exam,
        dark ? const Color(0xFF3A2418) : WarmPaper.examBackground,
      );
    }
    return _Badge(
      label,
      dark ? const Color(0xFFE5C494) : const Color(0xFF8C5E2A),
      dark ? const Color(0xFF332A1E) : const Color(0xFFF5EFE4),
    );
  }
}

class _CardPair extends StatelessWidget {
  const _CardPair({
    required this.left,
    required this.right,
    this.allowStack = true,
  });
  final bool allowStack;
  final Widget left;
  final Widget right;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final scaled = MediaQuery.textScalerOf(context).scale(14);
      if (allowStack && bounds.maxWidth < 12 + 2 * (48 + 6 * scaled)) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [left, const SizedBox(height: 12), right],
        );
      }
      return IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: left),
            const SizedBox(width: 12),
            Expanded(child: right),
          ],
        ),
      );
    },
  );
}

class _Badge extends StatelessWidget {
  const _Badge(this.label, this.foreground, this.background);
  final String label;
  final Color foreground;
  final Color background;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(999),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
          color: foreground,
          fontSize: 11,
          fontWeight: FontWeight.w700,
          height: 1.15,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    ),
  );
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.heading,
    required this.title,
    this.time,
    this.timeLines = 2,
    this.timeSubtle = false,
    this.room,
    required this.onTap,
  });

  final Widget heading;
  final String title;
  final int timeLines;
  final String? time;
  final bool timeSubtle;
  final String? room;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final warm = isWarmToday(context);
    final titleColor = warm ? WarmPaper.ink : theme.colorScheme.onSurface;
    final timeColor = warm
        ? WarmPaper.inkSecondary
        : theme.colorScheme.onSurfaceVariant;
    final muted = warm
        ? WarmPaper.inkMuted
        : theme.colorScheme.onSurfaceVariant;
    final hasRoom = room != null && room!.trim().isNotEmpty;
    final hasMeta = time != null || hasRoom;

    Widget detail(
      IconData icon,
      String value, {
      required TextStyle style,
      int lines = 2,
    }) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: Icon(icon, size: 14, color: muted),
        ),
        const SizedBox(width: 5),
        Expanded(
          child: Text(
            value,
            maxLines: lines,
            overflow: TextOverflow.ellipsis,
            style: style,
          ),
        ),
      ],
    );

    return TodayCard(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 24),
                  child: Row(
                    children: [
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: heading,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 18,
                        color: muted,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: titleColor,
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                    height: 1.25,
                  ),
                ),
              ],
            ),
            if (hasMeta)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (time != null)
                      detail(
                        Icons.schedule_outlined,
                        time!,
                        lines: timeLines,
                        style: theme.textTheme.bodySmall!.copyWith(
                          color: timeColor,
                          fontSize: 12.5,
                          fontWeight: timeSubtle
                              ? FontWeight.w500
                              : FontWeight.w600,
                          height: 1.25,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    if (time != null && hasRoom) const SizedBox(height: 4),
                    if (hasRoom)
                      detail(
                        Icons.location_on_outlined,
                        room!,
                        style: theme.textTheme.bodySmall!.copyWith(
                          color: muted,
                          fontSize: 11.5,
                          height: 1.25,
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _CampusGrid extends StatelessWidget {
  const _CampusGrid({
    required this.onOpen,
    required this.water,
    this.onOpenExpress,
  });
  final WaterCodeTrigger water;
  final ValueChanged<TodayDestination> onOpen;
  final ExpressOpenCallback? onOpenExpress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final warm = isWarmToday(context);
    final style = theme.textTheme.bodyMedium!.copyWith(
      color: warm ? WarmPaper.ink : colors.onSurface,
      fontSize: 15,
      fontWeight: FontWeight.w600,
    );
    return LayoutBuilder(
      builder: (context, bounds) {
        final width = (bounds.maxWidth - 12) / 2;
        Widget tileContent(
          String title,
          IconData icon,
          int background,
          int foreground,
          int darkBackground,
          int darkForeground, {
          GlobalKey? iconKey,
          GlobalKey? titleKey,
        }) {
          final painter = TextPainter(
            text: TextSpan(text: title, style: style),
            textDirection: Directionality.of(context),
            textScaler: MediaQuery.textScalerOf(context),
            locale: Localizations.localeOf(context),
          )..layout();
          final textWidth = painter.width.ceilToDouble();
          final available = width - 24 - textWidth;
          painter.dispose();
          final compact = available < 38 + 11;
          final iconColor = warm
              ? Color(foreground)
              : (dark ? Color(darkForeground) : colors.onPrimaryContainer);
          final badge = SizedBox.square(
            key: iconKey,
            dimension: 38,
            child: DecoratedBox(
              decoration: ShapeDecoration(
                color: warm
                    ? Color(background)
                    : (dark ? Color(darkBackground) : colors.primaryContainer),
                // Strictly concentric with outer 22pt squircle at 12px padding (22 - 12 = 10).
                shape: RoundedSuperellipseBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: Icon(
                icon,
                size: 19,
                color: iconColor,
              ),
            ),
          );
          final label = Text(title, key: titleKey, style: style);
          final stack =
              width <
              16 + 38 + 6 + 2 * MediaQuery.textScalerOf(context).scale(15);
          return Padding(
            padding: EdgeInsets.symmetric(
              vertical: 12,
              horizontal: compact ? 8 : 12,
            ),
            child: stack
                ? Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [badge, const SizedBox(height: 6), label],
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      badge,
                      SizedBox(width: compact ? 6 : 11),
                      Expanded(
                        child: available >= 16 + 6
                            ? Align(
                                alignment: Alignment.centerLeft,
                                child: label,
                              )
                            : Align(
                                alignment: Alignment.centerLeft,
                                widthFactor: 1,
                                heightFactor: 1,
                                child: SizedBox(
                                  width: textWidth / 2 + 1,
                                  child: label,
                                ),
                              ),
                      ),
                    ],
                  ),
          );
        }

        Widget tile(
          Key key,
          String title,
          IconData icon,
          int background,
          int foreground,
          int darkBackground,
          int darkForeground,
          VoidCallback onTap, {
          bool haptic = true,
        }) {
          return TodayCard(
            compact: true,
            tapKey: key,
            haptic: haptic,
            onTap: onTap,
            child: tileContent(
              title,
              icon,
              background,
              foreground,
              darkBackground,
              darkForeground,
            ),
          );
        }

        final waterContent = tileContent(
          '用水码',
          Icons.water_drop_outlined,
          0xFFF4E9E1,
          0xFF9E5535,
          0xFF33231D,
          0xFFE9A587,
          iconKey: water.iconKey,
          titleKey: water.titleKey,
        );
        final waterSurfaceColor = warm
            ? const Color(0xFFFAF8F3)
            : colors.surfaceContainerLowest;
        final waterBorderSide = warm
            ? const BorderSide(color: Color(0x12181816), width: 0.8)
            : (dark
                  ? const BorderSide(color: Color(0x1AFFFFFF), width: 0.8)
                  : BorderSide.none);
        final waterShadow = warm
            ? const BoxShadow(
                color: Color(0x08181816),
                blurRadius: 8,
                offset: Offset(0, 2),
              )
            : (dark
                  ? const BoxShadow(
                      color: Colors.transparent,
                      blurRadius: 0,
                      offset: Offset.zero,
                    )
                  : BoxShadow(
                      color: colors.shadow.withValues(alpha: 0.08),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ));
        final waterTile = Opacity(
          opacity: water.isMorphing ? 0.0 : 1.0,
          child: KeyedSubtree(
            key: water.sourceKey,
            child: TodayCard(
              compact: true,
              tapKey: const ValueKey('today-water-code'),
              onTap: () => water.launch(
                sourceTitleFontSize: 15.0,
                sourceRadius: 22.0,
                sourceSurfaceColor: waterSurfaceColor,
                sourceBorderSide: waterBorderSide,
                sourceShadow: waterShadow,
              ),
              child: waterContent,
            ),
          ),
        );

        final expressTile = ExpressAction(
          onOpen: onOpenExpress ?? (_) async => onOpen(TodayDestination.express),
          builder: (express) => Opacity(
            opacity: express.isMorphing ? 0.0 : 1.0,
            child: KeyedSubtree(
              key: express.sourceKey,
              child: TodayCard(
                compact: true,
                tapKey: const ValueKey('today-express'),
                haptic: false,
                onTap: () => express.launch(
                  sourceTitleFontSize: 15.0,
                  sourceRadius: 22.0,
                  sourceSurfaceColor: waterSurfaceColor,
                  sourceBorderSide: waterBorderSide,
                  sourceShadow: waterShadow,
                ),
                child: tileContent(
                  '快递取件',
                  Icons.inventory_2_outlined,
                  0xFFE9EEF3,
                  0xFF435B73,
                  0xFF1E2733,
                  0xFF95B8DE,
                  iconKey: express.iconKey,
                  titleKey: express.titleKey,
                ),
              ),
            ),
          ),
        );

        return Column(
          children: [
            _CardPair(
              allowStack: false,
              left: tile(
                const ValueKey('today-timetable'), '完整课表', Icons.calendar_today_outlined,
                0xFFE8F0EC, 0xFF2F5D50, 0xFF1E2E28, 0xFF86D0B2,
                () => onOpen(TodayDestination.timetable),
              ),
              right: tile(
                const ValueKey('today-grades'), '成绩查询', Icons.assessment_outlined,
                0xFFF2ECE1, 0xFF7A5C38, 0xFF30281F, 0xFFDFBA88,
                () => onOpen(TodayDestination.grades),
              ),
            ),
            const SizedBox(height: 12),
            _CardPair(
              allowStack: false,
              left: waterTile,
              right: expressTile,
            ),
          ],
        );
      },
    );
  }
}

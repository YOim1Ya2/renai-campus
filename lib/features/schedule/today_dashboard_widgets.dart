part of 'today_screen.dart';

String _twoDigits(int value) => value.toString().padLeft(2, '0');

String _shortPeriodLabel(Course course) {
  if (course.sections.isEmpty) {
    final cleaned = course.rawPeriod.replaceAll(RegExp(r'[\[\]节]'), '').trim();
    return cleaned.isEmpty ? '' : '$cleaned节';
  }
  final start = course.startSection;
  final end = course.endSection;
  return start == end ? '$start节' : '$start-$end节';
}

BorderSide _todayCardBorder(BuildContext context) {
  final colors = Theme.of(context).colorScheme;
  if (colors.brightness == Brightness.dark) {
    return const BorderSide(color: Color(0x1AFFFFFF), width: 0.8);
  }
  if (isWarmToday(context)) {
    return const BorderSide(color: WarmPaper.hairline, width: 0.5);
  }
  return BorderSide(
    color: colors.outlineVariant.withValues(alpha: 0.60),
    width: 0.5,
  );
}

int? _finishedTodayCount(AppState state, DateTime now) {
  final lessons = state.lessonsOn(now);
  if (lessons == null || lessons.isEmpty) return null;
  final items = _buildTodayTimelineItems(state, lessons, now);
  return items.every((item) => item.status == _LessonStatus.ended)
      ? lessons.length
      : null;
}

class _TodayFinishedStatus extends StatelessWidget {
  const _TodayFinishedStatus({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final warm = isWarmToday(context);
    final accent = dark
        ? const Color(0xFF4ADE80)
        : (warm ? WarmPaper.lesson : colors.primary);
    final textColor = warm ? WarmPaper.inkMuted : colors.onSurfaceVariant;
    return Row(
      key: const ValueKey('today-ended-line'),
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(CupertinoIcons.checkmark_circle_fill, size: 13, color: accent),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            '今日 $count 门课已结束',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
              height: 1.25,
              color: textColor,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
  }
}

class _GroupHeading extends StatelessWidget {
  const _GroupHeading({super.key, required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final warm = isWarmToday(context);
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(
        title,
        style: theme.textTheme.labelMedium?.copyWith(
          fontSize: 13,
          fontWeight: FontWeight.w500,
          height: 1.25,
          color: warm ? WarmPaper.inkMuted : colors.onSurfaceVariant,
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 1. Top Ace Dual Cards: Water Code & Express Pickup
// ---------------------------------------------------------------------------

class _TopActionRow extends StatelessWidget {
  const _TopActionRow({
    required this.water,
    required this.onOpen,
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
      height: 1.15,
    );
    final surfaceColor = colors.surfaceContainerLowest;
    final borderSide = _todayCardBorder(context);
    const sourceShadow = BoxShadow(
                  color: Colors.transparent,
                  blurRadius: 0,
                  offset: Offset.zero,
    );
    final waterTint = dark ? const Color(0xFFE9A587) : const Color(0xFF9E5535);
    final expressTint = dark
        ? const Color(0xFF95B8DE)
        : const Color(0xFF435B73);

    return LayoutBuilder(
      builder: (context, bounds) {
        final width = (bounds.maxWidth - 12) / 2;
        final textScaler = MediaQuery.textScalerOf(context);
        final textDirection = Directionality.of(context);
        final locale = Localizations.localeOf(context);

        Widget tileContent(
          String title,
          IconData icon,
          Color foreground, {
          GlobalKey? iconKey,
          GlobalKey? titleKey,
        }) {
          final painter = TextPainter(
            text: TextSpan(text: title, style: style),
            textDirection: textDirection,
            textScaler: textScaler,
            locale: locale,
          )..layout();
          final textWidth = painter.width.ceilToDouble();
          painter.dispose();
          final compact = width - 24 - textWidth < 22 + 11;
          final horizontalPadding = compact ? 8.0 : 12.0;
          final iconGap = compact ? 6.0 : 11.0;
          final available = width - horizontalPadding * 2 - textWidth;
          final stack = available < 22 + iconGap + 2;
          final iconBox = SizedBox.square(
            key: iconKey,
            dimension: 22,
            child: Icon(icon, size: 20, color: foreground),
          );
          final label = Text(
            title,
            key: titleKey,
            textAlign: stack ? TextAlign.center : TextAlign.left,
            maxLines: stack ? 2 : 1,
            overflow: stack ? TextOverflow.visible : TextOverflow.ellipsis,
            style: style,
          );
          return ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
            padding: EdgeInsets.symmetric(
                vertical: compact ? 6 : 8,
                horizontal: horizontalPadding,
            ),
            child: stack
                ? Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [iconBox, const SizedBox(height: 4), label],
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                        iconBox,
                        SizedBox(width: iconGap),
                      Expanded(
                          child: Align(
                                alignment: Alignment.centerLeft,
                                child: label,
                              ),
                      ),
                    ],
                  ),
            ),
          );
        }

        final waterTile = Opacity(
          opacity: water.isMorphing ? 0.0 : 1.0,
          child: KeyedSubtree(
            key: water.sourceKey,
            child: TodayCard(
              compact: true,
              radius: 24,
              tapKey: const ValueKey('today-water-code'),
              onTap: () => water.launch(
                sourceTitleFontSize: 15.0,
                sourceRadius: 24.0,
                sourceSurfaceColor: surfaceColor,
                sourceBorderSide: borderSide,
                sourceShadow: sourceShadow,
              ),
              child: tileContent(
                '用水码',
                CupertinoIcons.drop,
                waterTint,
                iconKey: water.iconKey,
                titleKey: water.titleKey,
              ),
            ),
          ),
        );

        final expressTile = ExpressAction(
          onOpen:
              onOpenExpress ?? (_) async => onOpen(TodayDestination.express),
          builder: (express) => Opacity(
            key: const ValueKey('today-express-opacity'),
            opacity: express.isMorphing ? 0.0 : 1.0,
            child: KeyedSubtree(
              key: express.sourceKey,
              child: TodayCard(
                compact: true,
                radius: 24,
                tapKey: const ValueKey('today-express'),
                haptic: false,
                onTap: () => express.launch(
                  sourceTitleFontSize: 15.0,
                  sourceRadius: 24.0,
                  sourceSurfaceColor: surfaceColor,
                  sourceBorderSide: borderSide,
                  sourceShadow: sourceShadow,
                ),
                child: tileContent(
                  '快递取件',
                  CupertinoIcons.cube_box,
                  expressTint,
                  iconKey: express.iconKey,
                  titleKey: express.titleKey,
                ),
              ),
            ),
          ),
        );

        return IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: waterTile),
              const SizedBox(width: 12),
              Expanded(child: expressTile),
            ],
          ),
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// 2. Conditional Full-Width Exam Banner
// ---------------------------------------------------------------------------

class _ExamBannerData {
  const _ExamBannerData({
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
}

_ExamBannerData? _resolveExamBanner(AppState state, DateTime now) {
  ExamRecord? upcoming;
  DateTime? nearestStart;
  bool upcomingOngoing = false;
  ExamRecord? pending;

  for (final exam in state.exams) {
    final start = examStart(exam.time);
    if (start == null) {
      pending ??= exam;
      continue;
    }
    final end = examEnd(exam.time);
    if (isExamEnded(start, end, now)) continue;
    final ongoing = isExamOngoing(start, end, now);
    final better = upcoming == null ||
        (ongoing && !upcomingOngoing) ||
        (ongoing == upcomingOngoing &&
            nearestStart != null &&
            start.isBefore(nearestStart));
    if (better) {
      nearestStart = start;
      upcoming = exam;
      upcomingOngoing = ongoing;
    }
  }

  if (upcoming == null && pending == null) return null;

  final totalExams = state.exams.length;
  String titleFor(ExamRecord exam) => exam.courseName.trim().isNotEmpty
      ? exam.courseName.trim()
      : '共 $totalExams 门考试';

  if (upcoming != null && nearestStart != null) {
    final days = examDays(nearestStart, now);
    final dateTime =
        '${_twoDigits(nearestStart.month)}-${_twoDigits(nearestStart.day)} '
        '${_twoDigits(nearestStart.hour)}:${_twoDigits(nearestStart.minute)}';
    final location = upcoming.displayLocation;
    return _ExamBannerData(
      title: titleFor(upcoming),
      timeLabel: dateTime,
      roomLabel: location.isEmpty ? null : location,
      countdownDays: days,
      ongoing: upcomingOngoing,
    );
  }

  final record = pending!;
  final rawTime = record.time.trim();
  final location = record.displayLocation;
  return _ExamBannerData(
    title: titleFor(record),
    timeLabel: rawTime.isNotEmpty ? rawTime : '时间待公布',
    roomLabel: location.isEmpty ? null : location,
    countdownDays: null,
  );
}

class _ExamBannerCard extends StatelessWidget {
  const _ExamBannerCard({required this.banner, required this.onTap});

  final _ExamBannerData banner;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final warm = isWarmToday(context);
    final ink = warm ? WarmPaper.ink : colors.onSurface;
    final muted = warm ? WarmPaper.inkMuted : colors.onSurfaceVariant;
    final countdownDays = banner.countdownDays;
    final urgent = banner.ongoing || (countdownDays != null && countdownDays <= 3);
    final countdownColor = urgent
        ? (dark ? const Color(0xFFFDBA74) : WarmPaper.exam)
        : ink;
    final unitColor = urgent ? countdownColor : muted;

    final Widget countdown;
    if (banner.ongoing) {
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
    } else if (countdownDays == null) {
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
    } else if (countdownDays <= 1) {
      countdown = Text(
        countdownDays == 0 ? '今天' : '明天',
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
              text: '$countdownDays',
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
      fontSize: 12.5,
      fontWeight: FontWeight.w400,
      height: 1.25,
      color: muted,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final roomLabel = banner.roomLabel;
    final meta = LayoutBuilder(
      builder: (context, constraints) {
        final painter = TextPainter(
          text: TextSpan(text: banner.timeLabel, style: metaStyle),
          maxLines: 1,
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          locale: Localizations.localeOf(context),
        )..layout();
        final naturalTimeWidth = painter.width.ceilToDouble();
        painter.dispose();
        final fixedWidth = 15.0 + (roomLabel == null ? 0.0 : 25.0);
        final available = (constraints.maxWidth - fixedWidth)
            .clamp(0.0, double.infinity)
            .toDouble();
        final roomReserve = roomLabel == null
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
                banner.timeLabel,
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.ellipsis,
                style: metaStyle,
              ),
            ),
            if (roomLabel != null) ...[
              const SizedBox(width: 10),
              Icon(CupertinoIcons.location, size: 12, color: muted),
              const SizedBox(width: 3),
              Expanded(
                child: Text(
                  roomLabel,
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

    return PaperPressable(
      key: const ValueKey('today-exam-banner'),
      weight: PressWeight.medium,
      borderRadius: BorderRadius.circular(22),
      onTap: onTap,
      child: WarmGroupedCard(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 13, 10, 13),
            child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                    Text(
                                    banner.title,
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
              const SizedBox(width: 3),
              const WarmChevron(),
              ],
            ),
          ),
        ),
    );
  }
}

// ---------------------------------------------------------------------------
// 3. Hero Card: Full Today Timeline & Automatic Tomorrow Preview
// ---------------------------------------------------------------------------

enum _LessonStatus { ended, ongoing, next, upcoming, unscheduled }

class _TimelineCourseItem {
  const _TimelineCourseItem({
    required this.course,
    required this.startTime,
    required this.endTime,
    required this.periodShort,
    required this.sortStart,
    required this.status,
  });

  final Course course;
  final String? startTime;
  final String? endTime;
  final String periodShort;
  final String sortStart;
  final _LessonStatus status;

  bool get isHighlighted =>
      status == _LessonStatus.ongoing || status == _LessonStatus.next;
}

List<_TimelineCourseItem> _buildTodayTimelineItems(
  AppState state,
  List<Course> lessons,
  DateTime now,
) {
  final clock = '${_twoDigits(now.hour)}:${_twoDigits(now.minute)}';
  final raw = <_TimelineCourseItem>[];
  for (final course in lessons) {
    final range = state.timeRangeFor(course).split('-');
    final valid = range.length == 2 && range.first.compareTo(range.last) < 0;
    final _LessonStatus status;
    if (!valid) {
      status = _LessonStatus.unscheduled;
    } else if (range.last.compareTo(clock) <= 0) {
      status = _LessonStatus.ended;
    } else if (range.first.compareTo(clock) <= 0) {
      status = _LessonStatus.ongoing;
    } else {
      status = _LessonStatus.upcoming;
    }
    raw.add(
      _TimelineCourseItem(
        course: course,
        startTime: valid ? range.first : null,
        endTime: valid ? range.last : null,
        periodShort: _shortPeriodLabel(course),
        sortStart: valid ? range.first : '99:99',
        status: status,
      ),
    );
  }

  raw.sort((a, b) {
    final bySection = a.course.startSection.compareTo(b.course.startSection);
    if (bySection != 0) return bySection;
    final byTime = a.sortStart.compareTo(b.sortStart);
    if (byTime != 0) return byTime;
    return a.course.name.compareTo(b.course.name);
  });

  final hasOngoing = raw.any((item) => item.status == _LessonStatus.ongoing);
  if (hasOngoing) return raw;

  var promoted = false;
  return [
    for (final item in raw)
      if (!promoted && item.status == _LessonStatus.upcoming) ...[
        (() {
          promoted = true;
          return _TimelineCourseItem(
            course: item.course,
            startTime: item.startTime,
            endTime: item.endTime,
            periodShort: item.periodShort,
            sortStart: item.sortStart,
            status: _LessonStatus.next,
          );
        })(),
      ] else
        item,
  ];
}

List<_TimelineCourseItem> _buildStaticTimelineItems(
  AppState state,
  List<Course> lessons,
) {
  final items = <_TimelineCourseItem>[];
  for (final course in lessons) {
    final range = state.timeRangeFor(course).split('-');
    final valid = range.length == 2 && range.first.compareTo(range.last) < 0;
    items.add(
      _TimelineCourseItem(
        course: course,
        startTime: valid ? range.first : null,
        endTime: valid ? range.last : null,
        periodShort: _shortPeriodLabel(course),
        sortStart: valid ? range.first : '99:99',
        status: valid ? _LessonStatus.upcoming : _LessonStatus.unscheduled,
      ),
    );
  }
  items.sort((a, b) {
    final bySection = a.course.startSection.compareTo(b.course.startSection);
    if (bySection != 0) return bySection;
    final byTime = a.sortStart.compareTo(b.sortStart);
    if (byTime != 0) return byTime;
    return a.course.name.compareTo(b.course.name);
  });
  return items;
}

Color _courseBarColor(Course course, {required bool dark}) {
  final matched = course.colorValue == null
      ? null
      : coursePalette.where((c) => c.stripe == course.colorValue).firstOrNull;
  if (matched != null) {
    return Color(dark ? matched.darkStripe : matched.stripe);
  }
  if (course.colorValue != null) {
    return Color(course.colorValue!);
  }
  final palette = colorsForCourse(course.name);
  return Color(dark ? palette.darkStripe : palette.stripe);
}

String _formatCourseWeeks(Course course) {
  final raw = course.rawWeeks.trim();
  if (raw.isNotEmpty) return raw;
  final weeks = [...course.weeks]..sort();
  if (weeks.isEmpty) return '每周';
  final ranges = <String>[];
  var start = weeks.first;
  var prev = weeks.first;
  for (var i = 1; i < weeks.length; i++) {
    final w = weeks[i];
    if (w == prev) continue;
    if (w == prev + 1) {
      prev = w;
    } else {
      ranges.add(start == prev ? '$start' : '$start-$prev');
      start = w;
      prev = w;
    }
  }
  ranges.add(start == prev ? '$start' : '$start-$prev');
  return '第 ${ranges.join('、')} 周';
}

class _TodayScheduleCard extends StatefulWidget {
  const _TodayScheduleCard({
    required this.state,
    required this.now,
    required this.onOpenTimetable,
  });

  final AppState state;
  final DateTime now;
  final VoidCallback onOpenTimetable;

  @override
  State<_TodayScheduleCard> createState() => _TodayScheduleCardState();
}

class _TodayScheduleCardState extends State<_TodayScheduleCard> {
  bool _showFinishedToday = false;
  DateTime? _lastDate;

  AppState get state => widget.state;
  DateTime get now => widget.now;

  @override
  void didUpdateWidget(_TodayScheduleCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    final today = DateTime(now.year, now.month, now.day);
    if (_lastDate != null && _lastDate != today && _showFinishedToday) {
      _showFinishedToday = false;
    }
    _lastDate = today;
  }

  String _firstSlotStartTime() {
    final range = ScheduleSlot.rangeFor(state.slots, const [1]);
    final first = range.split('-').first.trim();
    return first.isNotEmpty ? first : '08:00';
  }

  Widget _buildGroupHeader(
    BuildContext context, {
    required String heading,
    required int? count,
    required String? earlyClassTime,
    required bool canToggleFinishedToday,
    required Color muted,
    required bool dark,
  }) {
    final theme = Theme.of(context);
    final labelStyle = theme.textTheme.labelMedium!.copyWith(
      fontSize: 13,
      fontWeight: FontWeight.w500,
      height: 1.25,
      color: muted,
    );
    final earlyColor = dark ? const Color(0xFFFDBA74) : WarmPaper.exam;
    final toggleButton = canToggleFinishedToday
        ? Semantics(
            button: true,
            label: _showFinishedToday ? '查看明日课程' : '回看今日课程',
            child: PaperPressable(
              key: const ValueKey('today-toggle-finished'),
              weight: PressWeight.light,
              haptic: false,
              borderRadius: BorderRadius.circular(14),
              onTap: () {
                PaperHaptics.tick();
                setState(() => _showFinishedToday = !_showFinishedToday);
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: Text(
                  _showFinishedToday ? '看明日' : '回看今日',
                  maxLines: 1,
                  style: labelStyle.copyWith(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: dark
                        ? const Color(0xFFD6D3CB)
                        : WarmPaper.inkSecondary,
                  ),
                ),
              ),
            ),
          )
        : null;
    final button = Tooltip(
      message: '周课表',
      child: Semantics(
        button: true,
        label: '周课表',
        excludeSemantics: true,
        child: PaperPressable(
          key: const ValueKey('today-view-timetable'),
          weight: PressWeight.light,
          haptic: false,
          borderRadius: BorderRadius.circular(22),
          onTap: () {
            PaperHaptics.tap();
            widget.onOpenTimetable();
          },
          child: SizedBox(
            width: 44,
            height: 44,
            child: Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(CupertinoIcons.calendar, size: 15, color: muted),
                  const SizedBox(width: 1),
                  const WarmChevron(size: 13),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    return Row(
      children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(left: 4),
            child: Row(
              children: [
                Flexible(
                  child: Text(
                    heading,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: labelStyle,
                  ),
                ),
                if (earlyClassTime != null) ...[
                  const SizedBox(width: 8),
                  Icon(CupertinoIcons.alarm, size: 12, color: earlyColor),
                  const SizedBox(width: 3),
                  Text(
                    earlyClassTime,
                    maxLines: 1,
                    style: labelStyle.copyWith(
                      color: earlyColor,
                      fontWeight: FontWeight.w600,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ] else if (count != null) ...[
                  const SizedBox(width: 4),
                  Text(
                    '· $count 门',
                    maxLines: 1,
                    style: labelStyle.copyWith(
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        if (toggleButton != null) toggleButton,
        button,
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    _lastDate ??= DateTime(now.year, now.month, now.day);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final warm = isWarmToday(context);
    final ink = warm ? WarmPaper.ink : colors.onSurface;
    final secondary = warm ? WarmPaper.inkSecondary : colors.onSurfaceVariant;
    final muted = warm ? WarmPaper.inkMuted : colors.onSurfaceVariant;
    final accentGreen = dark ? const Color(0xFF4ADE80) : WarmPaper.lesson;
    final highlightBg = accentGreen.withValues(alpha: dark ? 0.11 : 0.06);
    final dividerColor = dark
        ? Colors.white.withValues(alpha: 0.08)
        : (warm
              ? WarmPaper.border.withValues(alpha: 0.45)
              : colors.outlineVariant.withValues(alpha: 0.45));

    final todayLessons = state.lessonsOn(now);
    final todayItems = todayLessons == null
        ? const <_TimelineCourseItem>[]
        : _buildTodayTimelineItems(state, todayLessons, now);
    final remainingCount = todayItems
        .where((item) => item.status != _LessonStatus.ended)
        .length;
    final allTodayEnded =
        todayLessons != null && todayLessons.isNotEmpty && remainingCount == 0;
    final showTodayTimeline =
        todayLessons != null &&
        (remainingCount > 0 || (allTodayEnded && _showFinishedToday));

    final tomorrow = DateTime(now.year, now.month, now.day + 1);
    final tomorrowLessons = state.lessonsOn(tomorrow) ?? const <Course>[];
    final tomorrowItems = showTodayTimeline || todayLessons == null
        ? const <_TimelineCourseItem>[]
        : _buildStaticTimelineItems(state, tomorrowLessons);

    final String heading;
    int? groupCount;
    String? earlyClassTime;

    if (todayLessons == null) {
      heading = '今日课程';
    } else if (showTodayTimeline) {
      heading = allTodayEnded ? '今日课程（已结束）' : '今日课程';
      groupCount = todayItems.length;
    } else {
      heading = '明日课程 · 周${_weekdayChars[tomorrow.weekday - 1]}';
      // 明日预告只保留分组标题与早八/首节提示，跟随第 1 节作息时间而非硬编码 08:00。
      if (tomorrowItems.isNotEmpty) {
        final firstItem = tomorrowItems.first;
        final firstSlotStart = _firstSlotStartTime();
        final isFirstSlot =
            firstItem.course.sections.contains(1) ||
            firstItem.startTime == firstSlotStart;
        if (isFirstSlot) {
          earlyClassTime = firstItem.startTime ?? firstSlotStart;
        }
      }
    }

    Widget buildCourseList(List<_TimelineCourseItem> items) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < items.length; i++) ...[
              if (i > 0 &&
                  !items[i - 1].isHighlighted &&
                  !items[i].isHighlighted)
                Container(
                  height: 0.5,
                  margin: const EdgeInsets.only(left: 61, right: 4),
                  color: dividerColor,
                ),
              if (i > 0 &&
                  (items[i - 1].isHighlighted || items[i].isHighlighted))
                const SizedBox(height: 4),
              _MorphableCourseRow(
                key: ValueKey(
                  'today-course-${items[i].course.day}-${items[i].course.startSection}-${items[i].course.name}-$i',
                ),
                item: items[i],
                ink: ink,
                secondary: secondary,
                muted: muted,
                accentGreen: accentGreen,
                highlightBg: highlightBg,
                dark: dark,
                warm: warm,
              ),
            ],
          ],
        ),
      );
    }

    final Widget cardContent;
    if (todayLessons == null) {
      cardContent = Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
              child: Text(
                '暂未同步课表，下拉刷新获取本学期安排',
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w400,
                  height: 1.45,
                  color: secondary,
                ),
              ),
      );
    } else if (showTodayTimeline) {
      cardContent = buildCourseList(todayItems);
    } else if (tomorrowItems.isEmpty) {
      cardContent = Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                child: Text(
          todayLessons.isNotEmpty ? '明日暂无课程安排' : '今日与明日暂无课程安排',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w400,
                    height: 1.45,
                    color: secondary,
                  ),
                ),
      );
    } else {
      cardContent = buildCourseList(tomorrowItems);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
                children: [
        _buildGroupHeader(
          context,
          heading: heading,
          count: groupCount,
          earlyClassTime: earlyClassTime,
          canToggleFinishedToday: allTodayEnded,
          muted: muted,
          dark: dark,
        ),
        const SizedBox(height: 8),
        WarmGroupedCard(
          key: const ValueKey('today-courses-card'),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: cardContent,
            ),
          ),
        ],
    );
  }
}

class _MorphableCourseRow extends StatefulWidget {
  const _MorphableCourseRow({
    super.key,
    required this.item,
    required this.ink,
    required this.secondary,
    required this.muted,
    required this.accentGreen,
    required this.highlightBg,
    required this.dark,
    required this.warm,
  });

  final _TimelineCourseItem item;
  final Color ink;
  final Color secondary;
  final Color muted;
  final Color accentGreen;
  final Color highlightBg;
  final bool dark;
  final bool warm;

  @override
  State<_MorphableCourseRow> createState() => _MorphableCourseRowState();
}

class _MorphableCourseRowState extends State<_MorphableCourseRow> {
  final GlobalKey _sourceKey = GlobalKey();
  final GlobalKey _iconKey = GlobalKey();
  final GlobalKey _titleKey = GlobalKey();
  final Set<Object> _activeTokens = <Object>{};
  bool _opening = false;

  int get _activeMorphs => _activeTokens.length;

  void _releaseToken(Object token) {
    if (!mounted) {
      _activeTokens.remove(token);
      return;
    }
    if (_activeTokens.remove(token)) {
      setState(() {});
    }
  }

  Future<void> _openCourseDetail(Color barColor) async {
    if (_opening || ModalRoute.isCurrentOf(context) == false) return;
    _opening = true;
    PaperHaptics.tap();

    final course = widget.item.course;
    final colors = Theme.of(context).colorScheme;
    final cardSurface = colors.surfaceContainerLowest;
    final sourceSurface = widget.item.isHighlighted
        ? Color.alphaBlend(widget.highlightBg, cardSurface)
        : cardSurface;

    final token = Object();
    final sourceRect = WarmMorphSource.rectForKey(_sourceKey);
    final sourceIconRect = WarmMorphSource.rectForKey(_iconKey);
    final sourceTitleRect = WarmMorphSource.rectForKey(_titleKey);
    final source = sourceRect == null
        ? null
        : WarmMorphSource(
            sourceRect: sourceRect,
            sourceIconRect: sourceIconRect,
            sourceTitleRect: sourceTitleRect,
            sourceTitleFontSize: 15.0,
            sourceRadius: 14.0,
            sourceSurfaceColor: sourceSurface,
            sourceBorderSide: const BorderSide(
              color: Colors.transparent,
              width: 0.0,
            ),
            sourceShadow: const BoxShadow(
              color: Colors.transparent,
              blurRadius: 0,
              offset: Offset.zero,
            ),
            onMorphingChanged: (active) {
              if (!mounted) {
                if (!active) _activeTokens.remove(token);
                return;
              }
              if (active) {
                if (_activeTokens.add(token)) setState(() {});
              } else {
                _releaseToken(token);
              }
            },
          );

    final headerTitleStyle = TextStyle(
      color: widget.dark ? const Color(0xFFF5F4EF) : WarmPaper.ink,
      fontSize: 19.5,
      fontWeight: FontWeight.w700,
      height: 1.25,
    );

    final navigator = Navigator.of(context, rootNavigator: true);
    final route = createWarmMorphCardRoute<void>(
      context: context,
      barrierLabel: '关闭课程详情',
      semanticLabel: '${course.name}课程详情',
      source: source,
      initialPlacement: WarmMorphPlacement.centered,
      sharedHeader: WarmMorphSharedHeader(
        iconBuilder: (_) => DecoratedBox(
          decoration: BoxDecoration(
            color: barColor,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        title: course.name,
        titleStyle: headerTitleStyle,
        sourceIconDimensions: const Size(3.0, 35.0),
        targetIconDimensions: const Size(4.0, 24.0),
        defaultSourceTitleFontSize: 15.0,
        titleMaxLines: 2,
      ),
      estimatedHeight: course.note.trim().isNotEmpty ? 296.0 : 256.0,
      containerKey: const ValueKey('today-course-detail-card'),
      builder: (_) => _CourseDetailFloatingCard(
        item: widget.item,
        barColor: barColor,
        headerTitleStyle: headerTitleStyle,
      ),
    );

    try {
      navigator.push<void>(route);
      await route.completed;
    } finally {
      _opening = false;
      _releaseToken(token);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final item = widget.item;
    final course = item.course;
    final barColor = _courseBarColor(course, dark: widget.dark);
    final room = course.room.trim();
    final teacher = course.teacher.trim();
    final hasValidTime = item.startTime != null && item.endTime != null;
    final metaParts = <String>[
      if (room.isNotEmpty) room,
      if (item.periodShort.isNotEmpty) item.periodShort,
      if (teacher.isNotEmpty) teacher,
    ];
    final meta = metaParts.join(' · ');

    final statusPillLabel = switch (item.status) {
      _LessonStatus.ongoing => '进行中',
      _LessonStatus.next => '下一节',
      _ => null,
    };

    final timeColumn = SizedBox(
      width: 48,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (hasValidTime) ...[
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                item.startTime!,
                maxLines: 1,
                softWrap: false,
                style: theme.textTheme.labelLarge?.copyWith(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w600,
                  height: 1.2,
                  color: item.isHighlighted ? widget.accentGreen : widget.ink,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                item.endTime!,
                maxLines: 1,
                softWrap: false,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w400,
                  height: 1.2,
                  color: widget.muted,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ] else
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                item.periodShort.isNotEmpty
                    ? item.periodShort
                    : course.periodLabel,
                maxLines: 1,
                softWrap: false,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  height: 1.25,
                  color: widget.muted,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
        ],
      ),
    );

    final colorBar = SizedBox(
      key: _iconKey,
      width: 3,
      height: 35,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: barColor,
          borderRadius: BorderRadius.circular(2),
        ),
      ),
    );

    final detailsColumn = Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Flexible(
                child: Text(
                  course.name,
                  key: _titleKey,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    height: 1.25,
                    color: widget.ink,
                  ),
                ),
              ),
              if (statusPillLabel != null) ...[
                const SizedBox(width: 7),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: widget.accentGreen.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    child: Text(
                      statusPillLabel,
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        height: 1.15,
                        color: widget.accentGreen,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
          if (meta.isNotEmpty) ...[
            const SizedBox(height: 3.5),
            Row(
              children: [
                if (room.isNotEmpty) ...[
                  Icon(
                    CupertinoIcons.location,
                    size: 11.5,
                    color: widget.muted,
                  ),
                  const SizedBox(width: 2.5),
                ],
                Expanded(
                  child: Text(
              meta,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 12.5,
                fontWeight: FontWeight.w400,
                height: 1.25,
                      color: widget.muted,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
                ),
              ],
            ),
          ],
        ],
      ),
    );

    final rowContent = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          timeColumn,
          const SizedBox(width: 9),
          colorBar,
          const SizedBox(width: 11),
          detailsColumn,
          const SizedBox(width: 6),
          const WarmChevron(),
        ],
      ),
    );

    final decoratedRow = item.isHighlighted
        ? DecoratedBox(
            decoration: ShapeDecoration(
              color: widget.highlightBg,
              shape: RoundedSuperellipseBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            child: rowContent,
          )
        : rowContent;

    final effectiveOpacity = _activeMorphs > 0
        ? 0.0
        : (item.status == _LessonStatus.ended ? 0.45 : 1.0);

    return Opacity(
      opacity: effectiveOpacity,
      child: KeyedSubtree(
        key: _sourceKey,
        child: PaperPressable(
          weight: PressWeight.heavy,
          haptic: false,
          borderRadius: BorderRadius.circular(14),
          onTap: () => _openCourseDetail(barColor),
          child: decoratedRow,
        ),
      ),
    );
  }
}

class _CourseDetailFloatingCard extends StatelessWidget {
  const _CourseDetailFloatingCard({
    required this.item,
    required this.barColor,
    required this.headerTitleStyle,
  });

  final _TimelineCourseItem item;
  final Color barColor;
  final TextStyle headerTitleStyle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final warm = isWarmToday(context);
    final ink = warm ? WarmPaper.ink : colors.onSurface;
    final secondary = warm ? WarmPaper.inkSecondary : colors.onSurfaceVariant;
    final muted = warm ? WarmPaper.inkMuted : colors.onSurfaceVariant;
    final grooveBg = dark ? const Color(0xFF171716) : const Color(0xFFF3F0E8);
    final dividerColor = dark
        ? Colors.white.withValues(alpha: 0.08)
        : (warm
              ? WarmPaper.border.withValues(alpha: 0.55)
              : colors.outlineVariant.withValues(alpha: 0.55));
    final accentGreen = dark ? const Color(0xFF4ADE80) : WarmPaper.lesson;

    final morphScope = WarmMorphScope.maybeOf(context);
    final shouldDecorateSurface = morphScope?.decorateSurface ?? true;

    final course = item.course;
    final periodText = course.periodLabel.trim();
    final timeRangeText = item.startTime != null && item.endTime != null
        ? '${item.startTime}-${item.endTime}'
        : '';
    final scheduleSubtitle = [
      if (periodText.isNotEmpty) periodText,
      if (timeRangeText.isNotEmpty) timeRangeText,
    ].join(' · ');

    final statusPillLabel = switch (item.status) {
      _LessonStatus.ongoing => '进行中',
      _LessonStatus.next => '下一节',
      _ => null,
    };

    final room = course.room.trim();
    final teacher = course.teacher.trim();
    final flag = course.flag.trim();
    final note = course.note.trim();
    final infoRows = <(String, String)>[
      ('上课地点', room.isNotEmpty ? room : '未安排'),
      ('任课教师', teacher.isNotEmpty ? teacher : '未注明'),
      ('上课周次', _formatCourseWeeks(course)),
      if (flag.isNotEmpty) ('课程备注', flag),
      if (note.isNotEmpty) ('课程代码', note),
    ];

    final header = Padding(
      padding: const EdgeInsets.fromLTRB(22, 22, 22, 0),
      child: WarmMorphHeaderSlot(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            SizedBox(
              key: morphScope?.headerIconKey,
              width: 4,
              height: 24,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: barColor,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                course.name,
                key: morphScope?.headerTitleKey,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: headerTitleStyle,
              ),
            ),
          ],
        ),
      ),
    );

    final body = SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (scheduleSubtitle.isNotEmpty || statusPillLabel != null)
            Padding(
              padding: const EdgeInsets.only(left: 16, right: 2, bottom: 16),
              child: Row(
                children: [
                  if (scheduleSubtitle.isNotEmpty)
                    Flexible(
                      child: Text(
                        scheduleSubtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          height: 1.25,
                          color: secondary,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  if (statusPillLabel != null) ...[
                    const SizedBox(width: 8),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: accentGreen.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7.5,
                          vertical: 2,
                        ),
                        child: Text(
                          statusPillLabel,
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            height: 1.15,
                            color: accentGreen,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            )
          else
            const SizedBox(height: 12),
          DecoratedBox(
            decoration: ShapeDecoration(
              color: grooveBg,
              shape: RoundedSuperellipseBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < infoRows.length; i++) ...[
                  if (i > 0)
                    Container(
                      height: 0.5,
                      margin: const EdgeInsets.symmetric(horizontal: 14),
                      color: dividerColor,
                    ),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 11,
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          infoRows[i].$1,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                            height: 1.35,
                            color: muted,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Text(
                            infoRows[i].$2,
                            textAlign: TextAlign.end,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w500,
                              height: 1.35,
                              color: ink,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        header,
        Flexible(child: WarmMorphBodySlot(child: body)),
      ],
    );

    if (!shouldDecorateSurface) {
      return Material(type: MaterialType.transparency, child: content);
    }

    final reducedGlass = ReducedGlassScope.of(context);
    final fillColor = reducedGlass
        ? (dark ? const Color(0xF51F1F1D) : const Color(0xF7FCFBF8))
        : (dark
              ? WarmGlassTokens.keyboardDarkSurface
              : WarmGlassTokens.keyboardLightSurface);
    final borderRadius = BorderRadius.circular(WarmGlassTokens.topRadius);
    final baseShape = RoundedSuperellipseBorder(borderRadius: borderRadius);
    final shape = RoundedSuperellipseBorder(
      borderRadius: borderRadius,
      side: BorderSide(
        color: dark ? const Color(0x1FFFFFFF) : const Color(0xCCFFFFFF),
        width: 0.8,
      ),
    );
    return RepaintBoundary(
      child: Material(
        type: MaterialType.transparency,
        child: DecoratedBox(
          key: const ValueKey('today-course-detail-card'),
          decoration: ShapeDecoration(
            color: fillColor,
            shape: shape,
            shadows: [
              BoxShadow(
                color: dark ? const Color(0x4D000000) : const Color(0x1A181816),
                blurRadius: 28,
                offset: const Offset(0, 12),
              ),
            ],
          ),
          child: ClipPath(
            clipper: ShapeBorderClipper(shape: baseShape),
            child: content,
          ),
        ),
      ),
    );
  }
}

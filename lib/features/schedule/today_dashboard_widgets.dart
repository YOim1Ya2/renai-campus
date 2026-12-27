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
    );

    final surfaceColor = warm
        ? const Color(0xFFFAF8F3)
        : colors.surfaceContainerLowest;
    final borderSide = warm
        ? const BorderSide(color: Color(0x12181816), width: 0.8)
        : (dark
              ? const BorderSide(color: Color(0x1AFFFFFF), width: 0.8)
              : BorderSide.none);
    final shadow = warm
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

    return LayoutBuilder(
      builder: (context, bounds) {
        final width = (bounds.maxWidth - 12) / 2;
        final textScaler = MediaQuery.textScalerOf(context);
        final textDirection = Directionality.of(context);
        final locale = Localizations.localeOf(context);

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
            textDirection: textDirection,
            textScaler: textScaler,
            locale: locale,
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
              child: Icon(icon, size: 19, color: iconColor),
            ),
          );
          final label = Text(title, key: titleKey, style: style);
          final stack = width < 16 + 38 + 6 + 2 * textScaler.scale(15);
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
                sourceSurfaceColor: surfaceColor,
                sourceBorderSide: borderSide,
                sourceShadow: shadow,
              ),
              child: tileContent(
                '用水码',
                Icons.water_drop_outlined,
                0xFFF4E9E1,
                0xFF9E5535,
                0xFF33231D,
                0xFFE9A587,
                iconKey: water.iconKey,
                titleKey: water.titleKey,
              ),
            ),
          ),
        );

        final expressTile = ExpressAction(
          onOpen: onOpenExpress ?? (_) async => onOpen(TodayDestination.express),
          builder: (express) => Opacity(
            key: const ValueKey('today-express-opacity'),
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
                  sourceSurfaceColor: surfaceColor,
                  sourceBorderSide: borderSide,
                  sourceShadow: shadow,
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
    required this.badgeLabel,
    required this.metaText,
  });

  final String title;
  final String badgeLabel;
  final String metaText;
}

_ExamBannerData? _resolveExamBanner(AppState state, DateTime now) {
  ExamRecord? upcoming;
  DateTime? nearestStart;
  ExamRecord? pending;
  var activeCount = 0;

  for (final exam in state.exams) {
    final start = examStart(exam.time);
    if (start == null) {
      activeCount++;
      pending ??= exam;
    } else if (start.isAfter(now)) {
      activeCount++;
      if (nearestStart == null || start.isBefore(nearestStart)) {
        nearestStart = start;
        upcoming = exam;
      }
    }
  }

  if (upcoming == null && pending == null) return null;

  final totalExams = state.exams.length;
  String titleFor(ExamRecord exam) => exam.courseName.trim().isNotEmpty
      ? exam.courseName.trim()
      : '共 $totalExams 门考试';

  if (upcoming != null && nearestStart != null) {
    final days = examDays(nearestStart, now);
    final badgeLabel = switch (days) {
      0 => '今天',
      1 => '明天',
      final int d => '$d 天后',
    };
    final dateTime =
        '${_twoDigits(nearestStart.month)}-${_twoDigits(nearestStart.day)} '
        '${_twoDigits(nearestStart.hour)}:${_twoDigits(nearestStart.minute)}';
    final room = upcoming.room.trim();
    final meta = [
      dateTime,
      if (room.isNotEmpty) room,
      if (activeCount > 1) '共 $activeCount 场',
    ].join(' · ');
    return _ExamBannerData(
      title: titleFor(upcoming),
      badgeLabel: badgeLabel,
      metaText: meta,
    );
  }

  final record = pending!;
  final rawTime = record.time.trim();
  final room = record.room.trim();
  final meta = [
    if (rawTime.isNotEmpty) rawTime,
    if (room.isNotEmpty) room,
    if (rawTime.isEmpty && room.isEmpty) '时间待公布',
    if (activeCount > 1) '共 $activeCount 场',
  ].join(' · ');
  return _ExamBannerData(
    title: titleFor(record),
    badgeLabel: '待公布',
    metaText: meta,
  );
}

class _ExamBannerCard extends StatelessWidget {
  const _ExamBannerCard({
    required this.banner,
    required this.onTap,
  });

  final _ExamBannerData banner;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final warm = isWarmToday(context);
    final ink = warm ? WarmPaper.ink : colors.onSurface;
    final secondary = warm ? WarmPaper.inkSecondary : colors.onSurfaceVariant;
    final amber = dark ? const Color(0xFFF59E0B) : WarmPaper.exam;

    return PaperPressable(
      key: const ValueKey('today-exam-banner'),
      weight: PressWeight.medium,
      borderRadius: BorderRadius.circular(22),
      onTap: onTap,
      child: WarmGroupedCard(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  width: 3.5,
                  decoration: BoxDecoration(
                    color: amber,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    banner.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.titleMedium
                                        ?.copyWith(
                                          fontSize: 15.5,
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
                                      horizontal: 8,
                                      vertical: 2.5,
                                    ),
                                    child: Text(
                                      banner.badgeLabel,
                                      style: theme.textTheme.labelMedium
                                          ?.copyWith(
                                            fontSize: 11.5,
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
                          ),
                          const SizedBox(width: 6),
                          const WarmChevron(),
                        ],
                      ),
                      if (banner.metaText.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          banner.metaText,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontSize: 12.5,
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
      : coursePalette
            .where((c) => c.stripe == course.colorValue)
            .firstOrNull;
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

class _MorningAnchorSpec {
  const _MorningAnchorSpec({
    required this.label,
    required this.isEarlyEight,
  });

  final String label;
  final bool isEarlyEight;
}

class _TodayScheduleCard extends StatelessWidget {
  const _TodayScheduleCard({
    required this.state,
    required this.now,
    required this.onOpenTimetable,
  });

  final AppState state;
  final DateTime now;
  final VoidCallback onOpenTimetable;

  static const _weekdayChars = ['一', '二', '三', '四', '五', '六', '日'];

  Widget _buildHeader(
    BuildContext context, {
    required String heading,
    required _MorningAnchorSpec? morningAnchor,
    required String? trailingFull,
    required String? trailingShort,
    required Color ink,
    required Color muted,
    required bool dark,
  }) {
    final theme = Theme.of(context);
    final headingStyle = theme.textTheme.titleMedium!.copyWith(
      fontSize: 16,
      fontWeight: FontWeight.w700,
      height: 1.2,
      color: ink,
    );
    final trailingStyle = theme.textTheme.bodySmall!.copyWith(
      fontSize: 11.5,
      fontWeight: FontWeight.w500,
      height: 1.2,
      color: muted,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final pillStyle = theme.textTheme.labelSmall!.copyWith(
      fontSize: 11,
      fontWeight: FontWeight.w600,
      height: 1.15,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

    Widget? buildAnchorPill() {
      if (morningAnchor == null) return null;
      final Color fg;
      final Color bg;
      if (morningAnchor.isEarlyEight) {
        fg = dark ? const Color(0xFFF59E0B) : WarmPaper.exam;
        bg = fg.withValues(alpha: dark ? 0.15 : 0.11);
      } else {
        fg = dark ? const Color(0xFF4ADE80) : WarmPaper.lesson;
        bg = fg.withValues(alpha: dark ? 0.12 : 0.09);
      }
      return DecoratedBox(
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 7.5, vertical: 2.5),
          child: Text(
            morningAnchor.label,
            maxLines: 1,
            softWrap: false,
            style: pillStyle.copyWith(color: fg),
          ),
        ),
      );
    }

    final anchorPill = buildAnchorPill();

    return LayoutBuilder(
      builder: (context, bounds) {
        final textScaler = MediaQuery.textScalerOf(context);
        final textDirection = Directionality.of(context);
        final locale = Localizations.localeOf(context);

        double measure(String text, TextStyle style) {
          final painter = TextPainter(
            text: TextSpan(text: text, style: style),
            maxLines: 1,
            textDirection: textDirection,
            textScaler: textScaler,
            locale: locale,
          )..layout();
          final width = painter.width.ceilToDouble();
          painter.dispose();
          return width;
        }

        final headingWidth = measure(heading, headingStyle);
        final pillWidth = morningAnchor == null
            ? 0.0
            : measure(morningAnchor.label, pillStyle) + 16.0;
        final leftWidth =
            headingWidth + (morningAnchor == null ? 0.0 : 8.0 + pillWidth);

        String? resolvedTrailing = trailingFull;
        var trailingWidth = trailingFull == null
            ? 0.0
            : measure(trailingFull, trailingStyle);
        if (trailingFull != null &&
            trailingShort != null &&
            leftWidth + 8.0 + trailingWidth > bounds.maxWidth) {
          resolvedTrailing = trailingShort;
          trailingWidth = measure(trailingShort, trailingStyle);
        }

        final fitsSingleRow =
            resolvedTrailing == null ||
            leftWidth + 8.0 + trailingWidth <= bounds.maxWidth;

        if (fitsSingleRow) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Text(heading, style: headingStyle),
              if (anchorPill != null) ...[
                const SizedBox(width: 8),
                anchorPill,
              ],
              if (resolvedTrailing != null) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    resolvedTrailing,
                    textAlign: TextAlign.end,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: trailingStyle,
                  ),
                ),
              ],
            ],
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 4,
              children: [
                Text(heading, style: headingStyle),
                ?anchorPill,
              ],
            ),
            const SizedBox(height: 4),
            Text(
              resolvedTrailing,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: trailingStyle,
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final warm = isWarmToday(context);
    final ink = warm ? WarmPaper.ink : colors.onSurface;
    final secondary = warm ? WarmPaper.inkSecondary : colors.onSurfaceVariant;
    final muted = warm ? WarmPaper.inkMuted : colors.onSurfaceVariant;
    final accentGreen = dark ? const Color(0xFF4ADE80) : WarmPaper.lesson;
    final highlightBg = accentGreen.withValues(alpha: dark ? 0.11 : 0.08);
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
    final showTodayTimeline = todayLessons != null && remainingCount > 0;

    final tomorrow = DateTime(now.year, now.month, now.day + 1);
    final tomorrowLessons = state.lessonsOn(tomorrow) ?? const <Course>[];
    final tomorrowItems = showTodayTimeline || todayLessons == null
        ? const <_TimelineCourseItem>[]
        : _buildStaticTimelineItems(state, tomorrowLessons);

    final String heading;
    _MorningAnchorSpec? morningAnchor;
    String? trailingFull;
    String? trailingShort;

    if (todayLessons == null) {
      heading = '今日课程';
    } else if (showTodayTimeline) {
      heading = '今日课程';
      final total = todayItems.length;
      trailingFull = '剩余 $remainingCount / 共 $total 门';
    } else {
      heading = '明日课程预告';
      final weekdayLabel = _weekdayChars[tomorrow.weekday - 1];
      final currentWeek = state.weekFor(now);
      final tomorrowWeek = state.weekFor(tomorrow);
      final crossesWeek = tomorrowWeek != currentWeek;

      if (tomorrowItems.isEmpty) {
        trailingFull = '周$weekdayLabel · 无课';
      } else {
        final first = tomorrowItems.first;
        final firstStart = first.startTime;
        final isEarlyEight =
            first.course.startSection == 1 || firstStart == '08:00';
        morningAnchor = _MorningAnchorSpec(
          label: isEarlyEight
              ? '明早 ${firstStart ?? '08:00'}'
              : (firstStart != null ? '无早八 · $firstStart' : '无早八'),
          isEarlyEight: isEarlyEight,
        );
        final count = tomorrowItems.length;
        if (crossesWeek) {
          trailingFull = '下周$weekdayLabel · 第$tomorrowWeek周 · $count 门';
          trailingShort = '下周$weekdayLabel · $count 门';
        } else {
          trailingFull = '周$weekdayLabel · 共 $count 门';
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

    return WarmGroupedCard(
      key: const ValueKey('today-courses-card'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: _buildHeader(
              context,
              heading: heading,
              morningAnchor: morningAnchor,
              trailingFull: trailingFull,
              trailingShort: trailingShort,
              ink: ink,
              muted: muted,
              dark: dark,
            ),
          ),
          if (todayLessons == null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              child: Text(
                '暂未同步课表，下拉刷新获取本学期安排',
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w400,
                  height: 1.45,
                  color: secondary,
                ),
              ),
            )
          else if (showTodayTimeline) ...[
            buildCourseList(todayItems),
            const SizedBox(height: 8),
          ] else ...[
            if (todayLessons.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
                child: DecoratedBox(
                  decoration: ShapeDecoration(
                    color: dark
                        ? const Color(0xFF171716)
                        : const Color(0xFFF3F0E8),
                    shape: RoundedSuperellipseBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.check_circle_outline_rounded,
                          size: 15,
                          color: secondary,
                        ),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Text(
                            '今日 ${todayLessons.length} 门课已全部结束',
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w500,
                              color: secondary,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            if (tomorrowItems.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                child: Text(
                  todayLessons.isNotEmpty
                      ? '明日暂无课程安排'
                      : '今日与明日暂无课程安排',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w400,
                    height: 1.45,
                    color: secondary,
                  ),
                ),
              )
            else ...[
              buildCourseList(tomorrowItems),
              const SizedBox(height: 8),
            ],
          ],
          const WarmCardDivider(indent: 16, endIndent: 16),
          PaperPressable(
            key: const ValueKey('today-view-timetable'),
            weight: PressWeight.light,
            haptic: false,
            borderRadius: const BorderRadius.vertical(
              bottom: Radius.circular(22),
            ),
            onTap: () {
              PaperHaptics.tap();
              onOpenTimetable();
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    '查看完整周课表',
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                      color: muted,
                    ),
                  ),
                  const SizedBox(width: 3),
                  const WarmChevron(),
                ],
              ),
            ),
          ),
        ],
      ),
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
    final cardSurface = widget.warm
        ? const Color(0xFFFCFBF8)
        : colors.surfaceContainerLowest;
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
            sourceTitleFontSize: 14.5,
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
        defaultSourceTitleFontSize: 14.5,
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
    final barColor = item.isHighlighted
        ? widget.accentGreen
        : _courseBarColor(course, dark: widget.dark);
    final room = course.room.trim();
    final teacher = course.teacher.trim();
    final hasValidTime = item.startTime != null && item.endTime != null;
    final metaParts = <String>[
      if (hasValidTime && item.periodShort.isNotEmpty) item.periodShort,
      if (room.isNotEmpty) room,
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
                    fontSize: 14.5,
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
                    color: widget.accentGreen.withValues(alpha: 0.14),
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
            Text(
              meta,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 12,
                fontWeight: FontWeight.w400,
                height: 1.25,
                color: widget.secondary,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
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
    final note = course.note.trim();
    final infoRows = <(String, String)>[
      ('上课地点', room.isNotEmpty ? room : '未安排'),
      ('任课教师', teacher.isNotEmpty ? teacher : '未注明'),
      ('上课周次', _formatCourseWeeks(course)),
      if (note.isNotEmpty) ('课程备注', note),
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

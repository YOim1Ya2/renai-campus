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

class _TodayScheduleCard extends StatelessWidget {
  const _TodayScheduleCard({
    required this.state,
    required this.now,
    required this.onOpenTimetable,
  });

  final AppState state;
  final DateTime now;
  final VoidCallback onOpenTimetable;

  static const _shortDays = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];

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
    final String? trailingStat;
    if (todayLessons == null) {
      heading = '今日课程';
      trailingStat = null;
    } else if (showTodayTimeline) {
      heading = '今日课程';
      final total = todayItems.length;
      trailingStat = remainingCount < total
          ? '剩余 $remainingCount / 共 $total 节'
          : '共 $total 节';
    } else {
      heading = '明日课程预告';
      final weekday = _shortDays[tomorrow.weekday - 1];
      trailingStat = tomorrowItems.isEmpty
          ? '$weekday · 无课'
          : '$weekday · 共 ${tomorrowItems.length} 节';
    }

    return WarmGroupedCard(
      key: const ValueKey('today-courses-card'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Expanded(
                  child: Text(
                    heading,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      height: 1.2,
                      color: ink,
                    ),
                  ),
                ),
                if (trailingStat != null) ...[
                  const SizedBox(width: 8),
                  Text(
                    trailingStat,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                      color: muted,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ],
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
            for (var i = 0; i < todayItems.length; i++) ...[
              if (i > 0 &&
                  !todayItems[i - 1].isHighlighted &&
                  !todayItems[i].isHighlighted)
                Container(
                  height: 0.5,
                  margin: const EdgeInsets.only(left: 82, right: 16),
                  color: dividerColor,
                ),
              if (i > 0 &&
                  (todayItems[i - 1].isHighlighted ||
                      todayItems[i].isHighlighted))
                const SizedBox(height: 4),
              _TimelineRow(
                item: todayItems[i],
                ink: ink,
                secondary: secondary,
                muted: muted,
                accentGreen: accentGreen,
                highlightBg: highlightBg,
              ),
            ],
            const SizedBox(height: 8),
          ] else ...[
            if (todayLessons.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                child: DecoratedBox(
                  decoration: ShapeDecoration(
                    color: dark
                        ? const Color(0xFF161615)
                        : const Color(0xFFF2EFE8),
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
                            '今日 ${todayLessons.length} 节课已全部结束',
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
              for (var i = 0; i < tomorrowItems.length; i++) ...[
                if (i > 0)
                  Container(
                    height: 0.5,
                    margin: const EdgeInsets.only(left: 82, right: 16),
                    color: dividerColor,
                  ),
                _TimelineRow(
                  item: tomorrowItems[i],
                  ink: ink,
                  secondary: secondary,
                  muted: muted,
                  accentGreen: accentGreen,
                  highlightBg: highlightBg,
                ),
              ],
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
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    '查看完整周课表',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: secondary,
                    ),
                  ),
                  const SizedBox(width: 4),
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

class _TimelineRow extends StatelessWidget {
  const _TimelineRow({
    required this.item,
    required this.ink,
    required this.secondary,
    required this.muted,
    required this.accentGreen,
    required this.highlightBg,
  });

  final _TimelineCourseItem item;
  final Color ink;
  final Color secondary;
  final Color muted;
  final Color accentGreen;
  final Color highlightBg;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final course = item.course;
    final room = course.room.trim();
    final teacher = course.teacher.trim();
    final meta = [
      if (room.isNotEmpty) room,
      if (teacher.isNotEmpty) teacher,
    ].join(' · ');

    final timeColumn = SizedBox(
      width: 56,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (item.startTime != null && item.endTime != null) ...[
            Text(
              item.startTime!,
              style: theme.textTheme.labelMedium?.copyWith(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                height: 1.2,
                color: item.isHighlighted ? accentGreen : ink,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(height: 2),
            Text(
              item.endTime!,
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 11.5,
                fontWeight: FontWeight.w400,
                height: 1.2,
                color: muted,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            if (item.periodShort.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(
                item.periodShort,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w500,
                  height: 1.15,
                  color: muted.withValues(alpha: 0.78),
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ] else
            Text(
              item.periodShort.isNotEmpty
                  ? item.periodShort
                  : course.periodLabel,
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                height: 1.25,
                color: muted,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
        ],
      ),
    );

    final statusPillLabel = switch (item.status) {
      _LessonStatus.ongoing => '进行中',
      _LessonStatus.next => '下一节',
      _ => null,
    };

    final detailsColumn = Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Text(
                  course.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    height: 1.25,
                    color: ink,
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
                      vertical: 2.5,
                    ),
                    child: Text(
                      statusPillLabel,
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        height: 1.15,
                        color: accentGreen,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
          if (meta.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              meta,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 12.5,
                fontWeight: FontWeight.w400,
                height: 1.25,
                color: secondary,
              ),
            ),
          ],
        ],
      ),
    );

    if (item.isHighlighted) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: DecoratedBox(
          decoration: ShapeDecoration(
            color: highlightBg,
            // Concentric with outer 22pt squircle at 8px horizontal inset (22 - 8 = 14).
            shape: RoundedSuperellipseBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    width: 3,
                    decoration: BoxDecoration(
                      color: accentGreen,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                  const SizedBox(width: 9),
                  timeColumn,
                  const SizedBox(width: 10),
                  detailsColumn,
                ],
              ),
            ),
          ),
        ),
      );
    }

    final row = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          timeColumn,
          const SizedBox(width: 10),
          detailsColumn,
        ],
      ),
    );

    if (item.status == _LessonStatus.ended) {
      return Opacity(opacity: 0.46, child: row);
    }
    return row;
  }
}

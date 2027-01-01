part of 'timetable_screen.dart';

const _baseAxisWidth = 40.0;
const _figures = [FontFeature.tabularFigures()];

double _scheduleTextScale(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(1.0).clamp(1.0, 1.45);

double _scheduleAxisWidth(double textScale) => textScale <= 1.0
    ? _baseAxisWidth
    : (_baseAxisWidth + ((textScale - 1.0) / 0.45) * 4.0).clamp(
        _baseAxisWidth,
        44.0,
      );

double _scheduleSlotHeight(double textScale) => textScale <= 1.0
    ? CourseBlock.rowHeight
    : CourseBlock.rowHeight * (1.0 + (textScale - 1.0) * 0.45);

CourseColors _resolvedCourseColors(Course course) =>
    coursePalette.where((c) => c.stripe == course.colorValue).firstOrNull ??
    colorsForCourse(course.name);

/// Pure UI visual block that merges consecutive non-conflicting segments of the
/// same course on the same day into one continuous capsule without mutating
/// underlying [Course] records.
class _MergedCourseBlock {
  const _MergedCourseBlock({
    required this.courses,
    required this.startSection,
    required this.endSection,
    required this.lane,
    required this.lanes,
  });

  final List<Course> courses;
  final int startSection;
  final int endSection;
  final int lane;
  final int lanes;

  Course get primary => courses.first;
  int get day => primary.day;
  bool get isMerged => courses.length > 1;

  double topFor(double slotHeight) =>
      (startSection - 1) * slotHeight + CourseBlock.gap;

  double heightFor(double slotHeight) =>
      (endSection - startSection + 1) * slotHeight - 2 * CourseBlock.gap;

  static bool _canMerge(Course prev, Course curr) {
    final prevEnd = prev.endSection.clamp(1, 12);
    final currStart = curr.startSection.clamp(1, 12);
    if (prevEnd + 1 != currStart) return false;
    final prevName = prev.name.trim();
    final currName = curr.name.trim();
    if (prevName.isEmpty || prevName != currName) return false;
    if (prev.room.trim() != curr.room.trim()) return false;
    if (prev.teacher.trim() != curr.teacher.trim()) return false;
    if (_resolvedCourseColors(prev).stripe !=
        _resolvedCourseColors(curr).stripe) {
      return false;
    }
    return true;
  }

  static List<_MergedCourseBlock> layout(Iterable<Course> courses) {
    final result = <_MergedCourseBlock>[];
    for (var day = 1; day <= 7; day++) {
      final lessons =
          courses
              .where(
                (c) =>
                    c.day == day && c.endSection >= 1 && c.startSection <= 12,
              )
              .toList()
            ..sort((a, b) => a.startSection.compareTo(b.startSection));
      if (lessons.isEmpty) continue;

      // 1. Identify any course occupying a section shared by >=2 courses on this day.
      final sectionCounts = List<int>.filled(13, 0);
      for (final c in lessons) {
        final s = c.startSection.clamp(1, 12);
        final e = c.endSection.clamp(1, 12);
        for (var sec = s; sec <= e; sec++) {
          sectionCounts[sec]++;
        }
      }

      final conflicting = <Course>[];
      final clean = <Course>[];
      for (final c in lessons) {
        final s = c.startSection.clamp(1, 12);
        final e = c.endSection.clamp(1, 12);
        var hasConflict = false;
        for (var sec = s; sec <= e; sec++) {
          if (sectionCounts[sec] >= 2) {
            hasConflict = true;
            break;
          }
        }
        if (hasConflict) {
          conflicting.add(c);
        } else {
          clean.add(c);
        }
      }

      // 2. Keep conflicting courses laid out individually without merging.
      if (conflicting.isNotEmpty) {
        for (final b in CourseBlock.layout(conflicting)) {
          result.add(
            _MergedCourseBlock(
              courses: [b.course],
              startSection: b.start,
              endSection: b.end,
              lane: b.lane,
              lanes: b.lanes,
            ),
          );
        }
      }

      // 3. Merge adjacent non-conflicting segments with matching attributes.
      var i = 0;
      while (i < clean.length) {
        final group = <Course>[clean[i]];
        while (i + 1 < clean.length && _canMerge(group.last, clean[i + 1])) {
          group.add(clean[++i]);
        }
        result.add(
          _MergedCourseBlock(
            courses: List.unmodifiable(group),
            startSection: group.first.startSection.clamp(1, 12),
            endSection: group.last.endSection.clamp(1, 12),
            lane: 0,
            lanes: 1,
          ),
        );
        i++;
      }
    }
    return result;
  }
}

int? _todayColumnIndex(List<DateTime>? dates, DateTime now, bool isCurrentWeek) {
  if (dates != null) {
    for (var i = 0; i < dates.length && i < 7; i++) {
      if (DateUtils.isSameDay(dates[i], now)) return i;
    }
    return null;
  }
  return isCurrentWeek ? now.weekday - 1 : null;
}

bool _isCourseOngoing(
  Course course,
  List<ScheduleSlot> slots,
  DateTime now,
  int? todayIndex,
) {
  if (todayIndex == null || course.day != todayIndex + 1) return false;
  final candidate = ScheduleSlot.rangeFor(slots, course.sections);
  final raw = candidate.isNotEmpty ? candidate : course.timeRange;
  final parts = raw.split('-');
  if (parts.length != 2) return false;
  final start = _minutesOfDay(parts.first.trim());
  final end = _minutesOfDay(parts.last.trim());
  if (start == null || end == null || start >= end) return false;
  final current = now.hour * 60 + now.minute;
  return current >= start && current < end;
}

int? _minutesOfDay(String hhmm) {
  final parts = hhmm.split(':');
  if (parts.length != 2) return null;
  final h = int.tryParse(parts[0]);
  final m = int.tryParse(parts[1]);
  if (h == null || m == null || h < 0 || h > 23 || m < 0 || m > 59) {
    return null;
  }
  return h * 60 + m;
}

/// Computes the vertical pixel offset for the current-time indicator line
/// inside the timetable grid, or `null` when [now] falls outside the daily
/// schedule slot bounds.
@visibleForTesting
double? timetableCurrentTimeY(
  List<ScheduleSlot> slots,
  DateTime now,
  int rows, {
  double rowHeight = CourseBlock.rowHeight,
}) {
  final parsed = <({int section, int start, int end})>[];
  for (var n = 1; n <= rows; n++) {
    final range = ScheduleSlot.rangeFor(slots, [n]);
    final parts = range.split('-');
    if (parts.length != 2) continue;
    final start = _minutesOfDay(parts.first.trim());
    final end = _minutesOfDay(parts.last.trim());
    if (start == null || end == null || start >= end) continue;
    parsed.add((section: n, start: start, end: end));
  }
  if (parsed.isEmpty) return null;
  final current = now.hour * 60 + now.minute + now.second / 60.0;
  if (current < parsed.first.start || current > parsed.last.end) return null;

  for (var i = 0; i < parsed.length; i++) {
    final slot = parsed[i];
    if (current >= slot.start && current <= slot.end) {
      final fraction = (current - slot.start) / (slot.end - slot.start);
      return ((slot.section - 1) + fraction) * rowHeight;
    }
    if (i + 1 < parsed.length &&
        current > slot.end &&
        current < parsed[i + 1].start) {
      return slot.section * rowHeight;
    }
  }
  return null;
}

class _WeekHeader extends StatelessWidget {
  const _WeekHeader({
    required this.dates,
    required this.now,
    required this.isCurrentWeek,
    required this.axisWidth,
  });

  final List<DateTime>? dates;
  final DateTime now;
  final bool isCurrentWeek;
  final double axisWidth;

  @override
  Widget build(BuildContext context) {
    final tc = _TtColors.of(context);
    final monday = dates?.first;
    final headerScaler = TextScaler.linear(
      MediaQuery.textScalerOf(context).scale(1.0).clamp(1.0, 1.15),
    );
    return Container(
      height: monday == null ? 36 : 54,
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            width: 0.5,
            color: tc.dark
                ? Colors.white.withValues(alpha: 0.08)
                : WarmPaper.border.withValues(alpha: 0.55),
          ),
        ),
      ),
      child: Row(
        children: [
          SizedBox(
            width: axisWidth,
            child: monday == null
                ? null
                : Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        '${monday.month}',
                        textScaler: headerScaler,
                        style: TextStyle(
                          color: tc.ink,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          fontFeatures: _figures,
                        ),
                      ),
                      Text(
                        '月',
                        textScaler: headerScaler,
                        style: TextStyle(
                          color: tc.muted,
                          fontSize: 10,
                          fontWeight: FontWeight.w400,
                        ),
                      ),
                    ],
                  ),
          ),
          for (var i = 0; i < 7; i++)
            Expanded(child: _day(tc, i, dates?[i], headerScaler)),
        ],
      ),
    );
  }

  Widget _day(_TtColors tc, int i, DateTime? date, TextScaler scaler) {
    final today = date == null
        ? isCurrentWeek && now.weekday == i + 1
        : DateUtils.isSameDay(date, now);
    final todayFill = tc.dark
        ? const Color(0xFFEDEAE2)
        : const Color(0xFF181816);
    final todayInk = tc.dark
        ? const Color(0xFF141413)
        : const Color(0xFFFCFBF8);
    return Column(
      key: ValueKey('weekday-${i + 1}'),
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          ScheduleData.weekdayNames[i].substring(2),
          textScaler: scaler,
          style: TextStyle(
            color: tc.ink,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
        if (date == null && today)
          DecoratedBox(
            key: const ValueKey('schedule-today'),
            decoration: BoxDecoration(color: todayFill, shape: BoxShape.circle),
            child: const SizedBox.square(dimension: 4),
          ),
        if (date != null) ...[
          const SizedBox(height: 3),
          Container(
            key: today ? const ValueKey('schedule-today') : null,
            alignment: Alignment.center,
            width: 24,
            height: 24,
            decoration: today
                ? ShapeDecoration(
                    color: todayFill,
                    shape: RoundedSuperellipseBorder(
                      borderRadius: BorderRadius.circular(9),
                    ),
                  )
                : null,
            child: Text(
              '${date.day}',
              textScaler: scaler,
              style: TextStyle(
                fontFeatures: _figures,
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: today ? todayInk : tc.muted,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _WeekPager extends StatefulWidget {
  const _WeekPager({
    super.key,
    required this.week,
    required this.count,
    required this.onSelect,
    required this.buildWeek,
  });

  final int week;
  final int count;
  final ValueChanged<int> onSelect;
  final Widget Function(int week) buildWeek;

  @override
  State<_WeekPager> createState() => _WeekPagerState();
}

class _WeekPagerState extends State<_WeekPager> {
  late final _pages = PageController(
    initialPage: widget.week - 1,
    keepPage: false,
  );
  bool _reduced = false;
  double _drag = 0;
  double _start = 0;
  bool _cancelled = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (_reduced && _pages.hasClients) _settle();
  }

  @override
  void didUpdateWidget(_WeekPager oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.week != widget.week) _settle();
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  // Only the requested week drives the toolbar. Intermediate pages during
  // a long jump must never overwrite the target of a subsequent tap.
  void _settle() {
    if (!_pages.hasClients) return;
    final page = widget.week - 1;
    if (_reduced) {
      _pages.jumpToPage(page);
    } else {
      _pages.animateToPage(
        page,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOutCubic,
      );
    }
  }

  void _updateDrag(DragUpdateDetails event) {
    _drag += event.delta.dx;
    if (_reduced || !_pages.hasClients) return;
    final position = _pages.position;
    _pages.jumpTo(
      (_start - _drag).clamp(
        position.minScrollExtent,
        position.maxScrollExtent,
      ),
    );
  }

  void _finishSwipe(DragEndDetails event) {
    if (!_pages.hasClients) return;
    if (_cancelled) {
      _settle();
      return;
    }
    final viewport = _pages.position.viewportDimension;
    if (viewport <= 0) {
      _settle();
      return;
    }
    final speed = event.primaryVelocity ?? 0;
    final direction = speed.abs() >= 260
        ? speed
        : _drag.abs() >= 40
        ? _drag
        : 0;
    final origin = (_start / viewport).round() + 1;
    final target = (origin - direction.sign.toInt()).clamp(1, widget.count);
    if (target == widget.week) {
      _settle();
    } else {
      widget.onSelect(target);
    }
  }

  @override
  Widget build(BuildContext context) => ClipRect(
    // An accepted horizontal drag also receives onDragEnd for pointer
    // cancellation. In that case return to the last committed week.
    child: Listener(
      onPointerCancel: (_) => _cancelled = true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragStart: (_) {
          _cancelled = false;
          _start = _pages.hasClients ? _pages.offset : 0;
          _drag = 0;
        },
        onHorizontalDragUpdate: _updateDrag,
        onHorizontalDragEnd: _finishSwipe,
        child: PageView.builder(
          controller: _pages,
          // Keep the existing short swipe threshold and use the same easing
          // on release as for the toolbar and picker.
          physics: const NeverScrollableScrollPhysics(),
          pageSnapping: false,
          itemCount: widget.count,
          itemBuilder: (_, index) => widget.buildWeek(index + 1),
        ),
      ),
    ),
  );
}

class _WeekGrid extends StatelessWidget {
  const _WeekGrid({
    required this.courses,
    required this.slots,
    required this.bottom,
    required this.todayIndex,
    required this.now,
    required this.busy,
    required this.axisWidth,
    required this.slotHeight,
    required this.textScale,
    required this.onRefresh,
    required this.onBlock,
    this.onAddAt,
    this.hasBackground = false,
    this.ambientActive = false,
    this.cardOpacity = TimetableBackgroundConfig.defaultCardOpacity,
  });

  final List<Course> courses;
  final List<ScheduleSlot> slots;
  final double bottom;
  final int? todayIndex;
  final DateTime now;
  final bool busy;
  final double axisWidth;
  final double slotHeight;
  final double textScale;
  final Future<void> Function() onRefresh;
  final ValueChanged<_MergedCourseBlock> onBlock;
  final void Function(int day, int section)? onAddAt;
  final bool hasBackground;
  final bool ambientActive;
  final double cardOpacity;

  Color _currentTimeColor(BuildContext context, _TtColors tc) {
    final colors = Theme.of(context).colorScheme;
    final neutral = HSLColor.fromColor(colors.primary).saturation < 0.15;
    if (neutral) {
      return tc.dark ? const Color(0xFFF08A66) : const Color(0xFFC85A32);
    }
    return colors.primary;
  }

  @override
  Widget build(BuildContext context) {
    final tc = _TtColors.of(context);
    final blocks = _MergedCourseBlock.layout(courses);
    final rows = blocks.any((block) => block.endSection > 10) ? 12 : 10;
    final visibleToday =
        todayIndex != null && todayIndex! >= 0 && todayIndex! < 7
        ? todayIndex
        : null;
    final timeY = visibleToday != null
        ? timetableCurrentTimeY(slots, now, rows, rowHeight: slotHeight)
        : null;
    final timeColor = _currentTimeColor(context, tc);
    return LayoutBuilder(
      key: const ValueKey('schedule-grid'),
      builder: (context, bounds) {
        final dayWidth = (bounds.maxWidth - axisWidth) / 7;
        return WarmScrollEdgeFade(
          top: false,
          bottom: !hasBackground && !ambientActive,
          bottomHeight: math.max(
            28.0,
            MediaQuery.viewPaddingOf(context).bottom + 12.0,
          ),
          color: tc.paper,
          child: WarmPullToRefresh(
            topOffset: 8,
            busy: busy,
            onRefresh: onRefresh,
            child: SingleChildScrollView(
              primary: false,
              physics: const TautBouncingScrollPhysics.pullToRefresh(),
              padding: EdgeInsets.only(bottom: bottom),
              child: SizedBox(
                height: rows * slotHeight,
                child: CustomPaint(
                  painter: _GridLines(
                    rows: rows,
                    axisWidth: axisWidth,
                    slotHeight: slotHeight,
                    todayIndex: visibleToday,
                    dark: tc.dark,
                    todayColor: tc.todayCol,
                  ),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (onAddAt != null)
                        Positioned.fill(
                          left: axisWidth,
                          child: GestureDetector(
                            key: const ValueKey('schedule-blank-grid'),
                            behavior: HitTestBehavior.translucent,
                            onLongPressStart: (details) {
                              final local = details.localPosition;
                              if (local.dx < 0 ||
                                  local.dy < 0 ||
                                  dayWidth <= 0) {
                                return;
                              }
                              final day = (local.dx / dayWidth).floor() + 1;
                              final section =
                                  (local.dy / slotHeight).floor() + 1;
                              if (day < 1 ||
                                  day > 7 ||
                                  section < 1 ||
                                  section > rows) {
                                return;
                              }
                              final occupied = blocks.any(
                                (b) =>
                                    b.day == day &&
                                    section >= b.startSection &&
                                    section <= b.endSection,
                              );
                              if (occupied) return;
                              PaperHaptics.tap();
                              onAddAt!(day, section);
                            },
                          ),
                        ),
                      Positioned(
                        left: 0,
                        top: 0,
                        width: axisWidth,
                        child: Column(
                          children: [
                            for (var n = 1; n <= rows; n++)
                              _Period(
                                number: n,
                                range: ScheduleSlot.rangeFor(slots, [n]),
                                width: axisWidth,
                                height: slotHeight,
                                textScale: textScale,
                              ),
                          ],
                        ),
                      ),
                      if (visibleToday != null && timeY != null)
                        Positioned(
                          key: const ValueKey('schedule-current-time-line'),
                          left: axisWidth + visibleToday * dayWidth,
                          top: timeY - 3,
                          width: dayWidth,
                          height: 6,
                          child: IgnorePointer(
                            child: CustomPaint(
                              painter: _CurrentTimeLinePainter(
                                color: timeColor,
                                dark: tc.dark,
                              ),
                            ),
                          ),
                        ),
                      for (final block in blocks)
                        Positioned(
                          left:
                              axisWidth +
                              (block.day - 1 + block.lane / block.lanes) *
                                  dayWidth +
                              CourseBlock.gap,
                          width: math.max(
                            0,
                            dayWidth / block.lanes - 2 * CourseBlock.gap,
                          ),
                          top: block.topFor(slotHeight),
                          height: block.heightFor(slotHeight),
                          child: _CourseTile(
                            block: block,
                            blockHeight: block.heightFor(slotHeight),
                            textScale: textScale,
                            ongoing: block.courses.any(
                              (c) => _isCourseOngoing(
                                c,
                                slots,
                                now,
                                visibleToday,
                              ),
                            ),
                            hasBackground: hasBackground,
                            ambientActive: ambientActive,
                            cardOpacity: cardOpacity,
                            onTap: () => onBlock(block),
                          ),
                        ),
                      if (blocks.isEmpty)
                        IgnorePointer(
                          child: Center(
                            child: DecoratedBox(
                              decoration: hasBackground
                                  ? ShapeDecoration(
                                      color: tc.card.withValues(alpha: 0.78),
                                      shape: const StadiumBorder(),
                                    )
                                  : ambientActive
                                  ? ShapeDecoration(
                                      color: tc.paper.withValues(alpha: 0.78),
                                      shape: const StadiumBorder(),
                                    )
                                  : BoxDecoration(color: tc.paper),
                              child: Padding(
                                padding: (hasBackground || ambientActive)
                                    ? const EdgeInsets.symmetric(
                                        horizontal: 16,
                                        vertical: 8,
                                      )
                                    : const EdgeInsets.all(12),
                                child: Text(
                                  '本周无排课',
                                  style: TextStyle(
                                    color: tc.muted,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w400,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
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

class _CurrentTimeLinePainter extends CustomPainter {
  const _CurrentTimeLinePainter({required this.color, required this.dark});

  final Color color;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final cy = size.height / 2;
    const dotRadius = 2.5;
    final linePaint = Paint()
      ..strokeWidth = 1.0
      ..color = color.withValues(alpha: dark ? 0.78 : 0.72);
    canvas.drawLine(
      Offset(dotRadius, cy),
      Offset(size.width, cy),
      linePaint,
    );
    canvas.drawCircle(
      Offset(dotRadius, cy),
      dotRadius,
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(_CurrentTimeLinePainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.dark != dark;
}

class _Period extends StatelessWidget {
  const _Period({
    required this.number,
    required this.range,
    required this.width,
    required this.height,
    required this.textScale,
  });

  final int number;
  final String range;
  final double width;
  final double height;
  final double textScale;

  @override
  Widget build(BuildContext context) {
    final tc = _TtColors.of(context);
    final scaler = TextScaler.linear(textScale);
    return SizedBox(
      key: ValueKey('period-$number'),
      height: height,
      width: width,
      child: Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '$number',
                maxLines: 1,
                softWrap: false,
                textScaler: scaler,
                style: TextStyle(
                  fontSize: 13,
                  height: 1.3,
                  color: tc.ink,
                  fontWeight: FontWeight.w700,
                  fontFeatures: _figures,
                ),
              ),
              const SizedBox(height: 2),
              for (final time in range.split('-'))
                Text(
                  time,
                  maxLines: 1,
                  softWrap: false,
                  textScaler: scaler,
                  style: TextStyle(
                    fontSize: 9,
                    height: 1.25,
                    fontWeight: FontWeight.w400,
                    color: tc.muted,
                    fontFeatures: _figures,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CourseTile extends StatelessWidget {
  const _CourseTile({
    required this.block,
    required this.blockHeight,
    required this.textScale,
    required this.ongoing,
    required this.onTap,
    this.hasBackground = false,
    this.ambientActive = false,
    this.cardOpacity = TimetableBackgroundConfig.defaultCardOpacity,
  });

  final _MergedCourseBlock block;
  final double blockHeight;
  final double textScale;
  final bool ongoing;
  final VoidCallback onTap;
  final bool hasBackground;
  final bool ambientActive;
  final double cardOpacity;

  @override
  Widget build(BuildContext context) {
    final tc = _TtColors.of(context);
    final course = block.primary;
    final colors = _resolvedCourseColors(course);
    final accent = Color(tc.dark ? colors.darkStripe : colors.stripe);
    final tilePaper = hasBackground
        ? Color.alphaBlend(
            accent.withValues(alpha: tc.dark ? 0.24 : 0.14),
            tc.card.withValues(alpha: cardOpacity),
          )
        : ambientActive
        ? Color.alphaBlend(
            accent.withValues(alpha: tc.dark ? 0.18 : 0.11),
            tc.paper.withValues(alpha: tc.dark ? 0.76 : 0.78),
          )
        : accent.withValues(alpha: tc.dark ? 0.16 : 0.10);
    final borderColor = accent.withValues(
      alpha: ongoing
          ? (hasBackground ? 0.80 : 0.72)
          : (hasBackground
                ? (tc.dark ? 0.30 : 0.24)
                : (tc.dark ? 0.22 : 0.18)),
    );
    final titleColor = tc.dark
        ? const Color(0xFFF5F4EF)
        : Color.lerp(accent, const Color(0xFF181816), 0.68)!;
    final roomColor = tc.dark
        ? Color.lerp(accent, const Color(0xFFF5F4EF), 0.42)!
        : Color.lerp(accent, const Color(0xFF181816), 0.42)!.withValues(
            alpha: 0.86,
          );

    const nameFontSize = 10.5;
    const nameHeightRatio = 1.2;
    const roomFontSize = 9.5;
    const roomHeightRatio = 1.2;
    const roomGap = 3.0;

    final nameLineHeight = nameFontSize * nameHeightRatio * textScale;
    final roomLineHeight = roomFontSize * roomHeightRatio * textScale;
    final availHeight = math.max(0.0, blockHeight - 10.0);
    final room = course.room.trim();

    int roomMaxLines = 0;
    int nameMaxLines = 1;
    if (room.isEmpty) {
      nameMaxLines = (availHeight / nameLineHeight).floor().clamp(1, 8);
    } else {
      final nameLinesWithTwoRoom =
          ((availHeight - roomGap - roomLineHeight * 2) / nameLineHeight)
              .floor();
      if (blockHeight >= 100 && nameLinesWithTwoRoom >= 2) {
        roomMaxLines = 2;
        nameMaxLines = nameLinesWithTwoRoom.clamp(2, 8);
      } else if (availHeight >= nameLineHeight + roomGap + roomLineHeight) {
        roomMaxLines = 1;
        nameMaxLines =
            ((availHeight - roomGap - roomLineHeight) / nameLineHeight)
                .floor()
                .clamp(1, 8);
      } else {
        roomMaxLines = 0;
        nameMaxLines = (availHeight / nameLineHeight).floor().clamp(1, 8);
      }
    }

    final scaler = TextScaler.linear(textScale);
    const radius = BorderRadius.all(Radius.circular(10));
    final content = Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ColoredBox(color: accent, child: const SizedBox(width: 3)),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 3),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Flexible(
                  child: Text(
                    course.name,
                    textAlign: TextAlign.center,
                    maxLines: nameMaxLines,
                    overflow: TextOverflow.ellipsis,
                    textScaler: scaler,
                    style: TextStyle(
                      color: titleColor,
                      fontSize: nameFontSize,
                      fontWeight: FontWeight.w600,
                      height: nameHeightRatio,
                    ),
                  ),
                ),
                if (room.isNotEmpty && roomMaxLines > 0) ...[
                  const SizedBox(height: roomGap),
                  Text(
                    '@$room',
                    textAlign: TextAlign.center,
                    maxLines: roomMaxLines,
                    overflow: TextOverflow.ellipsis,
                    textScaler: scaler,
                    style: TextStyle(
                      color: roomColor,
                      fontSize: roomFontSize,
                      fontWeight: FontWeight.w400,
                      height: roomHeightRatio,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
    return PaperPressable(
      weight: PressWeight.medium,
      borderRadius: radius,
      onTap: onTap,
      child: Material(
        color: tilePaper,
        shape: RoundedSuperellipseBorder(
          borderRadius: radius,
          side: BorderSide(color: borderColor, width: ongoing ? 1.1 : 0.6),
        ),
        clipBehavior: Clip.antiAlias,
        child: ongoing
            ? Stack(
                fit: StackFit.expand,
                children: [
                  content,
                  Positioned(
                    top: 5,
                    right: 4,
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: accent,
                          shape: BoxShape.circle,
                        ),
                        child: const SizedBox.square(dimension: 5),
                      ),
                    ),
                  ),
                ],
              )
            : content,
      ),
    );
  }
}

class _GridLines extends CustomPainter {
  const _GridLines({
    required this.rows,
    required this.axisWidth,
    required this.slotHeight,
    this.todayIndex,
    required this.dark,
    required this.todayColor,
  });

  final int rows;
  final double axisWidth;
  final double slotHeight;
  final int? todayIndex;
  final bool dark;
  final Color todayColor;

  @override
  void paint(Canvas canvas, Size size) {
    final colWidth = (size.width - axisWidth) / 7;
    if (todayIndex != null && todayIndex! >= 0 && todayIndex! < 7) {
      canvas.drawRect(
        Rect.fromLTWH(
          axisWidth + todayIndex! * colWidth,
          0,
          colWidth,
          size.height,
        ),
        Paint()..color = todayColor,
      );
    }
    final normalPen = Paint()
      ..strokeWidth = 0.6
      ..color = dark
          ? Colors.white.withValues(alpha: 0.055)
          : WarmPaper.border.withValues(alpha: 0.45);
    final breakPen = Paint()
      ..strokeWidth = 0.6
      ..color = dark
          ? Colors.white.withValues(alpha: 0.095)
          : WarmPaper.ink.withValues(alpha: 0.10);
    for (var period = 1; period <= rows; period++) {
      final y = period * slotHeight;
      final isBreak = period == 4 || period == 8;
      canvas.drawLine(
        Offset(0, y),
        Offset(size.width, y),
        isBreak ? breakPen : normalPen,
      );
    }
  }

  @override
  bool shouldRepaint(_GridLines oldDelegate) =>
      oldDelegate.rows != rows ||
      oldDelegate.axisWidth != axisWidth ||
      oldDelegate.slotHeight != slotHeight ||
      oldDelegate.todayIndex != todayIndex ||
      oldDelegate.dark != dark ||
      oldDelegate.todayColor != todayColor;
}

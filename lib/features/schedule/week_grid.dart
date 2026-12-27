part of 'timetable_screen.dart';

const _axisWidth = 40.0;
const _figures = [FontFeature.tabularFigures()];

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
  int rows,
) {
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
      return ((slot.section - 1) + fraction) * CourseBlock.rowHeight;
    }
    if (i + 1 < parsed.length &&
        current > slot.end &&
        current < parsed[i + 1].start) {
      return slot.section * CourseBlock.rowHeight;
    }
  }
  return null;
}

class _WeekHeader extends StatelessWidget {
  const _WeekHeader({
    required this.dates,
    required this.now,
    required this.isCurrentWeek,
  });

  final List<DateTime>? dates;
  final DateTime now;
  final bool isCurrentWeek;

  @override
  Widget build(BuildContext context) {
    final tc = _TtColors.of(context);
    final monday = dates?.first;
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
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.15,
        child: Row(
          children: [
            SizedBox(
              width: _axisWidth,
              child: monday == null
                  ? null
                  : Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          '${monday.month}',
                          style: TextStyle(
                            color: tc.ink,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            fontFeatures: _figures,
                          ),
                        ),
                        Text(
                          '月',
                          style: TextStyle(color: tc.muted, fontSize: 10),
                        ),
                      ],
                    ),
            ),
            for (var i = 0; i < 7; i++) Expanded(child: _day(tc, i, dates?[i])),
          ],
        ),
      ),
    );
  }

  Widget _day(_TtColors tc, int i, DateTime? date) {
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
    _reduced = MediaQuery.disableAnimationsOf(context);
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
    if (_reduced) return;
    final position = _pages.position;
    _pages.jumpTo(
      (_start - _drag).clamp(
        position.minScrollExtent,
        position.maxScrollExtent,
      ),
    );
  }

  void _finishSwipe(DragEndDetails event) {
    if (_cancelled) {
      _settle();
      return;
    }
    final speed = event.primaryVelocity ?? 0;
    final direction = speed.abs() >= 260
        ? speed
        : _drag.abs() >= 40
        ? _drag
        : 0;
    final origin = (_start / _pages.position.viewportDimension).round() + 1;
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
          _start = _pages.offset;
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
    required this.onRefresh,
    required this.onCourse,
    required this.onAddAt,
  });

  final List<Course> courses;
  final List<ScheduleSlot> slots;
  final double bottom;
  final int? todayIndex;
  final DateTime now;
  final bool busy;
  final Future<void> Function() onRefresh;
  final ValueChanged<Course> onCourse;
  final void Function(int day, int section) onAddAt;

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
    final blocks = CourseBlock.layout(courses);
    final rows = blocks.any((block) => block.end > 10) ? 12 : 10;
    final timeY = todayIndex != null
        ? timetableCurrentTimeY(slots, now, rows)
        : null;
    final timeColor = _currentTimeColor(context, tc);
    return LayoutBuilder(
      key: const ValueKey('schedule-grid'),
      builder: (context, bounds) {
        final dayWidth = (bounds.maxWidth - _axisWidth) / 7;
        return WarmScrollEdgeFade(
          top: false,
          bottom: true,
          bottomHeight: math.max(
            28.0,
            MediaQuery.paddingOf(context).bottom + 12.0,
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
                height: rows * CourseBlock.rowHeight,
                child: CustomPaint(
                  painter: _GridLines(
                    rows: rows,
                    todayIndex: todayIndex,
                    dark: tc.dark,
                    todayColor: tc.todayCol,
                  ),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Positioned.fill(
                        left: _axisWidth,
                        child: GestureDetector(
                          key: const ValueKey('schedule-blank-grid'),
                          behavior: HitTestBehavior.translucent,
                          onLongPressStart: (details) {
                            final local = details.localPosition;
                            if (local.dx < 0 || local.dy < 0 || dayWidth <= 0) {
                              return;
                            }
                            final day = (local.dx / dayWidth).floor() + 1;
                            final section =
                                (local.dy / CourseBlock.rowHeight).floor() + 1;
                            if (day < 1 ||
                                day > 7 ||
                                section < 1 ||
                                section > rows) {
                              return;
                            }
                            final occupied = blocks.any(
                              (b) =>
                                  b.course.day == day &&
                                  section >= b.start &&
                                  section <= b.end,
                            );
                            if (occupied) return;
                            PaperHaptics.tap();
                            onAddAt(day, section);
                          },
                        ),
                      ),
                      Positioned(
                        left: 0,
                        top: 0,
                        width: _axisWidth,
                        child: Column(
                          children: [
                            for (var n = 1; n <= rows; n++)
                              _Period(
                                number: n,
                                range: ScheduleSlot.rangeFor(slots, [n]),
                              ),
                          ],
                        ),
                      ),
                      if (todayIndex != null &&
                          todayIndex! >= 0 &&
                          todayIndex! < 7 &&
                          timeY != null)
                        Positioned(
                          key: const ValueKey('schedule-current-time-line'),
                          left: _axisWidth + todayIndex! * dayWidth,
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
                              _axisWidth +
                              (block.course.day - 1 + block.lane / block.lanes) *
                                  dayWidth +
                              CourseBlock.gap,
                          width: math.max(
                            0,
                            dayWidth / block.lanes - 2 * CourseBlock.gap,
                          ),
                          top: block.top,
                          height: block.height,
                          child: _CourseTile(
                            block: block,
                            ongoing: _isCourseOngoing(
                              block.course,
                              slots,
                              now,
                              todayIndex,
                            ),
                            onTap: () => onCourse(block.course),
                          ),
                        ),
                      if (blocks.isEmpty)
                        IgnorePointer(
                          child: Center(
                            child: DecoratedBox(
                              decoration: BoxDecoration(color: tc.paper),
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Text(
                                  '本周无排课',
                                  style: TextStyle(
                                    color: tc.muted,
                                    fontSize: 14,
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
  const _Period({required this.number, required this.range});
  final int number;
  final String range;

  @override
  Widget build(BuildContext context) {
    final tc = _TtColors.of(context);
    return SizedBox(
      key: ValueKey('period-$number'),
      height: CourseBlock.rowHeight,
      width: _axisWidth,
      child: Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '$number',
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
                  style: TextStyle(
                    fontSize: 9,
                    height: 1.25,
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
    required this.ongoing,
    required this.onTap,
  });
  final CourseBlock block;
  final bool ongoing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tc = _TtColors.of(context);
    final course = block.course;
    final colors =
        coursePalette.where((c) => c.stripe == course.colorValue).firstOrNull ??
        colorsForCourse(course.name);
    final accent = Color(tc.dark ? colors.darkStripe : colors.stripe);
    final tilePaper = accent.withValues(alpha: tc.dark ? 0.16 : 0.10);
    final borderColor = accent.withValues(
      alpha: ongoing ? 0.72 : (tc.dark ? 0.22 : 0.18),
    );
    final titleColor = tc.dark
        ? const Color(0xFFF5F4EF)
        : Color.lerp(accent, const Color(0xFF181816), 0.68)!;
    final roomColor = tc.dark
        ? Color.lerp(accent, const Color(0xFFF5F4EF), 0.42)!
        : Color.lerp(accent, const Color(0xFF181816), 0.42)!.withValues(
            alpha: 0.86,
          );
    final room = course.room.trim();
    final roomLines = room.isEmpty
        ? 0
        : block.height < 100
        ? 1
        : 2;
    final maxLines = ((block.height - 12 - roomLines * 12) / 13).floor().clamp(
      1,
      6,
    );
    const radius = BorderRadius.all(Radius.circular(10));
    final content = Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ColoredBox(color: accent, child: const SizedBox(width: 3)),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 3),
            child: MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(
                    child: Text(
                      course.name,
                      textAlign: TextAlign.center,
                      maxLines: maxLines,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: titleColor,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        height: 1.2,
                      ),
                    ),
                  ),
                  if (room.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      '@$room',
                      textAlign: TextAlign.center,
                      maxLines: roomLines,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: roomColor,
                        fontSize: 9.5,
                        height: 1.2,
                      ),
                    ),
                  ],
                ],
              ),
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
    this.todayIndex,
    required this.dark,
    required this.todayColor,
  });

  final int rows;
  final int? todayIndex;
  final bool dark;
  final Color todayColor;

  @override
  void paint(Canvas canvas, Size size) {
    final colWidth = (size.width - _axisWidth) / 7;
    if (todayIndex != null && todayIndex! >= 0 && todayIndex! < 7) {
      canvas.drawRect(
        Rect.fromLTWH(
          _axisWidth + todayIndex! * colWidth,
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
      final y = period * CourseBlock.rowHeight;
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
      oldDelegate.todayIndex != todayIndex ||
      oldDelegate.dark != dark ||
      oldDelegate.todayColor != todayColor;
}

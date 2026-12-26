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
        border: Border(bottom: BorderSide(width: 0.5, color: tc.line)),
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
            decoration: BoxDecoration(color: tc.ink, shape: BoxShape.circle),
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
                ? BoxDecoration(
                    color: tc.ink,
                    borderRadius: BorderRadius.circular(7),
                  )
                : null,
            child: Text(
              '${date.day}',
              style: TextStyle(
                fontFeatures: _figures,
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: today ? tc.card : tc.muted,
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
    required this.onCourse,
  });

  final List<Course> courses;
  final List<ScheduleSlot> slots;
  final double bottom;
  final int? todayIndex;
  final DateTime now;
  final ValueChanged<Course> onCourse;

  @override
  Widget build(BuildContext context) {
    final tc = _TtColors.of(context);
    final blocks = CourseBlock.layout(courses);
    final rows = blocks.any((block) => block.end > 10) ? 12 : 10;
    return LayoutBuilder(
      key: const ValueKey('schedule-grid'),
      builder: (context, bounds) {
        final dayWidth = (bounds.maxWidth - _axisWidth) / 7;
        return SingleChildScrollView(
          primary: false,
          physics: const BouncingScrollPhysics(
            parent: AlwaysScrollableScrollPhysics(),
          ),
          padding: EdgeInsets.only(bottom: bottom),
          child: SizedBox(
            height: rows * CourseBlock.rowHeight,
            child: CustomPaint(
              painter: _GridLines(
                todayIndex: todayIndex,
                lineColor: tc.line,
                todayColor: tc.todayCol,
              ),
              child: Stack(
                fit: StackFit.expand,
                children: [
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
                    Center(
                      child: DecoratedBox(
                        decoration: BoxDecoration(color: tc.paper),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Text(
                            '本周无排课',
                            style: TextStyle(color: tc.muted, fontSize: 14),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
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
    final stripe = Color(colors.stripe);
    final ink = tc.dark
        ? Color.lerp(const Color(0xFFF5F4EF), stripe, 0.20)!
        : Color(colors.ink);
    final tilePaper = tc.dark
        ? Color.lerp(tc.card, stripe, 0.20)!
        : Color(colors.paper);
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
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ColoredBox(
          color: stripe,
          child: const SizedBox(height: 2.5),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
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
                        color: ink,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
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
                        color: ink.withValues(alpha: 0.88),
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
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Material(
        color: tilePaper,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(
            color: stripe.withValues(alpha: ongoing ? 0.85 : 0.28),
            width: ongoing ? 1.25 : 0.6,
          ),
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
                          color: stripe,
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
    this.todayIndex,
    required this.lineColor,
    required this.todayColor,
  });
  final int? todayIndex;
  final Color lineColor;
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
    final pen = Paint()
      ..strokeWidth = 0.5
      ..color = lineColor.withValues(alpha: 0.75);
    for (var i = 0; i < 7; i++) {
      final x = _axisWidth + i * colWidth;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), pen);
    }
    for (
      var y = CourseBlock.rowHeight;
      y <= size.height;
      y += CourseBlock.rowHeight
    ) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), pen);
    }
  }

  @override
  bool shouldRepaint(_GridLines oldDelegate) =>
      oldDelegate.todayIndex != todayIndex ||
      oldDelegate.lineColor != lineColor ||
      oldDelegate.todayColor != todayColor;
}

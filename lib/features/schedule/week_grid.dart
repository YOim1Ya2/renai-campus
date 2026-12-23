part of 'timetable_screen.dart';

const _axisWidth = 40.0;
const _figures = [FontFeature.tabularFigures()];

class _WeekHeader extends StatelessWidget {
  const _WeekHeader({
    required this.semester,
    required this.week,
    required this.now,
    required this.isCurrentWeek,
  });

  final String semester;
  final int week;
  final DateTime now;
  final bool isCurrentWeek;

  @override
  Widget build(BuildContext context) {
    final monday = Semester.fromKey(semester) == null
        ? null
        : SemesterCalendar.startOfWeek(
            SemesterCalendar.defaultStart(semester),
            week,
          );
    return Container(
      height: monday == null ? 36 : 54,
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(width: 0.5, color: _line)),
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
                          style: const TextStyle(
                            color: _ink,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            fontFeatures: _figures,
                          ),
                        ),
                        const Text(
                          '月',
                          style: TextStyle(color: _muted, fontSize: 10),
                        ),
                      ],
                    ),
            ),
            for (var i = 0; i < 7; i++)
              Expanded(child: _day(i, monday?.add(Duration(days: i)))),
          ],
        ),
      ),
    );
  }

  Widget _day(int i, DateTime? date) {
    final today = date == null
        ? isCurrentWeek && now.weekday == i + 1
        : DateUtils.isSameDay(date, now);
    return Column(
      key: ValueKey('weekday-${i + 1}'),
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          ScheduleData.weekdayNames[i].substring(2),
          style: const TextStyle(
            color: _ink,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
        if (date == null && today)
          const DecoratedBox(
            key: ValueKey('schedule-today'),
            decoration: BoxDecoration(color: _ink, shape: BoxShape.circle),
            child: SizedBox.square(dimension: 4),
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
                    color: _ink,
                    borderRadius: BorderRadius.circular(6),
                  )
                : null,
            child: Text(
              '${date.day}',
              style: TextStyle(
                fontFeatures: _figures,
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: today ? _card : _muted,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _WeekGrid extends StatefulWidget {
  const _WeekGrid({
    required this.courses,
    required this.slots,
    required this.bottom,
    required this.onSwipe,
    required this.onCourse,
  });

  final List<Course> courses;
  final List<ScheduleSlot> slots;
  final double bottom;
  final ValueChanged<int> onSwipe;
  final ValueChanged<Course> onCourse;

  @override
  State<_WeekGrid> createState() => _WeekGridState();
}

class _WeekGridState extends State<_WeekGrid> {
  double _drag = 0;

  void _finishSwipe(DragEndDetails event) {
    final speed = event.primaryVelocity ?? 0;
    if (_drag.abs() < 40 && speed.abs() < 260) return;
    final direction = speed.abs() >= 260 ? speed : _drag;
    widget.onSwipe(direction < 0 ? 1 : -1);
  }

  @override
  Widget build(BuildContext context) {
    final blocks = CourseBlock.layout(widget.courses);
    final rows = blocks.any((block) => block.end > 10) ? 12 : 10;
    return GestureDetector(
      key: const ValueKey('schedule-grid'),
      behavior: HitTestBehavior.opaque,
      onHorizontalDragStart: (_) => _drag = 0,
      onHorizontalDragUpdate: (event) => _drag += event.delta.dx,
      onHorizontalDragEnd: _finishSwipe,
      child: LayoutBuilder(
        builder: (context, bounds) {
          final dayWidth = (bounds.maxWidth - _axisWidth) / 7;
          return SingleChildScrollView(
            padding: EdgeInsets.only(bottom: widget.bottom),
            child: SizedBox(
              height: rows * CourseBlock.rowHeight,
              child: CustomPaint(
                painter: const _GridLines(),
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
                              range: ScheduleSlot.rangeFor(widget.slots, [n]),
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
                          onTap: () => widget.onCourse(block.course),
                        ),
                      ),
                    if (blocks.isEmpty)
                      const Center(
                        child: DecoratedBox(
                          decoration: BoxDecoration(color: _paper),
                          child: Padding(
                            padding: EdgeInsets.all(12),
                            child: Text(
                              '本周无排课',
                              style: TextStyle(color: _muted, fontSize: 14),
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
      ),
    );
  }
}

class _Period extends StatelessWidget {
  const _Period({required this.number, required this.range});
  final int number;
  final String range;

  @override
  Widget build(BuildContext context) => SizedBox(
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
              style: const TextStyle(
                fontSize: 13,
                height: 1.3,
                color: _ink,
                fontWeight: FontWeight.w700,
                fontFeatures: _figures,
              ),
            ),
            const SizedBox(height: 2),
            for (final time in range.split('-'))
              Text(
                time,
                style: const TextStyle(
                  fontSize: 9,
                  height: 1.25,
                  color: _muted,
                  fontFeatures: _figures,
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

class _CourseTile extends StatelessWidget {
  const _CourseTile({required this.block, required this.onTap});
  final CourseBlock block;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final course = block.course;
    final colors = colorsForCourse(course.name);
    final ink = Color(colors.ink);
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
    return Material(
      color: Color(colors.paper),
      borderRadius: BorderRadius.circular(7),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ColoredBox(
              color: Color(colors.stripe),
              child: const SizedBox(height: 3.5),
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
        ),
      ),
    );
  }
}

class _GridLines extends CustomPainter {
  const _GridLines();

  @override
  void paint(Canvas canvas, Size size) {
    final pen = Paint()
      ..strokeWidth = 0.5
      ..color = _line.withValues(alpha: 0.75);
    for (var i = 0; i < 7; i++) {
      final x = _axisWidth + i * (size.width - _axisWidth) / 7;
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
  bool shouldRepaint(_GridLines oldDelegate) => false;
}

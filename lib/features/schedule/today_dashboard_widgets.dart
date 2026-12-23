part of 'today_screen.dart';

String _twoDigits(int value) => value.toString().padLeft(2, '0');

Widget _lessonCard(
  AppState state,
  DateTime now,
  ValueChanged<TodayDestination> open,
) {
  final lessons = state.schedule?.coursesFor(
    week: state.currentWeek,
    day: now.weekday,
  );
  void onTap() => open(TodayDestination.timetable);
  if (lessons == null || lessons.isEmpty) {
    return _SummaryCard(
      heading: const Text('下一节课'),
      title: lessons == null ? '课表尚未同步' : '今天没有课程',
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
    heading: next == null
        ? const Text('下一节课')
        : _Badge(
            ongoing ? '进行中' : '下一节课',
            WarmPaper.lesson,
            WarmPaper.lessonBackground,
          ),
    title: next?.name ?? (unknown ? '作息时间待确认' : '今日课程已结束'),
    time: next == null ? null : state.timeRangeFor(next),
    room: next?.room,
    onTap: onTap,
  );
}

// The portal supplies a free-form date/time range, sometimes with a weekday.
// A missing start time or an invalid calendar date must not become a countdown.
final _examDate = RegExp(
  r'(\d{4})[-./年](\d{1,2})[-./月](\d{1,2})日?'
  r'\s*(?:[（(]?(?:星期|周)[一二三四五六日天][）)]?)?\s*'
  r'T?\s*[（(]?\s*(\d{1,2})[:：](\d{2})(?!\d)',
);

DateTime? _examStart(String time) {
  final match = _examDate.firstMatch(time);
  if (match == null) return null;
  int field(int index) => int.parse(match[index]!);
  final day = DateTime(field(1), field(2), field(3), field(4), field(5));
  if (day.year != field(1) ||
      day.month != field(2) ||
      day.day != field(3) ||
      day.hour != field(4) ||
      day.minute != field(5)) {
    return null;
  }
  return day;
}

Widget _examCard(
  AppState state,
  DateTime now,
  ValueChanged<TodayDestination> open,
) {
  void onTap() => open(TodayDestination.exams);
  ExamRecord? upcoming;
  DateTime? start;
  ExamRecord? pending;
  for (final exam in state.exams) {
    final time = _examStart(exam.time);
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
        heading: const Text('近期考试'),
        title: count == 0 ? '暂无考试安排' : '近期无待考',
        time: count == 0 ? null : '已结束 $count 门',
        onTap: onTap,
      );
    }
    final raw = pending.time.trim();
    final room = pending.room.trim();
    return _SummaryCard(
      heading: const Text('近期考试'),
      title: title(pending),
      time: raw.isNotEmpty ? raw : (room.isEmpty ? '时间待公布 · 共 $count 门' : null),
      room: room,
      onTap: onTap,
    );
  }

  DateTime date(DateTime t) => DateTime.utc(t.year, t.month, t.day);
  final days = date(start).difference(date(now)).inDays;
  final clock = '${_twoDigits(start.hour)}:${_twoDigits(start.minute)}';
  return _SummaryCard(
    heading: const Text('近期考试'),
    title: title(upcoming),
    time:
        '${_twoDigits(start.month)}-${_twoDigits(start.day)} $clock · ${days == 0 ? '今天考试' : '还有 $days 天'}',
    room: upcoming.room,
    onTap: onTap,
  );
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
      borderRadius: BorderRadius.circular(20),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelMedium
            ?.copyWith(color: foreground, fontWeight: FontWeight.w700),
      ),
    ),
  );
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.heading,
    required this.title,
    this.time,
    this.room,
    required this.onTap,
  });

  final Widget heading;
  final String title;
  final String? time;
  final String? room;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    Widget detail(IconData icon, String value) => Padding(
      padding: const EdgeInsets.only(top: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 15, color: muted),
          const SizedBox(width: 5),
          Expanded(
            child: Text(value, maxLines: 2, overflow: TextOverflow.ellipsis),
          ),
        ],
      ),
    );

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: DefaultTextStyle(
            style: theme.textTheme.bodySmall!.copyWith(color: muted),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 26),
                  child: Row(
                    children: [
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: heading,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(Icons.chevron_right_rounded, size: 18, color: muted),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium,
                ),
                if (time != null) detail(Icons.schedule_outlined, time!),
                if (room != null && room!.trim().isNotEmpty)
                  detail(Icons.location_on_outlined, room!),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CampusGrid extends StatelessWidget {
  const _CampusGrid({required this.onOpen});
  final ValueChanged<TodayDestination> onOpen;

  @override
  Widget build(BuildContext context) {
    Widget tile(TodayDestination item) => Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: ValueKey('today-${item.name}'),
        onTap: () => onOpen(item),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 15, horizontal: 6),
          child: Column(
            children: [
              Icon(
                item.icon,
                size: 25,
                color: Theme.of(context).colorScheme.onSurface,
              ),
              const SizedBox(height: 8),
              Text(item.label, textAlign: TextAlign.center),
            ],
          ),
        ),
      ),
    );
    return Column(
      children: [
        _CardPair(
          allowStack: false,
          left: tile(TodayDestination.timetable),
          right: tile(TodayDestination.grades),
        ),
        const SizedBox(height: 12),
        _CardPair(
          allowStack: false,
          left: tile(TodayDestination.exams),
          right: tile(TodayDestination.express),
        ),
      ],
    );
  }
}

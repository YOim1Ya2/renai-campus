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
      footer: Text(lessons == null ? '去查看课表' : '今日共 0 节'),
      onTap: onTap,
    );
  }

  // A course spanning periods 1–2 counts as two periods in the daily total.
  final count = lessons.expand((course) => course.sections).toSet().length;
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
        : _Badge(ongoing ? '进行中' : '下一节课', WarmPaper.lesson, WarmPaper.lessonBackground),
    title: next?.name ?? (unknown ? '作息时间待确认' : '今日课程已结束'),
    time: next == null ? null : state.timeRangeFor(next),
    room: next?.room,
    footer: Text('今日共 $count 节'),
    onTap: onTap,
  );
}

// The portal supplies a free-form date/time range, sometimes with a weekday.
// A missing start time or an invalid calendar date must not become a countdown.
final _examDate = RegExp(
  r'(\d{4})[-./年](\d{1,2})[-./月](\d{1,2})日?'
  r'\s*(?:[（(]?(?:星期|周)[一二三四五六日天][）)]?)?\s*'
  r'T?(\d{1,2})[:：](\d{2})(?!\d)',
);

DateTime? _examStart(String time) {
  final match = _examDate.firstMatch(time);
  if (match == null) return null;
  int field(int index) => int.parse(match[index]!);
  final day = DateTime(field(1), field(2), field(3), field(4), field(5));
  if (day.year != field(1) || day.month != field(2) || day.day != field(3) ||
      day.hour != field(4) || day.minute != field(5)) {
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
  bool unknown = false;
  for (final exam in state.exams) {
    final time = _examStart(exam.time);
    if (time == null) {
      unknown = true;
    } else if (time.isAfter(now) && (start == null || time.isBefore(start))) {
      start = time;
      upcoming = exam;
    }
  }
  if (state.examMeta == null || upcoming == null || start == null) {
    return _SummaryCard(
      heading: const Text('近期考试'),
      title: state.examMeta == null
          ? '考试尚未同步'
          : unknown ? '考试时间待确认' : '暂无近期考试',
      footer: const Text('查看考试安排'),
      onTap: onTap,
    );
  }

  DateTime date(DateTime t) => DateTime.utc(t.year, t.month, t.day);
  final days = date(start).difference(date(now)).inDays;
  final clock = '${_twoDigits(start.hour)}:${_twoDigits(start.minute)}';
  return _SummaryCard(
    heading: const Text('近期考试'),
    title: upcoming.courseName.isEmpty ? upcoming.name : upcoming.courseName,
    time: '${start.month}/${start.day} $clock',
    room: upcoming.room,
    footer: _Badge(days == 0 ? '今天考试' : '还有 $days 天', WarmPaper.exam, WarmPaper.examBackground),
    onTap: onTap,
  );
}

class _CardPair extends StatelessWidget {
  const _CardPair({required this.left, required this.right});
  final Widget left;
  final Widget right;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final scaled = MediaQuery.textScalerOf(context).scale(14);
      if (bounds.maxWidth < 12 + 2 * (48 + 6 * scaled)) {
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

class _QuickCode extends StatelessWidget {
  const _QuickCode({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.background,
    required this.foreground,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Card(
      color: background,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => showMessage(context, '${title}快捷入口即将开放，请先在易校园中使用'),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Icon(icon, color: foreground, size: 28),
                  Icon(Icons.north_east_rounded, color: foreground, size: 18),
                ],
              ),
              const SizedBox(height: 18),
              Text(title, style: text.titleLarge?.copyWith(color: foreground)),
              const SizedBox(height: 3),
              Text(subtitle, style: text.bodySmall?.copyWith(
                color: foreground.withValues(alpha: .8),
              )),
            ],
          ),
        ),
      ),
    );
  }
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
      child: Text(label, style: Theme.of(context).textTheme.labelMedium?.copyWith(
        color: foreground,
        fontWeight: FontWeight.w700,
      )),
    ),
  );
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.heading,
    required this.title,
    this.time,
    this.room,
    required this.footer,
    required this.onTap,
  });

  final Widget heading;
  final String title;
  final String? time;
  final String? room;
  final Widget footer;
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
          padding: const EdgeInsets.all(14),
          child: DefaultTextStyle(
            style: theme.textTheme.bodySmall!.copyWith(color: muted),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 26),
                      child: Row(
                        children: [
                          Expanded(
                            child: Align(alignment: Alignment.centerLeft, child: heading),
                          ),
                          const SizedBox(width: 4),
                          Icon(Icons.chevron_right_rounded, size: 18, color: muted),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium,
                    ),
                    if (time != null) ...[
                      detail(Icons.schedule_outlined, time!),
                      detail(Icons.location_on_outlined,
                          room == null || room!.trim().isEmpty ? '地点待通知' : room!),
                    ],
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: footer,
                ),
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
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final size = MediaQuery.textScalerOf(context).scale(14);
      final columns = ((bounds.maxWidth + 10) / (4 * size + 26)).floor().clamp(1, 3);
      final width = (bounds.maxWidth - (columns - 1) * 10) / columns;
      return Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          for (final item in TodayDestination.values)
            SizedBox(
              width: width,
              child: Card(
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  key: ValueKey('today-${item.name}'),
                  onTap: () => onOpen(item),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 15, horizontal: 6),
                    child: Column(
                      children: [
                        Icon(item.icon, size: 25, color: Theme.of(context).colorScheme.onSurface),
                        const SizedBox(height: 8),
                        Text(item.label, textAlign: TextAlign.center),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );
}

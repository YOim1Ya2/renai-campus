part of 'today_screen.dart';

String _twoDigits(int value) => value.toString().padLeft(2, '0');

Widget _lessonCard(
  AppState state,
  DateTime now,
  ValueChanged<TodayDestination> open,
) {
  final lessons = state.lessonsOn(now);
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

class _ExamBadge extends StatelessWidget {
  const _ExamBadge([this.days]);
  final int? days;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final label = switch (days) {
      0 => '今天考试',
      1 => '明天考试',
      final int d when d <= 7 => '还有 $d 天',
      _ => '近期考试',
    };
    final soon = days != null && days! <= 7;
    if (!isWarmToday(context)) {
      return _Badge(
        label,
        soon ? colors.onPrimaryContainer : colors.onSurfaceVariant,
        soon ? colors.primaryContainer : colors.surfaceContainerHighest,
      );
    }
    return _Badge(
      label,
      soon ? const Color(0xFFA8502A) : const Color(0xFF5E5A53),
      soon ? const Color(0xFFF6EAE1) : const Color(0xFFEFECE5),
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
    this.timeLines = 2,
    this.room,
    required this.onTap,
  });

  final Widget heading;
  final String title;
  final int timeLines;
  final String? time;
  final String? room;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    Widget detail(IconData icon, String value, {int lines = 2}) => Padding(
      padding: const EdgeInsets.only(top: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 15, color: muted),
          const SizedBox(width: 5),
          Expanded(
            child: Text(
              value,
              maxLines: lines,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );

    return TodayCard(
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
              if (time != null)
                detail(Icons.schedule_outlined, time!, lines: timeLines),
              if (room != null && room!.trim().isNotEmpty)
                detail(Icons.location_on_outlined, room!),
            ],
          ),
        ),
      ),
    );
  }
}

class _CampusGrid extends StatelessWidget {
  const _CampusGrid({required this.onOpen, required this.onWaterCode});
  final VoidCallback onWaterCode;
  final ValueChanged<TodayDestination> onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final warm = isWarmToday(context);
    final style = theme.textTheme.bodyMedium!.copyWith(
      color: colors.onSurface,
      fontSize: 15,
      fontWeight: FontWeight.w600,
    );
    return LayoutBuilder(
      builder: (context, bounds) {
        final width = (bounds.maxWidth - 12) / 2;
        Widget tile(Key key, String title, IconData icon, int background,
            int foreground, VoidCallback onTap) {
          final painter = TextPainter(
            text: TextSpan(text: title, style: style),
            textDirection: Directionality.of(context),
            textScaler: MediaQuery.textScalerOf(context),
            locale: Localizations.localeOf(context),
          )..layout();
          final textWidth = painter.width.ceilToDouble();
          final available = width - 36 - textWidth;
          painter.dispose();
          final arrow = available >= 28 + 10 + 16;
          final compact = available < 28 + 10;
          final badge = Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: warm ? Color(background) : colors.primaryContainer,
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(
              icon,
              size: 20,
              color: warm ? Color(foreground) : colors.onPrimaryContainer,
            ),
          );
          final label = Text(title, style: style);
          final stack =
              width <
              16 + 36 + 6 + 2 * MediaQuery.textScalerOf(context).scale(15);
          return TodayCard(
            tapKey: key,
            onTap: onTap,
            child: Padding(
              padding: EdgeInsets.symmetric(
                vertical: 14,
                horizontal: compact ? 8 : 14,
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
                        SizedBox(width: compact ? 6 : 10),
                        Expanded(
                          child: available >= 16 + 6
                              ? label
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
                        if (arrow)
                          ExcludeSemantics(
                            child: Icon(
                              Icons.chevron_right_rounded,
                              size: 16,
                              color: colors.onSurface.withValues(alpha: .26),
                            ),
                          ),
                      ],
                    ),
            ),
          );
        }

        return Column(
          children: [
            _CardPair(
              allowStack: false,
              left: tile(
                const ValueKey('today-timetable'), '完整课表', Icons.calendar_today_outlined,
                0xFFE8F0EC, 0xFF2F5D50, () => onOpen(TodayDestination.timetable),
              ),
              right: tile(
                const ValueKey('today-grades'), '成绩查询', Icons.assessment_outlined,
                0xFFF2ECE1, 0xFF7A5C38, () => onOpen(TodayDestination.grades),
              ),
            ),
            const SizedBox(height: 12),
            _CardPair(
              allowStack: false,
              left: tile(
                const ValueKey('today-water-code'), '用水码', Icons.water_drop_outlined,
                0xFFF4E9E1, 0xFF9E5535, onWaterCode,
              ),
              right: tile(
                const ValueKey('today-express'), '快递取件', Icons.inventory_2_outlined,
                0xFFE9EEF3, 0xFF435B73, () => onOpen(TodayDestination.express),
              ),
            ),
          ],
        );
      },
    );
  }
}

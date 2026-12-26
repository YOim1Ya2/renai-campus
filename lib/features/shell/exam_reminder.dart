part of 'home_shell.dart';

class _ReminderHost extends StatefulWidget {
  const _ReminderHost({
    super.key,
    required this.state,
    required this.child,
    this.onOpenExams,
  });
  final AppState state;
  final Widget child;
  final VoidCallback? onOpenExams;

  @override
  State<_ReminderHost> createState() => _ReminderHostState();
}

class _ReminderHostState extends State<_ReminderHost> {
  Timer? _start;
  bool _showing = false;
  bool _browsing = false;
  bool _manual = false;

  ExamReminder? _recent(DateTime now) => ExamReminder.upcoming(
    UpcomingExam.parse(widget.state.exams),
    'manual',
    now,
  );

  bool openRecent() {
    if (_recent(widget.state.now()) == null) return false;
    setState(() => _manual = true);
    return true;
  }

  @override
  void dispose() {
    _start?.cancel();
    super.dispose();
  }

  Future<void> _dismiss(String key) async {
    if (_manual) {
      setState(() {
        _manual = false;
        _browsing = false;
        _showing = false;
      });
      return;
    }
    final ok = await widget.state.dismissExam(key);
    if (!ok && mounted) {
      showMessage(context, '提醒已关闭，关闭记录未保存');
    }
  }

  @override
  Widget build(BuildContext context) {
    final current = ModalRoute.isCurrentOf(context) ?? true;
    final state = widget.state;
    final now = state.now();
    final reminder = _manual ? _recent(now) : state.upcomingExams(now);
    // HomeShell already checks local midnight and foreground resume. Recheck
    // at the precise start as well, even after dismissing the preceding exam.
    _start?.cancel();
    if (reminder != null && (_manual || state.remindersEnabled)) {
      _start = Timer(reminder.items.first.start.difference(now), () {
        if (mounted) setState(() {});
      });
    }

    final visible =
        current &&
        !state.sessionExpired &&
        reminder != null &&
        (_manual ||
            (state.hasSession &&
                state.remindersEnabled &&
                !state.wasDismissed(reminder.key) &&
                (_browsing || reminder.days <= state.reminderDays) &&
                (_showing || !state.busy)));
    _showing = visible;
    if (!visible) {
      _browsing = false;
      _manual = false;
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        ExcludeSemantics(excluding: visible, child: widget.child),
        if (visible)
          ExamCountdownFanOverlay(
            dismissalKey: reminder.key,
            exams: [for (final item in reminder.items) _fanItem(item, now)],
            onDismiss: () => _dismiss(reminder.key),
            onBrowse: () => _browsing = true,
            onViewAll: widget.onOpenExams,
          ),
      ],
    );
  }
}

ExamFanCardItem _fanItem(UpcomingExam item, DateTime now) {
  final start = item.start;
  final record = item.record;
  final days = examDays(start, now);
  String two(int n) => n.toString().padLeft(2, '0');
  final end = RegExp(
    r'[:：]\d{2}(?:[:：]\d{2})?\s*[-–—~至]\s*([01]?\d|2[0-3])[:：]([0-5]\d)',
  ).firstMatch(record.time);
  final range = end == null ? '' : ' – ${end[1]!.padLeft(2, '0')}:${end[2]}';
  final location = [
    if (record.room.trim().isNotEmpty) record.room.trim(),
    if (record.seat.trim().isNotEmpty) '考场说明：${record.seat.trim()}',
  ].join(' · ');
  return ExamFanCardItem(
    id: item.id,
    title: item.title,
    daysLabel: days == 0
        ? '今天'
        : days == 1
        ? '明天'
        : '$days 天后',
    daysLeft: days,
    timeText:
        '${start.month}月${start.day}日 ${two(start.hour)}:${two(start.minute)}$range',
    locationText: location.isEmpty ? '地点待公布' : location,
  );
}

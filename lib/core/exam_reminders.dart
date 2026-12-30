import 'dart:convert';

import '../data/tjrac_models.dart';
import 'models/schedule_data.dart';

// The portal supplies a free-form date/time range, sometimes with a weekday
// or Chinese period marker (上午/下午/晚上).
// A missing start time or an invalid calendar date must not become a countdown.
final _examDate = RegExp(
  r'(\d{4})[-./年](\d{1,2})[-./月](\d{1,2})日?'
  r'\s*(?:[（(]?(?:星期|周)[一二三四五六日天][）)]?)?\s*'
  r'(?:(上午|中午|下午|傍晚|晚上)\s*)?'
  r'T?\s*[（(]?\s*(\d{1,2})[:：](\d{2})(?:[:：](\d{2}))?(?![\d:：])',
);

final _examEndSuffix = RegExp(
  r'^\s*[-–—~至到]\s*(?:(上午|中午|下午|傍晚|晚上)\s*)?'
  r'(\d{1,2})[:：](\d{2})(?:[:：](\d{2}))?(?![\d:：])',
);

int _adjustMeridiemHour(int hour, String? period) {
  if ((period == '下午' || period == '傍晚' || period == '晚上') &&
      hour >= 1 &&
      hour < 12) {
    return hour + 12;
  }
  return hour;
}

DateTime? _buildExactDateTime(
  int year,
  int month,
  int day,
  int hour,
  int minute,
  int second,
) {
  final dt = DateTime(year, month, day, hour, minute, second);
  if (dt.year != year ||
      dt.month != month ||
      dt.day != day ||
      dt.hour != hour ||
      dt.minute != minute ||
      dt.second != second) {
    return null;
  }
  return dt;
}

DateTime? examStart(String time) {
  final match = _examDate.firstMatch(time);
  if (match == null) return null;
  int field(int index) => int.parse(match[index]!);
  final period = match[4];
  final hour = _adjustMeridiemHour(field(5), period);
  final seconds = match[7] == null ? 0 : field(7);
  return _buildExactDateTime(
    field(1),
    field(2),
    field(3),
    hour,
    field(6),
    seconds,
  );
}

DateTime? examEnd(String time) {
  final match = _examDate.firstMatch(time);
  if (match == null) return null;
  final start = examStart(time);
  if (start == null) return null;
  final tail = time.substring(match.end);
  final endMatch = _examEndSuffix.firstMatch(tail);
  if (endMatch == null) return null;
  final period = endMatch[1] ?? match[4];
  final hour = _adjustMeridiemHour(int.parse(endMatch[2]!), period);
  final minute = int.parse(endMatch[3]!);
  final seconds = endMatch[4] == null ? 0 : int.parse(endMatch[4]!);
  final end = _buildExactDateTime(
    start.year,
    start.month,
    start.day,
    hour,
    minute,
    seconds,
  );
  if (end == null || !end.isAfter(start)) return null;
  return end;
}

bool isExamEnded(DateTime start, DateTime? end, DateTime now) =>
    end != null ? !end.isAfter(now) : !start.isAfter(now);

bool isExamOngoing(DateTime start, DateTime? end, DateTime now) =>
    !start.isAfter(now) && end != null && end.isAfter(now);

int examDays(DateTime start, DateTime now) {
  DateTime date(DateTime t) => DateTime.utc(t.year, t.month, t.day);
  return date(start).difference(date(now)).inDays;
}

class UpcomingExam {
  UpcomingExam(this.record, this.start, [this.end])
    : id = jsonEncode([
        record.courseName.trim(),
        record.name.trim(),
        start.toIso8601String(),
      ]);

  final ExamRecord record;
  final DateTime start;
  final DateTime? end;
  final String id;

  bool isOngoingAt(DateTime now) => isExamOngoing(start, end, now);
  bool isEndedAt(DateTime now) => isExamEnded(start, end, now);

  String get title => record.courseName.trim().isNotEmpty
      ? record.courseName.trim()
      : record.name.trim().isEmpty
      ? '考试'
      : record.name.trim();

  static List<UpcomingExam> parse(List<ExamRecord> exams) {
    final result = [
      for (final exam in exams)
        if (examStart(exam.time) case final DateTime start)
          UpcomingExam(exam, start, examEnd(exam.time)),
    ];
    result.sort((a, b) {
      final order = a.start.compareTo(b.start);
      return order == 0 ? a.id.compareTo(b.id) : order;
    });
    return List.unmodifiable(result);
  }
}

class ExamReminder {
  const ExamReminder(this.items, this.now, this.key);
  final List<UpcomingExam> items;
  final DateTime now;
  final String key;

  int get days => examDays(items.first.start, now);

  static ExamReminder? upcoming(
    List<UpcomingExam> sorted,
    String? term,
    DateTime now,
  ) {
    if (term == null || term.isEmpty) return null;
    final items = sorted
        .where((exam) => !exam.isEndedAt(now))
        .toList(growable: false);
    if (items.isEmpty) return null;
    final key =
        '${SemesterCalendar.dateKey(now)}:${jsonEncode([term, items.first.id])}';
    return ExamReminder(items, now, key);
  }
}

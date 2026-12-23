import 'dart:convert';

import '../data/tjrac_models.dart';
import 'models/schedule_data.dart';

// The portal supplies a free-form date/time range, sometimes with a weekday.
// A missing start time or an invalid calendar date must not become a countdown.
final _examDate = RegExp(
  r'(\d{4})[-./年](\d{1,2})[-./月](\d{1,2})日?'
  r'\s*(?:[（(]?(?:星期|周)[一二三四五六日天][）)]?)?\s*'
  r'T?\s*[（(]?\s*(\d{1,2})[:：](\d{2})(?:[:：](\d{2}))?(?![\d:：])',
);

DateTime? examStart(String time) {
  final match = _examDate.firstMatch(time);
  if (match == null) return null;
  int field(int index) => int.parse(match[index]!);
  final seconds = match[6] == null ? 0 : field(6);
  final day = DateTime(
    field(1),
    field(2),
    field(3),
    field(4),
    field(5),
    seconds,
  );
  if (day.year != field(1) ||
      day.month != field(2) ||
      day.day != field(3) ||
      day.hour != field(4) ||
      day.minute != field(5) ||
      day.second != seconds) {
    return null;
  }
  return day;
}

int examDays(DateTime start, DateTime now) {
  DateTime date(DateTime t) => DateTime.utc(t.year, t.month, t.day);
  return date(start).difference(date(now)).inDays;
}

class UpcomingExam {
  UpcomingExam(this.record, this.start)
    : id = jsonEncode([
        record.courseName.trim(),
        record.name.trim(),
        start.toIso8601String(),
      ]);

  final ExamRecord record;
  final DateTime start;
  final String id;

  String get title => record.courseName.trim().isNotEmpty
      ? record.courseName.trim()
      : record.name.trim().isEmpty
      ? '考试'
      : record.name.trim();

  static List<UpcomingExam> parse(List<ExamRecord> exams) {
    final result = [
      for (final exam in exams)
        if (examStart(exam.time) case final DateTime start)
          UpcomingExam(exam, start),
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
        .skipWhile((exam) => !exam.start.isAfter(now))
        .toList(growable: false);
    if (items.isEmpty) return null;
    final key =
        '${SemesterCalendar.dateKey(now)}:${jsonEncode([term, items.first.id])}';
    return ExamReminder(items, now, key);
  }
}

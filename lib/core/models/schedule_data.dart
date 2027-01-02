import 'course.dart';

class ScheduleSlot {
  const ScheduleSlot({
    required this.label,
    required this.sections,
    required this.timeRange,
  });

  final String label;
  final List<int> sections;
  final String timeRange;

  static const fallback = [
    ScheduleSlot(label: '1,2节', sections: [1, 2], timeRange: ''),
    ScheduleSlot(label: '3,4节', sections: [3, 4], timeRange: ''),
    ScheduleSlot(label: '5,6节', sections: [5, 6], timeRange: ''),
    ScheduleSlot(label: '7,8节', sections: [7, 8], timeRange: ''),
    ScheduleSlot(label: '9,10节', sections: [9, 10], timeRange: ''),
  ];

  static String rangeFor(List<ScheduleSlot> slots, List<int> sections) {
    if (sections.isEmpty) return '';
    final first = slots
        .where((s) => s.sections.contains(sections.first))
        .firstOrNull;
    final last = slots
        .where((s) => s.sections.contains(sections.last))
        .firstOrNull;
    final start = first?.timeRange.split('-');
    final end = last?.timeRange.split('-');
    if (start == null || end == null || start.length != 2 || end.length != 2) {
      return '';
    }
    return '${start.first.trim()}-${end.last.trim()}';
  }

  Map<String, dynamic> toJson() => {
    'label': label,
    'sections': sections,
    'timeRange': timeRange,
  };

  factory ScheduleSlot.fromJson(Map<String, dynamic> json) => ScheduleSlot(
    label: '${json['label'] ?? ''}',
    sections: (json['sections'] as List? ?? const [])
        .map((item) => item is num ? item.toInt() : int.tryParse('$item'))
        .whereType<int>()
        .toList(growable: false),
    timeRange: '${json['timeRange'] ?? ''}',
  );
}

class ScheduleData {
  const ScheduleData({
    required this.semester,
    required this.timeModeId,
    required this.weekdays,
    required this.slots,
    required this.courses,
    required this.notes,
    required this.fetchedAt,
    this.currentWeekHint,
    this.weekCount = 0,
  });

  static const weekdayNames = ['星期一', '星期二', '星期三', '星期四', '星期五', '星期六', '星期日'];

  final String semester;
  final String timeModeId;
  final List<String> weekdays;
  final List<ScheduleSlot> slots;
  final List<Course> courses;
  final List<String> notes;
  final DateTime fetchedAt;
  final int? currentWeekHint;

  /// Keep the semester navigable when hiding or moving its final lesson.
  final int weekCount;

  int get maxWeek {
    var max = weekCount;
    for (final course in courses) {
      for (final week in course.weeks) {
        if (week > max) max = week;
      }
    }
    return max == 0 ? 20 : max;
  }

  List<Course> coursesFor({required int week, int? day}) => courses
      .where(
        (course) =>
            (course.weeks.isEmpty || course.weeks.contains(week)) &&
            (day == null || course.day == day),
      )
      .toList(growable: false);

  Map<String, dynamic> toJson() => {
    'semester': semester,
    'timeModeId': timeModeId,
    'weekdays': weekdays,
    'slots': slots.map((slot) => slot.toJson()).toList(),
    'courses': courses.map((course) => course.toJson()).toList(),
    'notes': notes,
    'fetchedAt': fetchedAt.toIso8601String(),
    if (currentWeekHint != null) 'currentWeekHint': currentWeekHint,
    if (weekCount > 0) 'weekCount': weekCount,
  };

  factory ScheduleData.fromJson(Map<String, dynamic> json) => ScheduleData(
    semester: '${json['semester'] ?? ''}',
    timeModeId: '${json['timeModeId'] ?? ''}',
    weekdays: (json['weekdays'] as List? ?? const [])
        .map((item) => '$item')
        .toList(growable: false),
    slots: (json['slots'] as List? ?? const [])
        .whereType<Map>()
        .map((item) => ScheduleSlot.fromJson(Map<String, dynamic>.from(item)))
        .toList(growable: false),
    courses: (json['courses'] as List? ?? const [])
        .whereType<Map>()
        .map((item) => Course.fromJson(Map<String, dynamic>.from(item)))
        .toList(growable: false),
    notes: (json['notes'] as List? ?? const [])
        .map((item) => '$item')
        .toList(growable: false),
    fetchedAt:
        DateTime.tryParse('${json['fetchedAt'] ?? ''}') ?? DateTime.now(),
    currentWeekHint: (json['currentWeekHint'] as num?)?.toInt(),
    weekCount: (json['weekCount'] as num?)?.toInt() ?? 0,
  );
}

class SemesterCalendar {
  const SemesterCalendar(this.start);

  final DateTime start;

  int weekAt(DateTime date) => weekForDate(date, start);

  List<DateTime> dates(int week) {
    final monday = startOfWeek(start, week);
    return List.generate(7, (i) => shift(monday, i));
  }

  static DateTime shift(DateTime date, int days) =>
      DateTime(date.year, date.month, date.day + days);

  static DateTime inferStart(DateTime today, int week) =>
      shift(mondayOf(today), -7 * (week - 1));

  static String dateKey(DateTime date) =>
      date.toIso8601String().split('T').first;

  static DateTime? parseStart(Object? raw) {
    if (raw is! String || raw.length != 10) return null;
    final date = DateTime.tryParse(raw);
    if (date == null || dateKey(date) != raw || date.weekday != DateTime.monday) {
      return null;
    }
    return date;
  }

  /// Fall term starts around the first Monday on/after Sep 5, spring term
  /// around the first Monday on/after Feb 20. It can be calibrated from the timetable.
  static DateTime defaultStart(String semester) {
    final match = RegExp(r'^(\d{4})-(\d{4})-([12])$').firstMatch(semester);
    if (match == null) return mondayOf(DateTime.now());
    final year = int.parse(match.group(1)!);
    final term = match.group(3)!;
    final base = term == '1' ? DateTime(year, 9, 5) : DateTime(year + 1, 2, 20);
    return mondayOnOrAfter(base);
  }

  static DateTime mondayOf(DateTime date) {
    return shift(date, DateTime.monday - date.weekday);
  }

  static DateTime mondayOnOrAfter(DateTime date) =>
      shift(date, (DateTime.monday - date.weekday) % 7);

  static DateTime startOfWeek(DateTime semesterStart, int week) =>
      shift(mondayOf(semesterStart), (week - 1) * 7);

  static int weekForDate(DateTime date, DateTime semesterStart) {
    // Compare civil Mondays in UTC so daylight saving cannot shorten a week.
    DateTime civilMonday(DateTime d) =>
        DateTime.utc(d.year, d.month, d.day - d.weekday + 1);
    final days = civilMonday(date).difference(civilMonday(semesterStart)).inDays;
    return days ~/ 7 + 1;
  }
}

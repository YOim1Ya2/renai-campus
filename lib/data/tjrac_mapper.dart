import '../core/models/course.dart';
import '../core/models/schedule_data.dart';
import '../core/semester.dart';
import 'tjrac_models.dart';

/// Pure mapping from the official student timetable response to the retained
/// newclass schedule model. Field names come from the official timetable
/// script: kbList[].kcmc/xm/cdmc/xqj/jcs/jc/zcd/kch/kcbj.
abstract final class TjracMapper {
  static int? _asInt(Object? value) {
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value.trim());
    return null;
  }

  static String _text(Object? value) => value == null ? '' : '$value'.trim();

  static List<int> parseSections(Object? jcs, {Object? jc, Object? jcma, Object? jcmb}) {
    final result = <int>{};
    void addFromText(String raw) {
      final range = RegExp(r'(\d+)\s*[-~至]\s*(\d+)').firstMatch(raw);
      if (range != null) {
        final a = int.parse(range.group(1)!);
        final b = int.parse(range.group(2)!);
        for (var i = (a < b ? a : b); i <= (a > b ? a : b); i++) {
          result.add(i);
        }
        return;
      }
      for (final match in RegExp(r'\d+').allMatches(raw)) {
        result.add(int.parse(match.group(0)!));
      }
    }

    // jcs is the cell key and jc is the display label on some portal builds;
    // other builds have the full range in jcs only. The union is safest.
    addFromText(_text(jcs));
    addFromText(_text(jc));
    if (result.isEmpty) {
      final a = _asInt(jcma);
      final b = _asInt(jcmb ?? jcma);
      if (a != null && b != null) {
        for (var i = (a < b ? a : b); i <= (a > b ? a : b); i++) {
          result.add(i);
        }
      }
    }
    return result.where((i) => i >= 1 && i <= 12).toList()..sort();
  }

  static List<int> parseWeeks(Object? raw) {
    final text = _text(raw)
        .replaceAll('周', '')
        .replaceAll('第', '')
        .replaceAll('（', '(')
        .replaceAll('）', ')');
    final result = <int>{};
    for (final rawPart in text.split(RegExp(r'[,，、;；]+'))) {
      final odd = rawPart.contains('单');
      final even = rawPart.contains('双');
      final part = rawPart.replaceAll(RegExp(r'[单双()\s]'), '');
      final match = RegExp(r'^(\d+)(?:\s*[-~至]\s*(\d+))?').firstMatch(part);
      if (match == null) continue;
      final start = int.parse(match.group(1)!);
      final end = int.parse(match.group(2) ?? match.group(1)!);
      for (var i = (start < end ? start : end); i <= (start > end ? start : end); i++) {
        if (odd && i.isEven) continue;
        if (even && i.isOdd) continue;
        if (i >= 1 && i <= 60) result.add(i);
      }
    }
    return result.toList()..sort();
  }

  static ScheduleData toSchedule(
    Map<String, dynamic> raw, {
    required Semester term,
    required DateTime fetchedAt,
    List<ScheduleSlot> slots = const [],
  }) {
    final kbList = raw['kbList'];
    if (kbList is! List) throw const FormatException('kbList missing');
    final effectiveSlots = slots.isEmpty ? ScheduleSlot.fallback : slots;
    final courses = <Course>[];
    for (final entry in kbList.whereType<Map>()) {
      final item = Map<String, dynamic>.from(entry);
      final name = _text(item['kcmc']);
      if (name.isEmpty) continue;
      final day = _asInt(item['xqj']);
      final sections = parseSections(item['jcs'], jc: item['jc'], jcma: item['jcma'], jcmb: item['jcmb']);
      if (day == null || day < 1 || day > 7 || sections.isEmpty) continue;
      final zcd = _text(item['zcd']);
      courses.add(Course(
        name: name,
        teacher: _text(item['xm']).isNotEmpty ? _text(item['xm']) : _text(item['jsxm']),
        room: _text(item['cdmc']),
        day: day,
        sections: sections,
        weeks: parseWeeks(zcd),
        rawWeeks: zcd,
        rawPeriod: _text(item['jcs']).isNotEmpty ? _text(item['jcs']) : _text(item['jc']),
        flag: _text(item['kcbj']),
        timeLabel: _text(item['jcs']).isNotEmpty ? _text(item['jcs']) : _text(item['jc']),
        timeRange: ScheduleSlot.rangeFor(effectiveSlots, sections),
        note: _text(item['kch']),
      ));
    }
    courses.sort((a, b) {
      final d = a.day.compareTo(b.day);
      if (d != 0) return d;
      return (a.sections.firstOrNull ?? 0).compareTo(b.sections.firstOrNull ?? 0);
    });

    final notes = <String>[];
    final practice = raw['sjkList'];
    if (practice is List) {
      for (final entry in practice.whereType<Map>()) {
        final item = Map<String, dynamic>.from(entry);
        final title = _text(item['sjkcgs']).isNotEmpty ? _text(item['sjkcgs']) : _text(item['qtkcgs']);
        if (title.isEmpty) continue;
        // sjkList is a practical-course summary (no xqj/jcs/zcd), so it is
        // deliberately not placed onto the weekly grid.
        notes.add('实践教学：$title');
      }
    }
    var maxWeek = 0;
    for (final c in courses) {
      for (final w in c.weeks) {
        if (w > maxWeek) maxWeek = w;
      }
    }
    return ScheduleData(
      semester: term.key,
      timeModeId: 'renai',
      weekdays: ScheduleData.weekdayNames,
      slots: effectiveSlots,
      courses: List.unmodifiable(courses),
      notes: List.unmodifiable(notes),
      fetchedAt: fetchedAt,
      weekCount: maxWeek == 0 ? 20 : maxWeek,
    );
  }

  static List<GradeRecord> toGrades(Iterable<Map<String, dynamic>> items) =>
      items.map(GradeRecord.fromPortal).where((g) => g.courseName.isNotEmpty).toList(growable: false);

  static List<ExamRecord> toExams(Iterable<Map<String, dynamic>> items) =>
      items.map(ExamRecord.fromPortal).where((e) => e.name.isNotEmpty || e.courseName.isNotEmpty).toList(growable: false);
}

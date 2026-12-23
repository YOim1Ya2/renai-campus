import 'dart:convert';
import 'dart:math';

import 'models/course.dart';
import 'models/schedule_data.dart';

enum WeekFilter { all, odd, even }

List<int> selectWeeks(
  int first,
  int last,
  int max,
  WeekFilter filter,
  String explicit,
) {
  if (first < 1 || last > max || first > last) {
    throw const FormatException('请检查起止周次');
  }
  final weeks = <int>{};
  if (explicit.trim().isNotEmpty) {
    for (final part in explicit.trim().split(RegExp(r'[,，、\s]+'))) {
      final week = int.tryParse(part);
      if (week == null || week < first || week > last) {
        throw const FormatException('指定周次必须在起止周内');
      }
      weeks.add(week);
    }
  } else {
    for (int i = first; i <= last; i++) {
      weeks.add(i);
    }
  }
  final result =
      weeks
          .where(
            (w) =>
                filter == WeekFilter.all ||
                (filter == WeekFilter.odd ? w.isOdd : w.isEven),
          )
          .toList()
        ..sort();
  if (result.isEmpty) throw const FormatException('筛选后没有可用周次');
  return result;
}

bool applies(Course course, int week) =>
    course.weeks.isEmpty || course.weeks.contains(week);

bool overlaps(Course a, Course b) =>
    a.day == b.day &&
    a.sections.any(b.sections.contains) &&
    (a.weeks.isEmpty || b.weeks.isEmpty || a.weeks.any(b.weeks.contains));

void validateCourse(Course c, Iterable<int> slots, int max) {
  if (c.name.trim().isEmpty) throw const FormatException('请输入课程名');
  if (c.day < 1 || c.day > 7) throw const FormatException('星期应为 1 至 7');
  if (c.sections.isEmpty ||
      c.sections.any((s) => !slots.contains(s)) ||
      c.sections.first != c.startSection ||
      c.sections.last != c.endSection) {
    throw const FormatException('请检查起止节次');
  }
  if (c.weeks.any((w) => w < 1 || w > max)) {
    throw const FormatException('周次超出范围');
  }
}

// The portal mapper stores kch in note. Exclude derived labels and slot times.
String importKey(String term, Course c) => jsonEncode([
  term,
  c.note,
  c.name,
  c.teacher,
  c.room,
  c.day,
  [...c.sections]..sort(),
  [...c.weeks]..sort(),
  c.flag,
]);

class CourseEdit {
  CourseEdit(
    this.id,
    this.source, {
    this.series,
    this.hidden = false,
    Map<int, Course?> exceptions = const {},
  }) : exceptions = Map.unmodifiable(exceptions);

  factory CourseEdit.manual(Course course) {
    final random = Random.secure();
    return CourseEdit(
      'local-${base64Url.encode(List.generate(16, (_) => random.nextInt(256)))}',
      course,
    );
  }

  final String id;
  final Course source;
  final Course? series;
  final bool hidden;
  // Original week -> replacement. A null value hides just this occurrence.
  final Map<int, Course?> exceptions;
  bool get manual => id.startsWith('local-');
  Course get base => series ?? source;
  int get changes =>
      (series == null ? 0 : 1) + (hidden ? 1 : 0) + exceptions.length;

  CourseEdit once(int original, Course? replacement) {
    if (!applies(base, original) ||
        original < 1 ||
        (replacement != null && replacement.weeks.length != 1)) {
      throw const FormatException('单次调整需要一个有效周次');
    }
    return CourseEdit(
      id,
      source,
      series: series,
      hidden: hidden,
      exceptions: {...exceptions, original: replacement},
    );
  }

  CourseEdit restoreOnce(int original) => CourseEdit(
    id,
    source,
    series: series,
    hidden: hidden,
    exceptions: {...exceptions}..remove(original),
  );

  CourseEdit hide() => CourseEdit(
    id,
    source,
    series: series,
    hidden: true,
    exceptions: exceptions,
  );

  CourseEdit replace(Course value) => CourseEdit(
    id,
    source,
    series: value,
    exceptions: Map.fromEntries(
      exceptions.entries.where((e) => applies(value, e.key)),
    ),
  );

  CourseEdit relink(String term, Course target) => CourseEdit(
    importKey(term, target),
    target,
    series: series,
    hidden: hidden,
    exceptions: Map.fromEntries(
      exceptions.entries.where((e) => applies(series ?? target, e.key)),
    ),
  );

  Iterable<Course> project(int max) sync* {
    if (hidden) return;
    if (exceptions.isEmpty) {
      yield base.copyWith(editId: id);
      return;
    }
    final remaining = [
      for (var w = 1; w <= max; w++)
        if (applies(base, w) && !exceptions.containsKey(w)) w,
    ];
    // [] means every week, so never emit an exhausted series.
    if (remaining.isNotEmpty) yield base.copyWith(editId: id, weeks: remaining);
    for (final entry in exceptions.entries) {
      if (entry.value != null) {
        yield entry.value!.copyWith(editId: id, movedFromWeek: entry.key);
      }
    }
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'source': source.toJson(),
    'series': series?.toJson(),
    'hidden': hidden,
    'exceptions': {
      for (final e in exceptions.entries) '${e.key}': e.value?.toJson(),
    },
  };

  factory CourseEdit.read(Map<String, dynamic> json, String term) {
    Course read(Object? raw) {
      final map = raw as Map<String, dynamic>;
      if (map['weeks'] is! List ||
          map['sections'] is! List ||
          map['name'] is! String) {
        throw const FormatException();
      }
      final c = Course.fromJson(map);
      if (c.weeks.length != (map['weeks'] as List).length ||
          c.sections.length != (map['sections'] as List).length) {
        throw const FormatException();
      }
      validateCourse(c, List.generate(12, (i) => i + 1), 60);
      return c;
    }

    final source = read(json['source']);
    final id = json['id'] as String;
    if (!id.startsWith('local-') && id != importKey(term, source)) {
      throw const FormatException();
    }
    var edit = CourseEdit(
      id,
      source,
      series: json['series'] == null ? null : read(json['series']),
      hidden: json['hidden'] as bool,
    );
    for (final e in (json['exceptions'] as Map<String, dynamic>).entries) {
      final week = int.parse(e.key);
      if (week > 60) throw const FormatException();
      edit = edit.once(week, e.value == null ? null : read(e.value));
    }
    return edit;
  }
}

class CourseBook {
  CourseBook(this.term, this.raw, [Map<String, CourseEdit> edits = const {}])
    : edits = Map.unmodifiable(edits) {
    for (final course in raw.courses) {
      final id = importKey(term, course);
      _imports[id] = _imports.containsKey(id) ? null : course;
    }
  }
  final String term;
  final ScheduleData raw;
  final Map<String, CourseEdit> edits;
  // A null value marks a duplicate signature, which cannot own an edit.
  final _imports = <String, Course?>{};
  bool pending(CourseEdit edit) => !edit.manual && _imports[edit.id] == null;
  Iterable<Course> get targets => _imports.entries
      .where((e) => e.value != null && !edits.containsKey(e.key))
      .map((e) => e.value!);
  CourseEdit? lookup(Course course) {
    final id = course.editId.isEmpty ? importKey(term, course) : course.editId;
    if (_imports.containsKey(id) && _imports[id] == null) return null;
    final original = _imports[id];
    return edits[id] ?? (original == null ? null : CourseEdit(id, original));
  }

  factory CourseBook.load(String term, ScheduleData raw, Object? stored) {
    final edits = <String, CourseEdit>{};
    if (stored is String) {
      try {
        final list = jsonDecode(stored) as List;
        for (final row in list) {
          try {
            final edit = CourseEdit.read(row as Map<String, dynamic>, term);
            edits[edit.id] = edit;
          } catch (_) {
            /* Ignore only this damaged record. */
          }
        }
      } catch (_) {
        /* Always keep the imported schedule available. */
      }
    }
    return CourseBook(term, raw, edits);
  }

  String encode() => jsonEncode(edits.values.map((e) => e.toJson()).toList());

  CourseBook change(String id, CourseEdit? next) {
    final copy = {...edits}..remove(id);
    if (next != null && (next.manual || next.changes > 0)) {
      if (copy.containsKey(next.id) ||
          (!next.manual && next.id != id && pending(next))) {
        throw const FormatException('无法唯一关联排课');
      }
      copy[next.id] = next;
    }
    return CourseBook(term, raw, copy);
  }

  int get maxWeek {
    var count = raw.maxWeek;
    for (final edit in edits.values.where((e) => !pending(e))) {
      for (final c in [
        edit.base,
        ...edit.exceptions.values.whereType<Course>(),
      ]) {
        for (final w in c.weeks) {
          count = max(count, w);
        }
      }
      for (final w in edit.exceptions.keys) {
        count = max(count, w);
      }
    }
    return count;
  }

  List<Course> project() {
    final count = maxWeek;
    final result = <Course>[];
    for (final c in raw.courses) {
      final id = importKey(term, c);
      final edit = edits[id];
      if (_imports[id] == null) {
        result.add(c);
      } else if (edit == null) {
        result.add(c.copyWith(editId: id));
      } else {
        result.addAll(edit.project(count));
      }
    }
    for (final edit in edits.values.where((e) => e.manual)) {
      result.addAll(edit.project(count));
    }
    return result;
  }

  Set<String> conflicts(String id, int? original) {
    final courses = project();
    final names = <String>{};
    for (final c in courses) {
      if (c.editId != id || c.movedFromWeek != original) continue;
      for (final other in courses) {
        if (!identical(c, other) && overlaps(c, other)) names.add(other.name);
      }
    }
    return names;
  }
}

import '../../core/models/course.dart';

typedef CourseColors = ({int stripe, int darkStripe, int paper, int ink});

const coursePalette = <CourseColors>[
  // 钴蓝 Cobalt Blue
  (stripe: 0xFF2563EB, darkStripe: 0xFF60A5FA, paper: 0xFFE9EFFD, ink: 0xFF1C2F5A),
  // 翠绿 Emerald
  (stripe: 0xFF15803D, darkStripe: 0xFF34D399, paper: 0xFFE7F3EC, ink: 0xFF173A23),
  // 暖琥珀 Amber
  (stripe: 0xFFB45309, darkStripe: 0xFFFBBF24, paper: 0xFFF8EDE3, ink: 0xFF4A2B11),
  // 薰衣草紫 Lavender
  (stripe: 0xFF7C3AED, darkStripe: 0xFFA78BFA, paper: 0xFFF1EBFD, ink: 0xFF372359),
  // 珊瑚红 Coral Rose
  (stripe: 0xFFE11D48, darkStripe: 0xFFFB7185, paper: 0xFFFCE8EC, ink: 0xFF581926),
  // 青碧 Teal
  (stripe: 0xFF0F766E, darkStripe: 0xFF2DD4BF, paper: 0xFFE6F1F0, ink: 0xFF153632),
  // 赤陶橙 Terracotta
  (stripe: 0xFFC2410C, darkStripe: 0xFFFB923C, paper: 0xFFF9ECE6, ink: 0xFF4E2513),
  // 莓果紫 Berry Fuchsia
  (stripe: 0xFFA21CAF, darkStripe: 0xFFE879F9, paper: 0xFFF6E8F7, ink: 0xFF441847),
];

CourseColors colorsForCourse(String name) {
  // Keep the same mapping across launches and Dart runtimes.
  var hash = 0;
  for (final unit in name.trim().codeUnits) {
    hash = (hash * 31 + unit) & 0x7fffffff;
  }
  return coursePalette[hash % coursePalette.length];
}

class CourseBlock {
  const CourseBlock._(this.course, this.start, this.end, this.lane, this.lanes);

  static const rowHeight = 58.0;
  static const gap = 1.25;
  final Course course;
  final int start;
  final int end;
  final int lane;
  final int lanes;

  double topFor(double slotHeight) => (start - 1) * slotHeight + gap;
  double heightFor(double slotHeight) =>
      (end - start + 1) * slotHeight - 2 * gap;

  double get top => topFor(rowHeight);
  double get height => heightFor(rowHeight);

  /// Adjacent lessons use the whole column. Only overlapping lessons share it.
  static List<CourseBlock> layout(Iterable<Course> courses) {
    final result = <CourseBlock>[];
    for (var day = 1; day <= 7; day++) {
      final lessons =
          courses
              .where(
                (c) =>
                    c.day == day && c.endSection >= 1 && c.startSection <= 12,
              )
              .toList()
            ..sort((a, b) => a.startSection.compareTo(b.startSection));
      var i = 0;
      while (i < lessons.length) {
        final first = i;
        final ends = <int>[];
        final lanes = <int>[];
        var last = lessons[i].endSection;
        while (i < lessons.length && lessons[i].startSection <= last) {
          final c = lessons[i++];
          if (c.endSection > last) last = c.endSection;
          final free = ends.indexWhere((end) => end < c.startSection);
          if (free < 0) {
            lanes.add(ends.length);
            ends.add(c.endSection);
          } else {
            lanes.add(free);
            ends[free] = c.endSection;
          }
        }
        for (var j = first; j < i; j++) {
          final c = lessons[j];
          result.add(
            CourseBlock._(
              c,
              c.startSection.clamp(1, 12),
              c.endSection.clamp(1, 12),
              lanes[j - first],
              ends.length,
            ),
          );
        }
      }
    }
    return result;
  }
}

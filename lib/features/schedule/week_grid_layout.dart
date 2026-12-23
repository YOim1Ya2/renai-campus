import '../../core/models/course.dart';

typedef CourseColors = ({int stripe, int paper, int ink});

const coursePalette = <CourseColors>[
  (stripe: 0xFF9682AF, paper: 0xFFF0EBF5, ink: 0xFF504064),
  (stripe: 0xFF649C91, paper: 0xFFE3F0EB, ink: 0xFF274F48),
  (stripe: 0xFFD19C56, paper: 0xFFFAEEDB, ink: 0xFF704719),
  (stripe: 0xFFC77F84, paper: 0xFFF9E8E7, ink: 0xFF743C42),
  (stripe: 0xFF7796B7, paper: 0xFFE6EEF6, ink: 0xFF344F70),
  (stripe: 0xFF8B9F6A, paper: 0xFFECF0DF, ink: 0xFF44552B),
  (stripe: 0xFFB08467, paper: 0xFFF3E9E0, ink: 0xFF694632),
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
  static const gap = 1.5;
  final Course course;
  final int start;
  final int end;
  final int lane;
  final int lanes;

  double get top => (start - 1) * rowHeight + gap;
  double get height => (end - start + 1) * rowHeight - 2 * gap;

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

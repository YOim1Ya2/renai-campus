import 'package:flutter_test/flutter_test.dart';
import 'package:renai_campus/core/models/course.dart';
import 'package:renai_campus/features/schedule/week_grid_layout.dart';

Course lesson(List<int> sections, {int day = 1}) =>
    Course(name: '数学', day: day, sections: sections, weeks: const []);

void main() {
  test('single, double and long blocks leave a gap at both ends', () {
    for (final (sections, top, height) in [
      ([1], 1.25, 55.5),
      ([3, 4], 117.25, 113.5),
      (List.generate(8, (i) => i + 1), 1.25, 461.5),
      ([12], 639.25, 55.5),
    ]) {
      final block = CourseBlock.layout([lesson(sections)]).single;
      expect(block.top, top);
      expect(block.height, height);
    }
  });

  test('out-of-range blocks are ignored or clipped to periods 1–12', () {
    final blocks = CourseBlock.layout([
      lesson([]),
      lesson([-1, 0]),
      lesson([13]),
      lesson([2], day: 8),
      lesson([0, 1]),
      lesson([14, 11]),
    ]);
    expect(blocks.map((b) => (b.start, b.end)), [(1, 1), (11, 12)]);
    expect(blocks.last.top + blocks.last.height, 12 * 58 - 1.25);
  });

  test('overlapping blocks share width only within the conflict', () {
    final blocks = CourseBlock.layout([
      lesson([1, 2, 3]),
      lesson([2]),
      lesson([3]),
      lesson([4]),
      lesson([1], day: 2),
    ]);
    expect(blocks.map((b) => b.lanes), [2, 2, 2, 1, 1]);
    expect(blocks.map((b) => b.lane), [0, 1, 1, 0, 0]);
  });

  test('the course name alone selects a stable palette', () {
    expect(colorsForCourse(' 高等数学 '), colorsForCourse('高等数学'));
    expect({
      for (var i = 0; i < 16; i++) colorsForCourse('选修$i'),
    }, hasLength(8));
    expect(coursePalette, hasLength(8));
    expect(
      coursePalette.map((c) => c.darkStripe).toSet(),
      hasLength(8),
    );
  });
}

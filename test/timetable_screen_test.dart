import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:renai_campus/app.dart';
import 'package:renai_campus/core/app_state.dart';
import 'package:renai_campus/core/models/course.dart';
import 'package:renai_campus/core/models/schedule_data.dart';
import 'package:renai_campus/core/semester.dart';
import 'package:renai_campus/data/tjrac_models.dart';
import 'package:renai_campus/features/schedule/timetable_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _ScheduleState extends AppState {
  _ScheduleState(super.prefs)
    : super(clock: () => DateTime(2026, 9, 16, 9, 30));

  final refreshes = <Semester?>[];

  @override
  bool get hasSession => true;

  void show(Semester term, List<Course> courses, {bool dated = true}) {
    schedule = ScheduleData(
      semester: dated ? term.key : '',
      timeModeId: 'renai',
      weekdays: ScheduleData.weekdayNames,
      slots: slots,
      courses: courses,
      notes: const ['实践教学：不可见'],
      fetchedAt: now(),
      weekCount: 20,
    );
    scheduleMeta = CacheMeta(
      termKey: term.key,
      termLabel: term.label,
      allTerms: false,
      notice: null,
      fetchedAt: now(),
    );
    notifyListeners();
  }

  @override
  Future<void> refreshSchedule({Semester? term}) async {
    refreshes.add(term);
    show(term ?? defaultSemester, []);
  }
}

void main() {
  const lesson = Course(
    day: 3,
    name: '高等数学',
    sections: [3, 4],
    weeks: [2],
    teacher: '任课教师',
    room: '东楼201',
    rawWeeks: '第2周',
  );
  const nextLesson = Course(day: 4, name: '大学物理', sections: [1, 2], weeks: [3]);
  late _ScheduleState state;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    state = _ScheduleState(await SharedPreferences.getInstance());
    addTearDown(state.dispose);
  });

  Finder key(String value) => find.byKey(ValueKey(value));

  Future<void> tap(WidgetTester t, Finder target) async {
    await t.tap(target);
    await t.pumpAndSettle();
  }

  Future<void> render(
    WidgetTester t, {
    List<Course> lessons = const [lesson],
    double width = 390,
    double height = 760,
  }) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = Size(width, height);
    addTearDown(t.view.reset);
    state.show(state.defaultSemester, lessons);
    await t.pumpWidget(RenaiApp(state: state));
    await t.pumpAndSettle();
    await tap(t, find.text('课表'));
    expect(find.byType(TimetableScreen), findsOneWidget);
  }

  testWidgets(
    'seven equal columns, real dates and custom period times on a narrow phone',
    (t) async {
      state.slots = [
        const ScheduleSlot(label: '1', sections: [1], timeRange: '08:10-08:55'),
        ...state.slots.skip(1),
      ];
      await render(t, width: 320);
      for (var i = 0; i < 7; i++) {
        final header = key('weekday-${i + 1}');
        expect(
          find.descendant(of: header, matching: find.text('一二三四五六日'[i])),
          findsOneWidget,
        );
        expect(
          find.descendant(of: header, matching: find.text('${14 + i}')),
          findsOneWidget,
        );
        expect(t.getTopLeft(header).dx, closeTo(40 + 40 * i, 0.01));
      }
      expect(
        t
            .widget<Text>(
              find.descendant(
                of: key('schedule-today'),
                matching: find.byType(Text),
              ),
            )
            .data,
        '16',
      );
      expect(find.text('08:10'), findsOneWidget);
      expect(find.text('08:55'), findsOneWidget);
      expect(t.getSize(key('period-10')).height, 58);
      expect(key('period-11'), findsNothing);
      expect(find.textContaining('实践教学'), findsNothing);
      expect(state.schedule!.notes, isNotEmpty);
    },
  );

  testWidgets('course spans exact rows and opens full details', (t) async {
    await render(t);
    final name = find.text('高等数学');
    final tile = t.element(name).findAncestorWidgetOfExactType<Positioned>()!;
    expect(tile.top, 117.25);
    expect(tile.height, 113.5);
    expect(tile.left, closeTo(141.25, 0.01));
    expect(find.text('@东楼201'), findsOneWidget);
    await tap(t, name);
    expect(find.text('星期三 · 第3-4节 · 09:50-11:20'), findsOneWidget);
    for (final text in ['东楼201', '任课教师', '第2周']) {
      expect(find.text(text), findsOneWidget);
    }
  });

  testWidgets(
    'week buttons slide dates and lessons together in both directions',
    (t) async {
      await render(t, lessons: const [lesson, nextLesson]);
      final picker = key('schedule-week-picker');
      final controls = t.getRect(picker);
      final width = t.getSize(key('schedule-grid')).width;
      for (final forward in [true, false]) {
        final from = forward ? 2 : 3;
        final to = forward ? 3 : 2;
        final oldPage = key('schedule-page-$from');
        final newPage = key('schedule-page-$to');
        final button = key(
          forward ? 'schedule-next-week' : 'schedule-previous-week',
        );
        await t.tap(button);
        await t.pump();
        await t.pump(const Duration(milliseconds: 125));
        expect(find.text('第 $to 周'), findsOneWidget);
        expect(t.getRect(picker), controls);
        final progress = Curves.easeOutCubic.transform(.5);
        final distance = forward ? width : -width;
        expect(t.getTopLeft(oldPage).dx, closeTo(-distance * progress, .01));
        expect(
          t.getTopLeft(newPage).dx,
          closeTo(distance * (1 - progress), .01),
        );
        for (final page in [oldPage, newPage]) {
          final x = t.getTopLeft(page).dx;
          final monday = find.descendant(of: page, matching: key('weekday-1'));
          final grid = find.descendant(
            of: page,
            matching: key('schedule-grid'),
          );
          expect(t.getTopLeft(monday).dx, closeTo(x + 40, .01));
          expect(t.getTopLeft(grid).dx, closeTo(x, .01));
        }
        await t.pump(const Duration(milliseconds: 125));
        expect(t.getTopLeft(newPage).dx, closeTo(0, .01));
        await t.pumpAndSettle();
        expect(oldPage, findsNothing);
        expect(
          find.text(forward ? nextLesson.name : lesson.name),
          findsOneWidget,
        );
        expect(
          find.text(forward ? lesson.name : nextLesson.name),
          findsNothing,
        );
      }
      expect(state.refreshes, isEmpty);
    },
  );

  testWidgets('rapid taps retarget the moving grid without losing a week', (
    t,
  ) async {
    await render(
      t,
      lessons: const [
        lesson,
        Course(name: '线性代数', day: 2, sections: [2], weeks: [5]),
      ],
    );
    for (var week = 3; week <= 5; week++) {
      await t.tap(key('schedule-next-week'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 36));
      expect(find.text('第 $week 周'), findsOneWidget);
      expect(key('schedule-grid'), findsWidgets);
    }
    await t.pumpAndSettle();
    expect(key('schedule-grid'), findsOneWidget);
    expect(key('schedule-page-5'), findsOneWidget);
    expect(find.text('线性代数'), findsOneWidget);
    expect(t.getTopLeft(key('schedule-grid')).dx, 0);
    expect(state.refreshes, isEmpty);
  });

  testWidgets('date row follows the finger and a cancelled drag snaps back', (
    t,
  ) async {
    await render(t);
    final drag = await t.startGesture(t.getCenter(key('weekday-4')));
    await drag.moveBy(const Offset(-30, 0));
    await drag.moveBy(const Offset(-80, 0));
    await t.pump();
    expect(t.getTopLeft(key('schedule-page-2')).dx, lessThan(0));
    expect(t.getTopLeft(key('schedule-page-3')).dx, greaterThan(0));
    await drag.cancel();
    await t.pumpAndSettle();
    expect(find.text('第 2 周'), findsOneWidget);
    expect(t.getTopLeft(key('schedule-page-2')).dx, 0);
    expect(key('schedule-page-3'), findsNothing);
  });

  testWidgets('reduced motion switches the week in a single frame', (t) async {
    state.show(state.defaultSemester, [lesson, nextLesson]);
    await t.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: RenaiApp(state: state),
      ),
    );
    await tap(t, find.text('课表'));
    await t.tap(key('schedule-next-week'));
    await t.pump();
    expect(find.text('第 3 周'), findsOneWidget);
    expect(find.text(nextLesson.name), findsOneWidget);
    expect(find.text(lesson.name), findsNothing);
    expect(t.getTopLeft(key('schedule-page-3')).dx, 0);
  });

  testWidgets(
    'swipe changes local week, picker selects week, back-today mini pill only appears away',
    (t) async {
      await render(t);
      expect(find.text('第 2 周'), findsOneWidget);
      expect(key('timetable-back-today'), findsNothing);
      await t.drag(key('schedule-grid'), const Offset(-160, 0));
      await t.pumpAndSettle();
      expect(find.text('第 3 周'), findsOneWidget);
      expect(key('timetable-back-today'), findsOneWidget);
      expect(key('schedule-today'), findsNothing);
      expect(find.text('本周无排课'), findsOneWidget);
      await tap(t, key('schedule-week-picker'));
      expect(find.text('本周'), findsWidgets);
      expect(find.text('缓存于 2026-09-16 09:30'), findsOneWidget);
      await tap(t, key('schedule-week-1'));
      expect(find.text('第 1 周'), findsOneWidget);
      expect(key('timetable-back-today'), findsOneWidget);
      await t.drag(key('schedule-grid'), const Offset(160, 0));
      await t.pumpAndSettle();
      expect(find.text('第 1 周'), findsOneWidget);
      await tap(t, key('timetable-back-today'));
      expect(key('timetable-back-today'), findsNothing);
      expect(key('schedule-today'), findsOneWidget);
      expect(find.text('高等数学'), findsOneWidget);
      expect(state.refreshes, isEmpty);
    },
  );

  testWidgets(
    'switch semester, refresh selected term and return to current semester',
    (t) async {
      await render(t);
      final previous = state.defaultSemester.previous;
      await tap(t, key('schedule-week-picker'));
      await tap(t, key('schedule-term'));
      await tap(
        t,
        find.descendant(
          of: key('semester-year-wheel'),
          matching: find.text('${previous.xnm}-${previous.xnm + 1} 学年'),
        ),
      );
      await tap(
        t,
        find.descendant(
          of: key('semester-term-wheel'),
          matching: find.text(previous.isFirst ? '第1学期' : '第2学期'),
        ),
      );
      await tap(t, key('semester-wheel-done'));
      expect(state.refreshes, [previous]);
      expect(find.text(previous.label), findsOneWidget);
      expect(key('schedule-today'), findsNothing);
      expect(key('timetable-back-today'), findsOneWidget);
      expect(find.text('本周无排课'), findsOneWidget);
      await tap(t, key('refresh-课表'));
      await tap(t, key('timetable-back-today'));
      expect(state.refreshes, [previous, previous, null]);
      expect(find.text(state.defaultSemester.label), findsOneWidget);
      expect(find.text('第 2 周'), findsOneWidget);
      expect(key('timetable-back-today'), findsNothing);
    },
  );

  testWidgets('calendar crosses month boundaries and omits unavailable dates', (
    t,
  ) async {
    await render(t);
    await tap(t, key('schedule-week-picker'));
    await tap(t, key('schedule-week-4'));
    for (final (day, date) in [(1, '28'), (3, '30'), (4, '1'), (7, '4')]) {
      expect(
        find.descendant(of: key('weekday-$day'), matching: find.text(date)),
        findsOneWidget,
      );
    }
    expect(key('schedule-today'), findsNothing);
    state.show(state.defaultSemester, [], dated: false);
    await t.pumpAndSettle();
    await tap(t, key('timetable-back-today'));
    expect(
      find.descendant(of: key('weekday-3'), matching: key('schedule-today')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: key('weekday-3'), matching: find.byType(Text)),
      findsOneWidget,
    );
  });

  testWidgets('week header remains pinned and evening course clears the dock', (
    t,
  ) async {
    t.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    await render(
      t,
      width: 320,
      lessons: const [
        Course(
          name: '很长的跨专业选修课名称',
          day: 7,
          sections: [12],
          room: '南楼401',
          weeks: [],
        ),
      ],
    );
    final before = t.getTopLeft(key('weekday-7'));
    await t.drag(key('schedule-grid'), const Offset(0, -600));
    await t.pumpAndSettle();
    expect(t.getTopLeft(key('weekday-7')), before);
    expect(
      t.getBottomLeft(key('period-12')).dy,
      lessThanOrEqualTo(t.getBottomLeft(key('schedule-grid')).dy - 99),
    );
    expect(find.text('很长的跨专业选修课名称').hitTestable(), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets(
    'schedule renders cleanly in light and dark modes with compact single-row capsules',
    (t) async {
      await render(t, width: 360, lessons: const [lesson, nextLesson]);
      for (final dark in [false, true]) {
        await state.setDarkMode(dark);
        await t.pumpAndSettle();
        expect(find.byType(TimetableScreen), findsOneWidget);
        expect(key('schedule-previous-week'), findsOneWidget);
        expect(key('schedule-next-week'), findsOneWidget);
        expect(key('timetable-add-course'), findsOneWidget);
        expect(key('timetable-more'), findsOneWidget);
        expect(key('timetable-back-today'), findsNothing);
        expect(key('refresh-课表'), findsOneWidget);
        // Single-row compact capsules share the same vertical center.
        expect(
          t.getCenter(key('schedule-previous-week')).dy,
          closeTo(t.getCenter(key('timetable-add-course')).dy, 0.5),
        );
        expect(t.takeException(), isNull);
      }
      // Tapping + directly opens add course editor.
      await tap(t, key('timetable-add-course'));
      expect(find.text('添加课程'), findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      // Tapping ⋯ opens more options sheet with local edits.
      await tap(t, key('timetable-more'));
      expect(key('timetable-local-edits'), findsOneWidget);
      expect(find.text('暂无本地修改'), findsOneWidget);
      await tap(t, key('timetable-local-edits'));
      expect(find.text('本地修改'), findsOneWidget);
    },
  );

  testWidgets(
    'consecutive identical same-day courses merge into one continuous capsule and show merged details',
    (t) async {
      const morning = Course(
        day: 3,
        name: '建筑设计C',
        sections: [1, 2, 3, 4],
        weeks: [2],
        teacher: '王老师',
        room: '5教学楼403',
        rawWeeks: '第2周',
      );
      const afternoon = Course(
        day: 3,
        name: '建筑设计C',
        sections: [5, 6, 7, 8],
        weeks: [2],
        teacher: '王老师',
        room: '5教学楼403',
        rawWeeks: '第2周',
      );
      await render(t, lessons: const [morning, afternoon]);

      // Merged into a single visual tile spanning period 1 top to period 8 bottom.
      expect(find.text('建筑设计C'), findsOneWidget);
      expect(find.text('@5教学楼403'), findsOneWidget);
      final tile = t
          .element(find.text('建筑设计C'))
          .findAncestorWidgetOfExactType<Positioned>()!;
      expect(tile.top, closeTo(1.25, 0.01));
      expect(tile.height, closeTo(8 * 58.0 - 2.5, 0.01));

      // Tapping opens merged details with full period summary, time ranges, and segment switcher.
      await tap(t, find.text('建筑设计C'));
      expect(
        find.textContaining('星期三 · 第1-8节（第1-4节 + 第5-8节）'),
        findsOneWidget,
      );
      expect(find.textContaining('08:00-11:20 · 14:00-17:20'), findsOneWidget);
      expect(key('merged-segment-0'), findsOneWidget);
      expect(key('merged-segment-1'), findsOneWidget);
      await tap(t, key('merged-segment-1'));
      expect(find.text('编辑'), findsOneWidget);
      expect(find.text('删除'), findsOneWidget);
    },
  );

  testWidgets(
    'three consecutive identical segments merge into one continuous block',
    (t) async {
      await render(
        t,
        lessons: const [
          Course(
            day: 2,
            name: '综合设计实训',
            sections: [1, 2, 3, 4],
            weeks: [2],
            teacher: '李老师',
            room: '设计楼A201',
          ),
          Course(
            day: 2,
            name: '综合设计实训',
            sections: [5, 6, 7, 8],
            weeks: [2],
            teacher: '李老师',
            room: '设计楼A201',
          ),
          Course(
            day: 2,
            name: '综合设计实训',
            sections: [9, 10],
            weeks: [2],
            teacher: '李老师',
            room: '设计楼A201',
          ),
        ],
      );
      expect(find.text('综合设计实训'), findsOneWidget);
      final tile = t
          .element(find.text('综合设计实训'))
          .findAncestorWidgetOfExactType<Positioned>()!;
      expect(tile.top, closeTo(1.25, 0.01));
      expect(tile.height, closeTo(10 * 58.0 - 2.5, 0.01));
    },
  );

  testWidgets(
    'courses with different rooms, gaps, different teachers, or conflicts do not merge',
    (t) async {
      await render(
        t,
        lessons: const [
          // Different rooms on same day, consecutive -> must NOT merge.
          Course(
            day: 1,
            name: '建筑设计C',
            sections: [1, 2],
            weeks: [2],
            teacher: '王老师',
            room: '106',
          ),
          Course(
            day: 1,
            name: '建筑设计C',
            sections: [3, 4],
            weeks: [2],
            teacher: '王老师',
            room: '201',
          ),
          // Gap between 1-2 and 5-6 -> must NOT merge.
          Course(
            day: 2,
            name: '城市规划',
            sections: [1, 2],
            weeks: [2],
            teacher: '张老师',
            room: '301',
          ),
          Course(
            day: 2,
            name: '城市规划',
            sections: [5, 6],
            weeks: [2],
            teacher: '张老师',
            room: '301',
          ),
          // Different teacher -> must NOT merge.
          Course(
            day: 4,
            name: '结构力学',
            sections: [1, 2],
            weeks: [2],
            teacher: '赵老师',
            room: '401',
          ),
          Course(
            day: 4,
            name: '结构力学',
            sections: [3, 4],
            weeks: [2],
            teacher: '钱老师',
            room: '401',
          ),
          // Overlapping course at 2-3 prevents 1-2 from merging with 3-4.
          Course(
            day: 5,
            name: '工程制图',
            sections: [1, 2],
            weeks: [2],
            teacher: '孙老师',
            room: '501',
          ),
          Course(
            day: 5,
            name: '工程制图',
            sections: [3, 4],
            weeks: [2],
            teacher: '孙老师',
            room: '501',
          ),
          Course(
            day: 5,
            name: '选修冲突课',
            sections: [2, 3],
            weeks: [2],
            teacher: '周老师',
            room: '502',
          ),
        ],
      );
      expect(find.text('建筑设计C'), findsNWidgets(2));
      expect(find.text('城市规划'), findsNWidgets(2));
      expect(find.text('结构力学'), findsNWidgets(2));
      expect(find.text('工程制图'), findsNWidgets(2));
      expect(find.text('选修冲突课'), findsOneWidget);
    },
  );

  testWidgets(
    'full timetable renders without RenderFlex overflow at 1.35x text scale on 360x780',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(360, 780);
      addTearDown(t.view.reset);

      final fullWeekCourses = <Course>[
        for (var day = 1; day <= 7; day++) ...[
          Course(
            day: day,
            name: '数据结构与算法分析课程设计$day',
            sections: const [1, 2],
            weeks: const [2],
            room: '综合教学楼A区40$day',
          ),
          Course(
            day: day,
            name: '高等工程数学单节精讲$day',
            sections: const [3],
            weeks: const [2],
            room: '东楼20$day',
          ),
          Course(
            day: day,
            name: '计算机组成原理实验与上机$day',
            sections: const [5, 6],
            weeks: const [2],
            room: '信息楼机房30$day',
          ),
          Course(
            day: day,
            name: '大学英语听说与写作训练$day',
            sections: const [9, 10],
            weeks: const [2],
            room: '外语楼10$day',
          ),
        ],
      ];

      state.show(state.defaultSemester, fullWeekCourses);
      await t.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(360, 780),
            textScaler: TextScaler.linear(1.35),
          ),
          child: RenaiApp(state: state),
        ),
      );
      await t.pumpAndSettle();
      await tap(t, find.text('课表'));
      expect(find.byType(TimetableScreen), findsOneWidget);
      expect(key('weekday-7'), findsOneWidget);
      expect(t.takeException(), isNull);

      // Also verify away state with 本周 mini pill visible at 1.35x on 360px.
      await tap(t, key('schedule-next-week'));
      expect(key('timetable-back-today'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'current time line appears on today column within slot hours and hides off-hours',
    (t) async {
      // Unit check for slot bounds, in-class interpolation, and break boundary.
      expect(
        timetableCurrentTimeY(state.slots, DateTime(2026, 9, 16, 7, 30), 10),
        isNull,
      );
      expect(
        timetableCurrentTimeY(state.slots, DateTime(2026, 9, 16, 8, 50), 10),
        closeTo(58.0, 0.01),
      );
      expect(
        timetableCurrentTimeY(state.slots, DateTime(2026, 9, 16, 8, 47), 10),
        closeTo(58.0, 0.01),
      );
      expect(
        timetableCurrentTimeY(state.slots, DateTime(2026, 9, 16, 23, 0), 10),
        isNull,
      );

      // Clock is 2026-09-16 09:30 (inside slot 2: 08:50-09:35) on week 2.
      await render(t);
      expect(key('schedule-current-time-line'), findsOneWidget);

      // Switching to week 3 (not current week) hides the current time line.
      await tap(t, key('schedule-next-week'));
      expect(key('schedule-current-time-line'), findsNothing);
    },
  );

  testWidgets(
    'long-pressing a blank grid slot opens course editor prefilled with day, section, and week',
    (t) async {
      await render(t);
      final grid = key('schedule-blank-grid');
      final rect = t.getRect(grid);
      final dayWidth = rect.width / 7;
      // Target day 2 (Tuesday), section 2 (0-indexed: col=1, row=1).
      final target = Offset(
        rect.left + dayWidth * 1.5,
        rect.top + 58.0 * 1.5,
      );

      // Single tap must NOT open editor (guards against accidental taps while scrolling).
      await t.tapAt(target);
      await t.pumpAndSettle();
      expect(find.text('添加课程'), findsNothing);

      // Long press opens editor prefilled with 星期二, section 2, week 2.
      await t.longPressAt(target);
      await t.pumpAndSettle();
      expect(find.text('添加课程'), findsOneWidget);
      expect(find.text('星期二'), findsWidgets);
    },
  );
}

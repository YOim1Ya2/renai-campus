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
  }) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = Size(width, 760);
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
    expect(tile.top, 117.5);
    expect(tile.height, 113);
    expect(tile.left, closeTo(141.5, 0.01));
    expect(find.text('@东楼201'), findsOneWidget);
    await tap(t, name);
    expect(find.text('星期三 · 第3-4节 · 10:20-12:00'), findsOneWidget);
    for (final text in ['东楼201', '任课教师', '第2周']) {
      expect(find.text(text), findsOneWidget);
    }
  });

  testWidgets(
    'swipe changes local week, picker selects week, return does not fetch',
    (t) async {
      await render(t);
      expect(find.text('第 2 周'), findsOneWidget);
      await t.drag(key('schedule-grid'), const Offset(-160, 0));
      await t.pumpAndSettle();
      expect(find.text('第 3 周'), findsOneWidget);
      expect(key('schedule-today'), findsNothing);
      expect(find.text('本周无排课'), findsOneWidget);
      await tap(t, key('schedule-week-picker'));
      expect(find.text('本周'), findsOneWidget);
      expect(find.text('缓存于 2026-09-16 09:30'), findsOneWidget);
      await tap(t, key('schedule-week-1'));
      expect(find.text('第 1 周'), findsOneWidget);
      await t.drag(key('schedule-grid'), const Offset(160, 0));
      await t.pumpAndSettle();
      expect(find.text('第 1 周'), findsOneWidget);
      await tap(t, key('schedule-current-term'));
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
      await tap(t, find.text(previous.label).last);
      expect(state.refreshes, [previous]);
      expect(find.text(previous.label), findsOneWidget);
      expect(key('schedule-today'), findsNothing);
      expect(find.text('本周无排课'), findsOneWidget);
      await tap(t, key('refresh-课表'));
      await tap(t, key('schedule-current-term'));
      expect(state.refreshes, [previous, previous, null]);
      expect(find.text(state.defaultSemester.label), findsOneWidget);
      expect(find.text('第 2 周'), findsOneWidget);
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
    await tap(t, key('schedule-current-term'));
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
    await t.drag(key('schedule-grid'), const Offset(0, -500));
    await t.pumpAndSettle();
    expect(t.getTopLeft(key('weekday-7')), before);
    expect(
      t.getBottomLeft(key('period-12')).dy,
      lessThanOrEqualTo(t.getBottomLeft(key('schedule-grid')).dy - 99),
    );
    expect(find.text('很长的跨专业选修课名称').hitTestable(), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}

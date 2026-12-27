import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:renai_campus/app.dart';
import 'package:renai_campus/core/app_state.dart';
import 'package:renai_campus/core/models/course.dart';
import 'package:renai_campus/core/models/schedule_data.dart';
import 'package:renai_campus/core/semester.dart';
import 'package:renai_campus/core/widgets/widget_data.dart';
import 'package:renai_campus/data/tjrac_api.dart';
import 'package:renai_campus/data/tjrac_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeApi extends TjracApi {
  @override
  Future<Map<String, dynamic>> fetchSchedule(Semester term) async => {
    'kbList': [
      if (term.isSecond)
        {'kcmc': '回退课', 'xqj': '1', 'jcs': '1-2节', 'zcd': '1-18周'},
    ],
    'sjkList': [],
  };
}

class _FailedWrites extends Fake implements SharedPreferences {
  _FailedWrites(this.source);
  final SharedPreferences source;
  @override
  Object? get(String key) => source.get(key);
  @override
  Future<bool> setString(String key, String value) async => false;
  @override
  Future<bool> remove(String key) async => throw StateError('write failed');
  @override
  Future<void> reload() => source.reload();
}

class _Publisher extends WidgetPublisher {
  late Map<String, dynamic> last;

  @override
  Future<void> publishSchedule(
    ScheduleData? schedule, {
    required DateTime? semesterStart,
    required DateTime now,
  }) async {
    last = ScheduleWidgetData.build(
      schedule: schedule,
      semesterStart: semesterStart,
      now: now,
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const term = Semester(2026, 3);
  late DateTime now;
  late SharedPreferences prefs;
  late AppState state;
  late _Publisher publisher;
  AppState create() => AppState(prefs, clock: () => now, widgets: publisher);
  setUp(() async {
    now = DateTime(2026, 10, 11, 7);
    publisher = _Publisher();
    FlutterSecureStorage.setMockInitialValues({
      AppState.cookieKey: 'JSESSIONID=fake; route=test',
    });
    final data = ScheduleData(
      semester: term.key,
      timeModeId: '',
      weekdays: ScheduleData.weekdayNames,
      slots: [],
      courses: const [
        Course(name: '单周课', day: 7, sections: [1], weeks: [5, 7]),
        Course(name: '双周课', day: 7, sections: [1], weeks: [4, 6]),
        Course(name: '周一课', day: 1, sections: [2], weeks: [7]),
        Course(name: '每周课', day: 2, sections: [1], weeks: []),
      ],
      notes: [],
      fetchedAt: now,
      weekCount: 20,
    );
    final meta = CacheMeta(
      termKey: term.key,
      termLabel: term.label,
      allTerms: false,
      notice: null,
      fetchedAt: now,
    );
    SharedPreferences.setMockInitialValues({
      AppState.scheduleCacheKey: jsonEncode({
        'data': data.toJson(),
        'meta': meta.toJson(),
      }),
    });
    prefs = await SharedPreferences.getInstance();
    state = create();
    await state.load();
  });

  test('civil weeks cross years and DST, including dates before week one', () {
    final calendar = SemesterCalendar(DateTime(2026, 3, 2));
    expect(calendar.weekAt(DateTime(2026, 3, 9)), 2);
    expect(calendar.weekAt(DateTime(2026, 3, 1)), 0);
    expect(calendar.weekAt(DateTime(2026, 2, 22)), -1);
    expect(
      SemesterCalendar.inferStart(DateTime(2027, 1, 3), 2),
      DateTime(2026, 12, 21),
    );
    expect(calendar.dates(2).last, DateTime(2026, 3, 15));
  });

  test('restart, slots, session and reset preserve independent data', () async {
    final raw = prefs.getString(AppState.scheduleCacheKey);
    expect(await state.setCurrentWeek(term.key, 6), isTrue);
    expect(publisher.last['semesterStart'], '2026-08-31');
    expect(publisher.last['week'], 6);
    await state.updateSlot(1, '08:11', '08:56');
    expect(publisher.last['courses'][1]['time'], '08:11');
    expect(publisher.last['courses'][1]['weeks'], [4, 6]);
    expect(prefs.getString(AppState.scheduleCacheKey), raw);
    await state.clearSession();
    now = DateTime(2026, 10, 12);
    final reopened = create();
    await reopened.load();
    expect(reopened.currentWeek, 7);
    expect(reopened.lessonsOn(now)!.single.name, '周一课');
    await reopened.setCurrentWeek(term.key, null);
    expect(publisher.last['week'], 6);
    expect(publisher.last['semesterStart'], '2026-09-07');
    expect(reopened.slots.first.timeRange, '08:11-08:56');
    await prefs.setString(
      '${AppState.calibrationPrefix}${term.previous.key}',
      '2026-08-31',
    );
    await reopened.clearSession(clearCache: true);
    expect(
      prefs.getKeys().where((k) => k.startsWith(AppState.calibrationPrefix)),
      isEmpty,
    );
    expect(publisher.last, {'state': 'unsynced'});
  });

  test(
    'invalid local records fall back and out-of-term dates have no lessons',
    () async {
      final key = '${AppState.calibrationPrefix}${term.key}';
      for (final raw in ['2026-02-30', '2026-09-08', 'broken']) {
        await prefs.setString(key, raw);
        await state.load();
        expect(state.currentWeek, 5);
      }
      await prefs.setInt(key, 1);
      await state.load();
      expect(state.currentWeek, 5);
      expect(state.lessonsOn(DateTime(2026, 9, 1)), isEmpty);
      expect(state.lessonsOn(DateTime(2027, 2, 2)), isEmpty);
      expect(await state.setCurrentWeek(term.previous.key, 6), isFalse);
      expect(await state.setCurrentWeek(term.key, 21), isFalse);
      now = DateTime(2027, 2, 2);
      await state.setCurrentWeek(term.key, 6);
      expect(state.currentWeek, 6);
      expect(state.lessonsOn(now)!.single.name, '每周课');
    },
  );

  test(
    'fallback, manual switch, and background refresh use the served key',
    () async {
      await state.setCurrentWeek(term.key, 6);
      AppState worker() => AppState(
        prefs,
        clock: () => now,
        apiFactory: _FakeApi.new,
        widgets: publisher,
      );
      final sync = worker();
      await sync.load();
      await sync.refreshSchedule();
      expect(sync.selectedSemester, term.previous);
      expect(sync.calibratedStart, isNull);
      expect(await sync.setCurrentWeek(term.previous.key, 9), isTrue);
      await sync.refreshSchedule(term: term);
      expect(sync.currentWeek, 6);
      await sync.setCurrentWeek(term.key, null);
      final background = worker();
      await background.load();
      await background.refreshSchedule();
      expect(background.currentWeek, 9);
      expect(publisher.last['week'], 9);
      expect(publisher.last['courses'].single['name'], '回退课');
      await background.refreshSchedule(term: term);
      expect(background.currentWeek, 5);
    },
  );

  test(
    'failed calibration and failed reset retain the previous Monday',
    () async {
      await state.setCurrentWeek(term.key, 6);
      final failed =
          AppState(_FailedWrites(prefs), clock: () => now, widgets: publisher)
            ..schedule = state.schedule
            ..scheduleMeta = state.scheduleMeta;
      expect(await failed.setCurrentWeek(term.key, 7), isFalse);
      expect(await failed.setCurrentWeek(term.key, null), isFalse);
      expect(failed.currentWeek, 6);
      expect(publisher.last['week'], 6);
    },
  );

  Finder key(String name) => find.byKey(ValueKey(name));
  Future<void> tap(WidgetTester t, Finder target) async {
    await t.ensureVisible(target);
    await t.tap(target);
    await t.pumpAndSettle();
  }

  testWidgets(
    'today excludes both sides of the term while pages stay bounded',
    (t) async {
      now = DateTime(2026, 9, 1, 7);
      await t.pumpWidget(RenaiApp(state: state));
      await t.pumpAndSettle();
      for (final page in [1, 20]) {
        expect(find.textContaining('非教学周'), findsOneWidget);
        expect(find.text('今日与明日暂无课程安排'), findsOneWidget);
        await tap(t, find.text('课表'));
        expect(key('schedule-page-$page'), findsOneWidget);
        await tap(t, find.text('今日'));
        now = DateTime(2027, 2, 2, 7);
        await state.calendarTick();
        await t.pumpAndSettle();
      }
    },
  );

  testWidgets(
    'browsing week 12 then calibrating week 5 to 6 updates both tabs and widget',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(360, 800);
      addTearDown(t.view.reset);
      await t.pumpWidget(RenaiApp(state: state));
      await t.pumpAndSettle();
      expect(find.text('单周课'), findsWidgets);
      await tap(t, find.text('课表'));
      await tap(t, key('schedule-week-picker'));
      await tap(t, key('schedule-week-12'));
      expect(state.currentWeek, 5);
      expect(key('schedule-page-12'), findsOneWidget);
      await tap(t, key('schedule-week-picker'));
      await tap(t, find.text('校准当前周次'));
      expect(find.text('本周 2026-10-05 至 2026-10-11'), findsOneWidget);
      await tap(t, find.text('第 5 周').hitTestable());
      await tap(t, find.text('第 6 周').hitTestable());
      expect(find.textContaining('2026-08-31'), findsOneWidget);
      await tap(t, find.text('确认校准'));
      expect(key('schedule-page-6'), findsOneWidget);
      expect(
        find.descendant(of: key('weekday-7'), matching: key('schedule-today')),
        findsOneWidget,
      );
      expect(find.text('双周课'), findsOneWidget);
      expect(publisher.last['week'], 6);
      await tap(t, find.text('今日'));
      expect(find.textContaining('第 6 周'), findsOneWidget);
      expect(find.text('双周课'), findsWidgets);
      await tap(t, find.text('课表'));
      await tap(t, key('schedule-week-picker'));
      await tap(t, find.text('校准当前周次'));
      await tap(t, find.text('恢复默认周次'));
      await tap(t, find.text('确认恢复'));
      expect(key('schedule-page-5'), findsOneWidget);
    },
  );

  testWidgets('Sunday rollover and resume move the timetable to the new week', (
    t,
  ) async {
    now = DateTime(2026, 10, 11, 23, 59, 55);
    await state.setCurrentWeek(term.key, 6);
    await t.pumpWidget(RenaiApp(state: state));
    await t.pumpAndSettle();
    await tap(t, find.text('课表'));
    now = DateTime(2026, 10, 12);
    await t.pump(const Duration(seconds: 5));
    await t.pumpAndSettle();
    expect(key('schedule-page-7'), findsOneWidget);
    expect(find.text('周一课'), findsOneWidget);
    expect(publisher.last['week'], 7);
    final transition = t.binding.handleAppLifecycleStateChanged;
    transition(AppLifecycleState.inactive);
    transition(AppLifecycleState.hidden);
    transition(AppLifecycleState.paused);
    now = DateTime(2026, 10, 19);
    transition(AppLifecycleState.hidden);
    transition(AppLifecycleState.inactive);
    transition(AppLifecycleState.resumed);
    await t.pumpAndSettle();
    expect(key('schedule-page-8'), findsOneWidget);
  });
}

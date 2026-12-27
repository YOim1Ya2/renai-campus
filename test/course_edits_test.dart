import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:renai_campus/app.dart';
import 'package:renai_campus/core/app_state.dart';
import 'package:renai_campus/core/course_edits.dart';
import 'package:renai_campus/core/models/course.dart';
import 'package:renai_campus/core/models/schedule_data.dart';
import 'package:renai_campus/core/semester.dart';
import 'package:renai_campus/core/ui/warm_glass_sheet.dart';
import 'package:renai_campus/core/widgets/widget_data.dart';
import 'package:renai_campus/data/tjrac_api.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Portal extends TjracApi {
  List<Map<String, String>> rows = [];
  Completer<void>? wait;
  @override
  Future<Map<String, dynamic>> fetchSchedule(Semester term) async {
    await wait?.future;
    return {'kbList': rows, 'sjkList': []};
  }
}

class _Widget extends WidgetPublisher {
  late Map<String, dynamic> data;
  @override
  Future<void> publishSchedule(
    ScheduleData? schedule, {
    required DateTime? semesterStart,
    required DateTime now,
  }) async {
    data = ScheduleWidgetData.build(
      schedule: schedule,
      semesterStart: semesterStart,
      now: now,
    );
  }
}

class _Fail extends Fake implements SharedPreferences {
  _Fail(this.prefs);
  final SharedPreferences prefs;
  @override
  String? getString(String key) => prefs.getString(key);
  @override
  Object? get(String key) => prefs.get(key);
  @override
  Future<bool> setString(String key, String value) async => false;
  @override
  Future<bool> remove(String key) async => throw StateError('write failed');
  @override
  Future<void> reload() => prefs.reload();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const term = Semester(2026, 3);
  final date = DateTime(2026, 10, 5, 7);
  const row = {
    'kcmc': '数学',
    'kch': 'C1',
    'xm': '教师甲',
    'cdmc': '甲楼',
    'xqj': '1',
    'jcs': '1-2节',
    'zcd': '1-16周',
  };
  final other = {...row, 'kch': 'C2', 'cdmc': '乙楼'};
  const study = Course(name: '自习', day: 1, sections: [1], weeks: [5]);
  late _Portal api;
  late _Widget widget;
  late SharedPreferences prefs;
  late AppState state;
  AppState create([SharedPreferences? store]) => AppState(
    store ?? prefs,
    clock: () => date,
    apiFactory: () => api,
    widgets: widget,
  );
  Future<void> sync(
    List<Map<String, String>> rows, {
    Semester semester = term,
  }) async {
    api.rows = rows;
    await state.refreshSchedule(term: semester);
  }

  CourseBook book() => state.courseBook!;
  CourseEdit first() => book().lookup(state.schedule!.courses.first)!;
  Future<void> save(CourseEdit edit) async {
    final old = book();
    expect(await state.saveCourses(old, old.change(edit.id, edit)), isTrue);
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({
      AppState.cookieKey: 'JSESSIONID=fake; route=unit',
    });
    prefs = await SharedPreferences.getInstance();
    api = _Portal();
    widget = _Widget();
    state = create();
    await state.load();
  });

  test(
    'same name, equal periods, swapped response order and individual restore',
    () async {
      await sync([row, other]);
      final a = book().lookup(
        state.schedule!.courses.firstWhere((c) => c.note == 'C1'),
      )!;
      final b = book().lookup(
        state.schedule!.courses.firstWhere((c) => c.note == 'C2'),
      )!;
      await save(a.replace(a.source.copyWith(name: '分析')));
      await save(b.hide());
      await sync([other, row]);
      expect(state.schedule!.courses.single.name, '分析');
      expect(state.schedule!.courses.single.note, 'C1');
      expect(
        await state.saveCourses(book(), book().change(b.id, null)),
        isTrue,
      );
      expect(
        state.schedule!.courses.map((c) => c.name),
        unorderedEquals(['分析', '数学']),
      );
      expect(
        await state.saveCourses(book(), CourseBook(term.key, book().raw)),
        isTrue,
      );
      expect(state.schedule!.courses.map((c) => c.name), ['数学', '数学']);
    },
  );

  test(
    'move week 6 twice, keep neighbors and restore by original week',
    () async {
      await sync([row]);
      final a = first();
      await save(a.once(6, a.base.copyWith(day: 2, weeks: [8])));
      final moved = state.schedule!.courses.singleWhere((c) => c.day == 2);
      expect(moved.movedFromWeek, 6);
      await save(
        book()
            .lookup(moved)!
            .once(moved.movedFromWeek!, moved.copyWith(day: 3, weeks: [9])),
      );
      state = create();
      await state.load();
      expect(state.schedule!.coursesFor(week: 6), isEmpty);
      for (final w in [5, 7, 8]) {
        expect(state.schedule!.coursesFor(week: w).single.day, 1);
      }
      expect(state.schedule!.coursesFor(week: 9, day: 3), hasLength(1));
      final changed = first().replace(a.base.copyWith(weeks: [5, 6, 7]));
      expect(changed.exceptions.keys, [6]);
      expect(
        changed.replace(a.base.copyWith(weeks: [5, 7])).exceptions,
        isEmpty,
      );
      await save(first().hide());
      expect(state.schedule!.courses, isEmpty);
      expect(state.schedule!.maxWeek, 16);
      expect(widget.data['courses'], isEmpty);
      await save(changed.restoreOnce(6));
      expect(state.schedule!.coursesFor(week: 6).single.day, 1);
      expect(state.schedule!.coursesFor(week: 9), isEmpty);
    },
  );

  test(
    'missing and ambiguous matches leave new data intact until explicit relink',
    () async {
      await sync([row]);
      final edit = first().once(5, study.copyWith(day: 3));
      await save(edit);
      await sync([row, row]);
      expect(book().pending(edit), isTrue);
      expect(state.lessonsOn(date), hasLength(2));
      expect(book().lookup(state.schedule!.courses.first), isNull);
      expect(book().targets, isEmpty);
      await sync([
        {...row, 'cdmc': '新楼'},
      ]);
      expect(book().pending(edit), isTrue);
      expect(state.schedule!.courses.single.room, '新楼');
      final relink = edit.relink(term.key, book().targets.single);
      expect(
        await state.saveCourses(book(), book().change(edit.id, relink)),
        isTrue,
      );
      await state.refreshSchedule();
      expect(state.lessonsOn(date), isEmpty);
      expect(state.schedule!.coursesFor(week: 5).single.day, 3);
      await sync([row]);
      expect(book().pending(relink), isTrue);
      expect(
        await state.saveCourses(book(), book().change(relink.id, null)),
        isTrue,
      );
      expect(book().edits, isEmpty);
    },
  );

  test(
    'filtering, discrete sections, empty weeks and exact conflict intersection',
    () {
      expect(selectWeeks(1, 6, 16, WeekFilter.all, '1，3,6'), [1, 3, 6]);
      expect(selectWeeks(1, 6, 16, WeekFilter.even, ''), [2, 4, 6]);
      for (final range in [(2, 2), (0, 2), (7, 6), (1, 17)]) {
        expect(
          () => selectWeeks(range.$1, range.$2, 16, WeekFilter.odd, ''),
          throwsFormatException,
        );
      }
      expect(
        () => selectWeeks(1, 6, 16, WeekFilter.all, '1,8'),
        throwsFormatException,
      );
      for (final c in [
        study.copyWith(name: ' '),
        study.copyWith(day: 0),
        study.copyWith(day: 8),
        study.copyWith(sections: [2, 1]),
        study.copyWith(sections: [3]),
        study.copyWith(weeks: [0]),
      ]) {
        expect(() => validateCourse(c, [1, 2], 16), throwsFormatException);
      }
      expect(overlaps(study, study.copyWith(weeks: [])), isTrue);
      expect(overlaps(study, study.copyWith(day: 2)), isFalse);
      expect(overlaps(study, study.copyWith(weeks: [6])), isFalse);
      expect(overlaps(study, study.copyWith(sections: [2, 3])), isFalse);
      final every = CourseEdit.manual(study.copyWith(weeks: [])).once(1, null);
      expect(every.project(1), isEmpty);
      expect(every.project(3).single.weeks, [2, 3]);
    },
  );

  test('background refresh concurrent with local add, slots, restart and raw cache', () async {
    expect(state.courseBook, isNull);
    await sync([]);
    final background = create();
    await background.load();
    api.rows = [row];
    api.wait = Completer<void>();
    final running = background.refreshSchedule();
    final manual = CourseEdit.manual(study);
    await save(manual);
    await state.updateSlot(1, '07:55', '08:40');
    api.wait!.complete();
    await running;
    expect(widget.data['courses'], hasLength(2));
    expect(widget.data['courses'].last['time'], '07:55');
    await state.resumeCalendar();
    expect(state.lessonsOn(date), hasLength(2));
    final raw = prefs.getString(AppState.scheduleCacheKey)!;
    expect(jsonDecode(raw)['data']['courses'].single['name'], '数学');
    await state.resetSlots();
    expect(prefs.getString(AppState.scheduleCacheKey), raw);
    await state.clearSession();
    state = create();
    await state.load();
    expect(state.schedule!.courses.last.editId, manual.id);
    expect(state.schedule!.courses.last.timeRange, '08:20-09:05');
    expect(widget.data['courses'].last['time'], '08:20');
    expect(CourseEdit.manual(study).id, isNot(manual.id));
  });

  test(
    'fallback, term reset, calendar preservation and global clear',
    () async {
      await sync([]);
      await save(CourseEdit.manual(study));
      await state.refreshSchedule();
      expect(book().term, term.previous.key);
      expect(book().edits, isEmpty);
      await state.setCurrentWeek(term.previous.key, 6);
      await state.updateSlot(1, '08:10', '08:55');
      await save(CourseEdit.manual(study));
      expect(
        await state.saveCourses(book(), CourseBook(book().term, book().raw)),
        isTrue,
      );
      expect(state.currentWeek, 6);
      expect(state.slots.first.timeRange, '08:10-08:55');
      expect(widget.data['courses'], isEmpty);
      await sync([]);
      expect(state.schedule!.courses.single.name, '自习');
      await state.clearSession(clearCache: true);
      expect(
        prefs.getKeys().where((k) => k.startsWith(AppState.editsPrefix)),
        isEmpty,
      );
      expect(widget.data, {'state': 'unsynced'});
    },
  );

  test(
    'corrupt row, stale snapshot, failed write and failed reset preserve data',
    () async {
      await sync([row]);
      final stale = book();
      await save(CourseEdit.manual(study));
      expect(await state.saveCourses(stale, stale), isFalse);
      final key = '${AppState.editsPrefix}${term.key}';
      final rows = jsonDecode(prefs.getString(key)!) as List;
      await prefs.setString(key, jsonEncode([0, {}, ...rows]));
      state = create(_Fail(prefs));
      await state.load();
      expect(state.schedule!.courses, hasLength(2));
      expect(
        await state.saveCourses(
          book(),
          book().change(first().id, first().hide()),
        ),
        isFalse,
      );
      expect(
        await state.saveCourses(book(), CourseBook(term.key, book().raw)),
        isFalse,
      );
      expect(state.schedule!.courses, hasLength(2));
      expect(widget.data['courses'], hasLength(2));
      await prefs.setString(key, 'invalid');
      await state.load();
      expect(state.schedule!.courses.single.name, '数学');
    },
  );
  Finder key(String text) => find.byKey(ValueKey(text));
  Future<void> tap(WidgetTester t, Finder f) async {
    await t.ensureVisible(f);
    await t.tap(f);
    await t.pumpAndSettle();
  }

  Future<void> open(WidgetTester t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(360, 780);
    addTearDown(t.view.reset);
    await t.pumpWidget(RenaiApp(state: state));
    await t.pumpAndSettle();
    await tap(t, find.text('课表'));
  }

  testWidgets(
    'add with overlap, inspect both tiles, delete manual course and undo',
    (t) async {
      await sync([row]);
      await open(t);
      await tap(t, key('course-menu'));
      await tap(t, find.text('添加课程'));
      await tap(t, find.text('下一步'));
      expect(find.text('请输入课程名'), findsOneWidget);
      await t.enterText(key('field-课程名'), '自习');
      await tap(t, find.byTooltip('颜色 2'));
      await tap(t, find.text('下一步'));
      expect(find.textContaining('时间冲突'), findsOneWidget);
      expect(find.textContaining(term.label).last, findsOneWidget);
      await tap(t, find.text('仍然保存'));
      expect(state.schedule!.courses.last.colorValue, isNotNull);
      expect(state.lessonsOn(date), hasLength(2));
      await tap(t, find.text('数学'));
      expect(find.text('甲楼'), findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      await tap(t, find.text('自习'));
      await tap(t, find.text('删除'));
      await tap(t, find.text('确认'));
      expect(state.schedule!.courses, hasLength(1));
      await tap(t, find.text('撤销'));
      expect(state.schedule!.courses, hasLength(2));
    },
  );

  testWidgets(
    'editing room preserves discrete weeks and sections, reset preview counts',
    (t) async {
      await sync([
        {...row, 'zcd': '1,3,6周', 'jcs': '1,3节'},
      ]);
      await open(t);
      await tap(t, key('schedule-next-week'));
      await tap(t, find.text('数学'));
      await tap(t, find.text('编辑'));
      await tap(t, find.text('全部适用周'));
      await t.enterText(key('field-地点'), '实验室');
      await tap(t, find.text('下一步'));
      final result = state.schedule!.courses.single;
      expect(result.room, '实验室');
      expect(result.weeks, [1, 3, 6]);
      expect(result.sections, [1, 3]);
      await tap(t, key('course-menu'));
      await tap(t, find.text('本地修改'));
      await tap(t, find.text('恢复本学期课程'));
      expect(find.textContaining('移除 0 门手动课程，撤销 1 项修改'), findsOneWidget);
      await tap(t, find.text('确认'));
      expect(state.schedule!.courses.single.room, '甲楼');
    },
  );

  testWidgets(
    'only the browsed week is hidden, cancelling range change keeps it restorable',
    (t) async {
      await sync([row]);
      await open(t);
      await tap(t, key('schedule-next-week'));
      await tap(t, find.text('数学'));
      await tap(t, find.text('删除'));
      await tap(t, find.text('仅本次'));
      expect(find.textContaining('2026-10-12'), findsOneWidget);
      await tap(t, find.text('确认'));
      expect(state.schedule!.coursesFor(week: 6), isEmpty);
      expect(state.lessonsOn(date), hasLength(1));
      await tap(t, key('schedule-previous-week'));
      await tap(t, find.text('数学'));
      await tap(t, find.text('编辑'));
      await tap(t, find.text('全部适用周'));
      await t.enterText(key('field-指定周次（可选，如 1,3,6）'), '1,5');
      await tap(t, find.text('下一步'));
      expect(find.textContaining('将移除 1 次'), findsOneWidget);
      await tap(t, find.text('取消'));
      expect(state.schedule!.coursesFor(week: 7), hasLength(1));
      await tap(t, key('course-menu'));
      await tap(t, find.text('本地修改'));
      await tap(t, find.text('恢复本次'));
      await tap(t, find.text('确认'));
      expect(state.schedule!.coursesFor(week: 6), hasLength(1));
    },
  );

  testWidgets(
    'pending relink, restore hidden course, and failed write message',
    (t) async {
      await sync([row]);
      await save(first().hide());
      await sync([
        {...row, 'cdmc': '调课楼'},
      ]);
      await open(t);
      await tap(t, key('course-menu'));
      await tap(t, find.text('本地修改'));
      expect(find.textContaining('待确认'), findsOneWidget);
      await tap(t, find.text('重新关联'));
      await tap(t, find.textContaining('调课楼').last);
      await tap(t, find.text('确认'));
      expect(state.schedule!.courses, isEmpty);
      await tap(t, key('course-menu'));
      await tap(t, find.text('本地修改'));
      await tap(t, find.text('恢复整条'));
      await tap(t, find.text('确认'));
      expect(state.schedule!.courses.single.room, '调课楼');
      state = create(_Fail(prefs));
      await state.load();
      await t.pumpWidget(const SizedBox());
      await open(t);
      await tap(t, find.text('数学'));
      await tap(t, find.text('删除'));
      await tap(t, find.text('全部适用周'));
      await tap(t, find.text('确认'));
      expect(find.textContaining('课程未保存'), findsOneWidget);
      expect(state.schedule!.courses.single.room, '调课楼');
    },
  );

  test(
    'failed slot changes preserve the current local display and widget',
    () async {
      await sync([row]);
      await state.updateSlot(1, '07:50', '08:35');
      await save(CourseEdit.manual(study));
      state = create(_Fail(prefs));
      await state.load();
      expect(await state.updateSlot(1, '07:00', '07:45'), isFalse);
      expect(await state.resetSlots(), isFalse);
      expect(state.schedule!.courses.last.timeRange, '07:50-08:35');
      expect(widget.data['courses'].last['time'], '07:50');
    },
  );

  testWidgets('move the same occurrence twice through the editor and restore', (
    t,
  ) async {
    await sync([row]);
    await open(t);
    await tap(t, key('schedule-next-week'));
    Future<void> move(String name, String next, String day) async {
      await tap(t, find.text(name));
      await tap(t, find.text('编辑'));
      await tap(t, find.text('仅本次'));
      await t.enterText(key('field-课程名'), next);
      await tap(t, key('select-星期'));
      await tap(t, find.text(day).hitTestable().last);
      await tap(t, find.text('下一步'));
    }

    await move('数学', '调课甲', '星期二');
    expect(state.schedule!.coursesFor(week: 6).single.day, 2);
    await move('调课甲', '调课乙', '星期三');
    expect(state.schedule!.coursesFor(week: 6).single.day, 3);
    expect(state.schedule!.coursesFor(week: 5).single.name, '数学');
    await tap(t, find.text('调课乙'));
    await tap(t, find.text('恢复'));
    await tap(t, find.text('仅本次'));
    await tap(t, find.text('确认'));
    expect(state.schedule!.courses.single.name, '数学');
    expect(book().edits, isEmpty);
  });
  test(
    'resume keeps the open editor valid until the raw timetable changes',
    () async {
      await sync([row]);
      final original = book();
      await state.resumeCalendar();
      expect(book(), same(original));
      final worker = create();
      await worker.load();
      api.rows = [other];
      await worker.refreshSchedule();
      await state.resumeCalendar();
      expect(state.schedule!.courses.single.room, '乙楼');
      expect(await state.saveCourses(original, original), isFalse);
    },
  );

  testWidgets('add course editor keeps TextField focus across IME inset changes', (
    t,
  ) async {
    await sync([row]);
    await open(t);
    await tap(t, key('course-menu'));
    await tap(t, find.text('添加课程'));
    final fieldFinder = key('field-课程名');
    expect(fieldFinder, findsOneWidget);
    final fieldElement = t.element(fieldFinder);
    await t.tap(fieldFinder);
    await t.pump();
    final editable = t.state<EditableTextState>(
      find.descendant(of: fieldFinder, matching: find.byType(EditableText)),
    );
    expect(editable.widget.focusNode.hasFocus, isTrue);

    final sheetBottomInitial = t.getBottomLeft(find.byType(WarmGlassSheet)).dy;
    final titleFinder = find.text('添加课程');
    expect(titleFinder, findsOneWidget);
    expect(
      find.ancestor(
        of: titleFinder,
        matching: find.byType(SingleChildScrollView),
      ),
      findsNothing,
    );
    // Plan 2A: keyboard-locked course sheet skips full-screen real-time blur
    // on both backdrop and sheet surface to eliminate GPU jank during IME.
    expect(
      find.descendant(
        of: find.byType(WarmGlassBackdrop),
        matching: find.byType(BackdropFilter),
      ),
      findsNothing,
    );
    expect(
      find.descendant(
        of: find.byType(WarmGlassSheet),
        matching: find.byType(BackdropFilter),
      ),
      findsNothing,
    );
    final titleTopInitial = t.getTopLeft(titleFinder).dy;

    for (final bottom in [48.0, 180.0, 300.0, 0.0]) {
      t.view.viewInsets = FakeViewPadding(bottom: bottom);
      await t.pump();
      expect(t.element(fieldFinder), same(fieldElement));
      expect(editable.widget.focusNode.hasFocus, isTrue);
      expect(
        t.getBottomLeft(find.byType(WarmGlassSheet)).dy,
        closeTo(sheetBottomInitial, 0.1),
      );
      expect(t.getTopLeft(titleFinder).dy, closeTo(titleTopInitial, 0.1));
    }
    t.view.resetViewInsets();
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  });

  testWidgets(
    'non-conflicting add and edit save directly without dialog and support undo',
    (t) async {
      await sync([row]);
      await open(t);

      // Non-conflicting add saves directly with undo SnackBar.
      await tap(t, key('course-menu'));
      await tap(t, find.text('添加课程'));
      await t.enterText(key('field-课程名'), '音乐鉴赏');
      await tap(t, key('select-星期'));
      await tap(t, find.text('星期四').hitTestable().last);
      await tap(t, find.text('下一步'));
      expect(find.text('确认'), findsNothing);
      expect(state.schedule!.courses.any((c) => c.name == '音乐鉴赏'), isTrue);
      await tap(t, find.text('撤销'));
      expect(state.schedule!.courses.any((c) => c.name == '音乐鉴赏'), isFalse);

      // Non-conflicting edit saves directly and undo restores previous state.
      await tap(t, find.text('数学'));
      await tap(t, find.text('编辑'));
      await tap(t, find.text('全部适用周'));
      await t.enterText(key('field-地点'), '新教室');
      await tap(t, find.text('下一步'));
      expect(find.text('确认'), findsNothing);
      expect(state.schedule!.courses.single.room, '新教室');
      await tap(t, find.text('撤销'));
      expect(state.schedule!.courses.single.room, '甲楼');
    },
  );
}

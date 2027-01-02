import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:renai_campus/app.dart';
import 'package:renai_campus/features/exams/exam_screen.dart';
import 'package:renai_campus/core/app_state.dart';
import 'package:renai_campus/core/exam_reminders.dart';
import 'package:renai_campus/core/semester.dart';
import 'package:renai_campus/data/tjrac_api.dart';
import 'package:renai_campus/data/tjrac_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Api extends TjracApi {
  List<ExamRecord> items = [];
  int queries = 0;
  @override
  Future<List<Map<String, dynamic>>> fetchExams(Semester? term) async {
    queries++;
    return items.map((e) => e.toJson()).toList();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SharedPreferences prefs;
  late AppState state;
  late DateTime now;
  late _Api api;
  const term = Semester(2026, 3);
  AppState create() => AppState(prefs, clock: () => now, apiFactory: () => api);
  ExamRecord exam(String course, String time, {String room = '实验楼 301'}) =>
      ExamRecord(
        name: '综合测验',
        courseName: course,
        time: time,
        room: room,
        seat: '东门入场',
      );
  List<ExamRecord> list(int count) => [
    for (int i = 0; i < count; i++) exam('科目$i', '2026-12-${11 + i} 09:30'),
  ];
  Future<void> cache(List<ExamRecord> items, {Semester semester = term}) async {
    final meta = CacheMeta(
      termKey: semester.key,
      termLabel: semester.label,
      allTerms: false,
      notice: null,
      fetchedAt: now,
    );
    await prefs.setString(examCacheKey, encodeExamCache(items, meta));
    await state.load();
  }

  setUp(() async {
    now = DateTime(2026, 12, 10, 8);
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({
      AppState.cookieKey: 'JSESSIONID=demo; route=unit',
    });
    prefs = await SharedPreferences.getInstance();
    api = _Api();
    state = create();
    await state.load();
  });
  test('local civil days, strict future time, invalid records and original ordering', () {
    final start = DateTime(2026, 12, 11, 0, 1);
    expect(examDays(start, DateTime(2026, 12, 10, 23, 59)), 1);
    expect(examDays(start, DateTime(2026, 12, 11)), 0);
    expect(examStart('2026年12月11日（星期五）00：01-02：00'), start);
    for (final invalid in [
      '',
      '待定',
      '2026-12-11',
      '2026-02-30 10:00',
      '2026-12-11 24:00',
      '2026-12-12 12:60',
    ]) {
      expect(examStart(invalid), isNull);
    }
    final raw = [
      exam('晚', '2026-12-18 08:00'),
      exam('早', '2026-12-11 00:01'),
      exam('无效', '无'),
      exam('已开始', '2026-12-10 08:00'),
    ];
    final sorted = UpcomingExam.parse(raw);
    expect(ExamReminder.upcoming(sorted, null, now), isNull);
    expect(
      ExamReminder.upcoming(sorted, term.key, now)!.items.map((e) => e.title),
      ['早', '晚'],
    );
    expect(
      ExamReminder.upcoming(sorted, term.key, start)!.items.single.title,
      '晚',
    );
    expect(raw.first.courseName, '晚');
  });

  test('dismissal survives restart and session removal but separates date, source and nearest exam', () async {
    await cache(list(2));
    String key() => state.upcomingExams(now)!.key;
    final initial = key();
    await state.dismissExam(initial);
    await state.clearSession();
    state = create();
    await state.load();
    expect(state.wasDismissed(key()), isTrue);
    await cache(list(2).reversed.toList());
    expect(state.wasDismissed(key()), isTrue);
    await cache(list(2), semester: term.previous);
    expect(state.wasDismissed(key()), isFalse);
    await state.dismissExam(key());
    await cache([list(2).last]);
    expect(state.wasDismissed(key()), isFalse);
    await cache(list(2));
    expect(state.wasDismissed(key()), isTrue);
    now = DateTime(2026, 12, 11);
    expect(state.wasDismissed(key()), isFalse);
    await state.clearSession(clearCache: true);
    expect(prefs.containsKey(AppState.closedExamsKey), isFalse);
    expect(state.upcomingExams(now), isNull);
    expect(state.wasDismissed(initial), isFalse);
  });

  Finder key(String id) => find.byKey(ValueKey(id));
  final dots = key('exam-dots');
  Finder card(int index) => key('exam-card-$index');
  final cards = find.byWidgetPredicate(
    (w) =>
        w.key is ValueKey<String> &&
        (w.key as ValueKey<String>).value.startsWith('exam-card-'),
  );
  Future<void> render(
    WidgetTester t, {
    Size size = const Size(390, 820),
  }) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = size;
    addTearDown(t.view.reset);
    await t.pumpWidget(RenaiApp(state: state));
    await t.pumpAndSettle();
  }

  Future<void> tap(WidgetTester t, Finder target) async {
    await t.tap(target);
    await t.pumpAndSettle();
  }

  Future<void> resume(WidgetTester t) async {
    for (final status in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      t.binding.handleAppLifecycleStateChanged(status);
    }
    await t.pumpAndSettle();
  }

  Future<void> swipe(WidgetTester t, int index, {bool left = true}) async {
    await t.drag(card(index), Offset(left ? -125 : 125, 0));
    await t.pumpAndSettle();
  }

  void selected(WidgetTester t, int index) {
    expect(card(index).hitTestable(), findsOneWidget);
    expect(
      t.getCenter(card(index)).dx,
      closeTo(t.view.physicalSize.width / 2, .5),
    );
  }

  testWidgets(
    'empty, invalid, past, or day 8 do not show, day 7 includes later exams',
    (t) async {
      await render(t);
      expect(dots, findsNothing);
      await cache([
        exam('无效', '2026-12-10'),
        exam('过去', '2026-12-09 00:01'),
        exam('无', '未安排'),
      ]);
      await t.pumpAndSettle();
      expect(dots, findsNothing);
      expect(state.exams, hasLength(3));
      final late = exam('窗口外', '2026-12-18 09:30');
      await cache([late]);
      await t.pumpAndSettle();
      expect(dots, findsNothing);
      await cache([late, exam('', '2026-12-17 23:59')]);
      await t.pumpAndSettle();
      expect(find.bySemanticsLabel(RegExp('距最近考试 7 天')), findsOneWidget);
      await t.pump(const Duration(seconds: 30));
      expect(dots, findsOneWidget);
      await tap(t, dots);
      expect(cards, findsNWidgets(2));
      expect(
        find.descendant(of: card(0), matching: find.text('综合测验')),
        findsOneWidget,
      );
      await swipe(t, 0);
      selected(t, 1);
      expect(find.text('窗口外'), findsOneWidget);
      expect(api.queries, 0);
    },
  );

  testWidgets('midnight changes dots and an exact start removes the exam', (
    t,
  ) async {
    now = DateTime(2026, 12, 10, 23, 59);
    await cache([
      exam('早场', '2026-12-11 00:01'),
      exam('第二场', '2026-12-11 00:02'),
    ]);
    await render(t);
    expect(find.bySemanticsLabel(RegExp('距最近考试 1 天')), findsOneWidget);
    now = DateTime(2026, 12, 11);
    await t.pump(const Duration(minutes: 1));
    await t.pumpAndSettle();
    expect(find.bySemanticsLabel(RegExp('距最近考试 0 天')), findsOneWidget);
    await tap(t, dots);
    expect(
      find.descendant(of: card(0), matching: find.text('今天')),
      findsOneWidget,
    );
    now = DateTime(2026, 12, 11, 0, 1);
    await t.pump(const Duration(minutes: 1));
    await t.pumpAndSettle();
    expect(cards, findsOneWidget);
    expect(
      find.descendant(of: card(0), matching: find.text('第二场')),
      findsOneWidget,
    );
    now = DateTime(2026, 12, 11, 0, 2);
    await t.pump(const Duration(minutes: 1));
    await t.pumpAndSettle();
    expect(cards, findsNothing);
    expect(key('exam-dismiss'), findsNothing);
  });

  testWidgets(
    'settings persist across restart, trigger on day 3 and block day 4',
    (t) async {
      await state.configureReminder(false, 7);
      state = create();
      await cache([list(4).last]);
      await render(t);
      expect(dots, findsNothing);
      await tap(t, find.text('设置'));
      final toggle = key('exam-reminder-switch');
      await t.ensureVisible(toggle);
      await tap(t, toggle);
      expect(dots, findsOneWidget);
      await t.tapAt(const Offset(12, 40));
      await t.pumpAndSettle();
      await t.ensureVisible(find.text('提前 3 天'));
      await tap(t, find.text('提前 3 天'));
      expect(state.reminderDays, 3);
      final reopened = create();
      await reopened.load();
      expect(reopened.reminderDays, 3);
      expect(reopened.remindersEnabled, isTrue);
      await cache([exam('四天后', '2026-12-14 10:00')]);
      await t.pumpAndSettle();
      expect(dots, findsNothing);
      await cache([list(3).last]);
      await t.pumpAndSettle();
      expect(dots, findsOneWidget);
    },
  );

  testWidgets(
    'back and blank dismissal, resume and login return deduplicate, cache change reopens',
    (t) async {
      await cache(list(3));
      await render(t);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(dots, findsNothing);
      expect(find.text('明天'), findsOneWidget);
      await resume(t);
      expect(dots, findsNothing);
      await state.clearSession();
      await state.saveSessionCookies('JSESSIONID=demo; route=unit');
      await t.pumpAndSettle();
      expect(dots, findsNothing);
      api.items = list(3).skip(1).toList();
      await state.refreshExams(term: term);
      await t.pumpAndSettle();
      expect(dots, findsOneWidget);
      await t.tapAt(const Offset(15, 40));
      await t.pumpAndSettle();
      expect(dots, findsNothing);
      now = DateTime(2026, 12, 11, 8);
      await resume(t);
      expect(dots, findsOneWidget);
      expect(api.queries, 1);
    },
  );

  testWidgets(
    'side hit, focus, swipe, reopen and preserve selection after cache replacement',
    (t) async {
      await cache(list(5));
      await render(t);
      await tap(t, dots);
      expect(cards, findsNWidgets(5));
      selected(t, 0);
      final edge = t.getTopRight(card(0)) + const Offset(15, 52);
      await t.tapAt(edge);
      await t.pumpAndSettle();
      selected(t, 1);
      final height = t.getTopLeft(card(1)).dy;
      await tap(t, card(1));
      expect(t.getTopLeft(card(1)).dy, lessThan(height));
      await swipe(t, 1);
      selected(t, 2);
      expect(t.getTopLeft(card(2)).dy, lessThan(height));
      await tap(t, card(2));
      expect(t.getTopLeft(card(2)).dy, closeTo(height, .5));
      expect(dots, findsNothing);
      api.items = list(5).skip(1).toList();
      await state.refreshExams(term: term);
      await t.pumpAndSettle();
      selected(t, 1);
      expect(
        find.descendant(of: card(1), matching: find.text('科目2')),
        findsOneWidget,
      );
      expect(find.text('02 / 04'), findsOneWidget);
      await t.tapAt(const Offset(10, 10));
      await t.pumpAndSettle();
      expect(cards, findsNothing);
    },
  );

  testWidgets(
    'twelve exams on a small phone, large text, no wrap, no repeated layers',
    (t) async {
      t.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      final exams = list(12);
      exams[0] = exam(
        '复杂数据结构与算法设计综合实验课程考核',
        '2026-12-11 10:00',
        room: '新校区东侧综合教学楼第一阶梯教室',
      );
      await cache(exams);
      await render(t, size: const Size(320, 600));
      await tap(t, dots);
      await swipe(t, 0, left: false);
      selected(t, 0);
      expect(t.takeException(), isNull);
      for (var i = 0; i < 11; i++) {
        await swipe(t, i);
        selected(t, i + 1);
        expect(cards.evaluate().length, lessThanOrEqualTo(5));
      }
      await swipe(t, 11);
      selected(t, 11);
      expect(find.text('12 / 12'), findsOneWidget);
      await tap(t, card(11));
      t.view.physicalSize = const Size(640, 260);
      await t.pumpAndSettle();
      await swipe(t, 11, left: false);
      selected(t, 10);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'one exam, rapid taps, cancelled gesture, close during expansion',
    (t) async {
      await cache([exam('首场', '2026-12-11 07:30')]);
      await render(t, size: const Size(680, 300));
      await t.tap(dots);
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(cards, findsNothing);
      await cache([exam('另一场', '2026-12-11 12:00')]);
      await t.pumpAndSettle();
      await tap(t, dots);
      expect(cards, findsOneWidget);
      await swipe(t, 0);
      selected(t, 0);
      await t.tap(card(0));
      await t.pump(const Duration(milliseconds: 60));
      await t.tap(card(0));
      await t.pumpAndSettle();
      selected(t, 0);
      await cache(list(5));
      await t.pumpAndSettle();
      final gesture = await t.startGesture(t.getCenter(card(0)));
      await gesture.moveBy(const Offset(-80, 0));
      await t.pump();
      await gesture.cancel();
      await t.pumpAndSettle();
      selected(t, 0);
      await t.fling(card(0), const Offset(-90, 0), 900);
      await t.pump(const Duration(milliseconds: 60));
      await cache(list(1));
      await t.pumpAndSettle();
      selected(t, 0);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'reduced motion makes expansion, focus, swipe and close immediate',
    (t) async {
      t.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
      await cache(list(2));
      await render(t);
      await t.tap(dots);
      await t.pump();
      selected(t, 0);
      await t.tap(card(0));
      await t.pump();
      await t.drag(card(0), const Offset(-110, 0));
      await t.pump();
      selected(t, 1);
      await t.binding.handlePopRoute();
      await t.pump();
      expect(cards, findsNothing);
    },
  );

  testWidgets(
    'expiry and active sheets take priority until the shell is available',
    (t) async {
      await render(t);
      await tap(t, find.text('课表'));
      await tap(t, key('schedule-week-picker'));
      await cache(list(2));
      await t.pumpAndSettle();
      expect(find.text('学期与周次'), findsOneWidget);
      expect(dots, findsNothing);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(dots, findsOneWidget);
      state.sessionExpired = true;
      await state.calendarTick();
      await t.pumpAndSettle();
      expect(dots, findsNothing);
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('教务登录已过期，当前可继续离线查看课表'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('portal-expired-banner')),
        findsOneWidget,
      );
      await tap(t, find.byKey(const ValueKey('portal-expired-banner-close')));
      expect(state.sessionExpired, isFalse);
      expect(find.byKey(const ValueKey('portal-expired-banner')), findsNothing);
      expect(dots, findsOneWidget);
    },
  );

  testWidgets(
    'an open deck keeps later exams past the trigger window until empty',
    (t) async {
      now = DateTime(2026, 12, 10, 8, 0);
      await cache([
        exam('第一场', '2026-12-10 08:01'),
        exam('远期考试', '2026-12-24 09:00'),
      ]);
      await render(t);
      await tap(t, dots);
      now = DateTime(2026, 12, 10, 8, 1);
      await t.pump(const Duration(minutes: 1));
      await t.pumpAndSettle();
      expect(cards, findsOneWidget);
      expect(
        find.descendant(of: card(0), matching: find.text('远期考试')),
        findsOneWidget,
      );
      await cache([]);
      await t.pumpAndSettle();
      expect(cards, findsNothing);
      expect(key('exam-dismiss'), findsNothing);
    },
  );

  testWidgets(
    'cold launch honors day-one boundary and persisted close without any query',
    (t) async {
      expect(state.remindersEnabled, isTrue);
      expect(state.reminderDays, 7);
      await state.configureReminder(true, 1);
      await cache([list(2).last]);
      await render(t);
      expect(dots, findsNothing);
      await cache(list(2));
      await t.pumpAndSettle();
      expect(dots, findsOneWidget);
      await t.tapAt(const Offset(26, 22));
      await t.pumpAndSettle();
      await t.pumpWidget(const SizedBox());
      state = create();
      await state.load();
      await t.pumpWidget(RenaiApp(state: state));
      await t.pumpAndSettle();
      expect(dots, findsNothing);
      expect(api.queries, 0);
    },
  );

  test(
    'invalid seconds and corrupt preferences cannot create spurious reminders',
    () async {
      expect(examStart('2026-12-10 08:00:67'), isNull);
      expect(
        examStart('2026-12-10 08:00:20'),
        DateTime(2026, 12, 10, 8, 0, 20),
      );
      await prefs.setString(AppState.reminderKey, 'invalid');
      await prefs.setString(AppState.closedExamsKey, 'invalid');
      await prefs.setString(examCacheKey, 'invalid');
      await state.load();
      expect(state.upcomingExams(now), isNull);
      expect(state.remindersEnabled, isTrue);
      expect(state.reminderDays, 7);
      expect(await state.configureReminder(false, 2), isFalse);
      await cache(list(1));
      expect(state.upcomingExams(now)!.days, 1);
    },
  );

  testWidgets(
    'fan maps time range and room note and switches only beyond 36 pixels',
    (t) async {
      await cache([
        exam('数学', '2026-12-11 08:30-10:30'),
        exam('英语', '2026-12-12 10:30'),
      ]);
      await render(t);
      expect(t.getSize(dots), const Size(212, 212));
      await tap(t, dots);
      expect(t.getSize(card(0)), const Size(264, 216));
      for (final label in [
        '明天',
        '12月11日 08:30 – 10:30',
        '实验楼 301 · 考场说明：东门入场',
      ]) {
        expect(
          find.descendant(of: card(0), matching: find.text(label)),
          findsOneWidget,
        );
      }
      for (final distance in [36.0, 37.0]) {
        final gesture = await t.startGesture(t.getCenter(card(0)));
        await gesture.moveBy(Offset(-distance, 0));
        await gesture.up();
        await t.pumpAndSettle();
        selected(t, distance == 36 ? 0 : 1);
      }
    },
  );

  testWidgets('recent exams opens distant exams and campus opens list', (
    t,
  ) async {
    await cache(list(12).skip(8).toList());
    await render(t);
    expect(dots, findsNothing);
    await tap(t, find.text('9 天后'));
    await tap(t, dots);
    expect(cards, findsNWidgets(4));
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(prefs.containsKey(AppState.closedExamsKey), isFalse);
    await tap(t, find.text('校园'));
    await t.ensureVisible(key('open-exams'));
    await tap(t, key('open-exams'));
    expect(find.byType(ExamScreen), findsOneWidget);
  });

  testWidgets('manual reopening preserves automatic dismissal', (t) async {
    await cache(list(2));
    await render(t);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    final closed = prefs.getString(AppState.closedExamsKey);
    expect(closed, isNotNull);
    await tap(t, find.text('明天'));
    await tap(t, dots);
    expect(cards, findsNWidgets(2));
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    await resume(t);
    expect(dots, findsNothing);
    expect(prefs.getString(AppState.closedExamsKey), closed);
  });

  testWidgets('ended exams hide banner and pending exam falls back to list', (
    t,
  ) async {
    await cache([exam('过去', '2026-12-09 08:00')]);
    await render(t);
    expect(key('today-exam-banner'), findsNothing);

    await cache([exam('时间待定', '另行通知')]);
    await t.pumpAndSettle();
    await tap(t, key('today-exam-banner'));
    expect(find.byType(ExamScreen), findsOneWidget);
  });

  testWidgets('dot card shows subtle hint and view-all pill opens exam screen', (
    t,
  ) async {
    await cache(list(2));
    await render(t);
    expect(find.text('轻点查看'), findsOneWidget);
    await tap(t, dots);
    final viewAll = key('exam-view-all');
    expect(viewAll, findsOneWidget);
    expect(find.text('查看全部考试'), findsOneWidget);
    await tap(t, viewAll);
    expect(cards, findsNothing);
    expect(find.byType(ExamScreen), findsOneWidget);
  });
}

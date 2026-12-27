import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:renai_campus/app.dart';
import 'package:renai_campus/core/app_state.dart';
import 'package:renai_campus/core/models/course.dart';
import 'package:renai_campus/core/models/schedule_data.dart';
import 'package:renai_campus/core/ui/dot_matrix_loader.dart';
import 'package:renai_campus/core/semester.dart';
import 'package:renai_campus/core/ui/prism_liquid_dock.dart';
import 'package:renai_campus/data/tjrac_api.dart';
import 'package:renai_campus/data/tjrac_models.dart';
import 'package:renai_campus/features/campus/campus_screen.dart';
import 'package:renai_campus/features/exams/exam_screen.dart';
import 'package:renai_campus/features/grades/grades_screen.dart';
import 'package:renai_campus/features/schedule/timetable_screen.dart';
import 'package:renai_campus/features/schedule/today_screen.dart';
import 'package:renai_campus/theme/app_theme.dart';
import 'package:renai_campus/theme/palette.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _DashboardState extends AppState {
  _DashboardState(super.prefs, {required super.clock});

  final refreshLog = <String>[];
  Future<void> Function()? onRefreshSchedule;
  Future<void> Function()? onRefreshExams;

  @override
  bool get hasSession => true;

  void setBusy(bool value) {
    busy = value;
    notifyListeners();
  }

  @override
  Future<void> refreshSchedule({Semester? term}) async {
    refreshLog.add('schedule');
    busy = true;
    notifyListeners();
    try {
      await onRefreshSchedule?.call();
    } on ScheduleSessionExpiredException {
      sessionExpired = true;
      rethrow;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  @override
  Future<void> refreshExams({Semester? term}) async {
    refreshLog.add('exams');
    busy = true;
    notifyListeners();
    try {
      await onRefreshExams?.call();
    } on ScheduleSessionExpiredException {
      sessionExpired = true;
      rethrow;
    } finally {
      busy = false;
      notifyListeners();
    }
  }
}

const grid = {
  'today-timetable': '完整课表',
  'today-grades': '成绩查询',
  'today-water-code': '用水码',
  'today-express': '快递取件',
};

void main() {
  late AppState state;
  late DateTime now;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    now = DateTime(2026, 12, 22, 8, 19);
    state = _DashboardState(
      await SharedPreferences.getInstance(),
      clock: () => now,
    );
  });

  Future<void> render(WidgetTester tester, {double width = 420}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 1000);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(RenaiApp(state: state));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.ensureVisible(target);
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  void schedule({
    List<Course> courses = const [],
    List<String> notes = const [],
  }) {
    state.schedule = ScheduleData(
      semester: '2026-2027-1',
      timeModeId: 'renai',
      weekdays: ScheduleData.weekdayNames,
      slots: state.slots,
      courses: courses,
      notes: notes,
      fetchedAt: now,
    );
  }

  void exams(List<ExamRecord> items) {
    state.examMeta = CacheMeta(
      termKey: '2026-2027-1',
      termLabel: '第一学期',
      allTerms: false,
      notice: null,
      fetchedAt: now,
    );
    state.exams = items;
  }

  ExamRecord exam(String course, String time) => ExamRecord(
    name: '期末考试',
    courseName: course,
    time: time,
    room: '东楼 201',
    seat: '',
  );

  test('warm paper is the light default and saved palettes still resolve', () {
    expect(state.palette, AppPalette.warmPaper);
    expect(AppPalette.lookup('sky'), AppPalette.sky);
    final theme = AppTheme.light();
    expect(theme.scaffoldBackgroundColor, const Color(0xFFF6F5F0));
    expect(theme.cardTheme.color, const Color(0xFFFCFBF8));
    expect(theme.cardTheme.elevation, 0);
    expect(theme.colorScheme.outlineVariant, const Color(0xFFE5E2D9));
    expect(theme.colorScheme.primary, const Color(0xFF181816));
    expect(theme.textTheme.headlineSmall?.fontWeight, FontWeight.w700);
    final cardShape = theme.cardTheme.shape! as RoundedSuperellipseBorder;
    expect(cardShape.borderRadius, BorderRadius.circular(22));
  });

  testWidgets(
    'today header uses 32pt w700 title, compact subtitle, glass refresh and non-ShaderMask fades',
    (tester) async {
      await render(tester);
      final titleFinder = find.descendant(
        of: find.byType(TodayScreen),
        matching: find.text('今日'),
      );
      final titleWidget = tester.widget<Text>(titleFinder);
      expect(titleWidget.style?.fontSize, 32);
      expect(titleWidget.style?.fontWeight, FontWeight.w700);

      final subtitleFinder = find.text('12月22日 星期二');
      final subtitleWidget = tester.widget<Text>(subtitleFinder);
      expect(subtitleWidget.style?.fontSize, 13);
      expect(subtitleWidget.style?.fontWeight, FontWeight.w500);
      expect(subtitleWidget.style?.color, WarmPaper.inkSecondary);
      expect(
        subtitleWidget.style?.fontFeatures,
        contains(const FontFeature.tabularFigures()),
      );

      final titleRect = tester.getRect(titleFinder);
      final subtitleRect = tester.getRect(subtitleFinder);
      expect(subtitleRect.top - titleRect.bottom, closeTo(4.0, 0.5));

      final refresh = find.byKey(const ValueKey('refresh-今日'));
      expect(tester.getSize(refresh), const Size(48, 48));
      expect(find.byKey(const ValueKey('refresh-icon')), findsOneWidget);
      expect(find.byType(DotMatrixLoader), findsNothing);

      // Edge fades use lightweight IgnorePointer + LinearGradient, never ShaderMask.
      expect(find.byKey(const ValueKey('today-top-fade')), findsOneWidget);
      expect(find.byType(ShaderMask), findsNothing);

      final dashboard = state as _DashboardState;
      dashboard.setBusy(true);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 260));
      expect(find.byType(DotMatrixLoader), findsOneWidget);

      dashboard.setBusy(false);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 260));
      expect(find.byKey(const ValueKey('refresh-icon')), findsOneWidget);
      expect(find.byType(DotMatrixLoader), findsNothing);
    },
  );

  testWidgets('the empty dashboard offers both 易校园 shortcuts', (tester) async {
    await render(tester);
    expect(find.text('课表尚未同步'), findsOneWidget);
    expect(find.text('暂无考试安排'), findsOneWidget);
    expect(find.text('校园功能'), findsOneWidget);
    expect(find.text('登录教务'), findsNothing);
    expect(find.text('付款码'), findsOneWidget);
    expect(find.text('宿舍电费'), findsOneWidget);
  });

  testWidgets('four grid destinations reuse the tabs and secondary routes', (
    tester,
  ) async {
    await render(tester);
    final pages = {
      TodayDestination.timetable: find.byType(TimetableScreen),
      TodayDestination.grades: find.byType(GradesScreen),
      TodayDestination.express: find.byKey(const ValueKey('express-panel')),
    };
    expect(find.byKey(const ValueKey('today-exams')), findsNothing);
    Finder tile(TodayDestination page) =>
        find.byKey(ValueKey('today-${page.name}'));
    final positions = grid.keys
        .map((k) => tester.getTopLeft(find.byKey(ValueKey(k))))
        .toList();
    expect(positions[2].dx, positions[0].dx);
    expect(positions[2].dy, positions[3].dy);
    expect(positions[2].dy, greaterThan(positions[0].dy));
    expect(positions[2].dx, lessThan(positions[3].dx));
    expect(positions.map((p) => p.dx).toSet(), hasLength(2));
    expect(positions.map((p) => p.dy).toSet(), hasLength(2));
    expect(find.text('校园服务'), findsNothing);
    expect(find.text('应用设置'), findsNothing);
    expect(find.byKey(const ValueKey('express-handle')), findsNothing);
    expect(find.text('易校园'), findsNothing);
    expect(find.text('用水码'), findsOneWidget);
    expect(find.text('查看考试安排'), findsNothing);
    for (final entry in pages.entries) {
      await tap(tester, tile(entry.key));
      expect(entry.value, findsOneWidget);
      if (entry.key != TodayDestination.timetable) {
        expect(await tester.binding.handlePopRoute(), isTrue);
        await tester.pumpAndSettle();
      } else {
        await tap(tester, find.text('今日'));
      }
      expect(find.byType(TodayScreen), findsOneWidget);
    }
  });

  testWidgets('the two summaries open the full timetable and exam page', (
    tester,
  ) async {
    await render(tester);
    await tap(tester, find.text('下一节课'));
    expect(find.byType(TimetableScreen), findsOneWidget);
    await tap(tester, find.text('今日'));
    await tap(tester, find.text('近期考试'));
    expect(find.byType(ExamScreen), findsOneWidget);
  });

  testWidgets('custom periods update at the start and end of a lesson', (
    tester,
  ) async {
    state.slots = const [
      ScheduleSlot(label: '1', sections: [1], timeRange: '08:20-09:05'),
      ScheduleSlot(label: '2', sections: [2], timeRange: '09:15-09:55'),
    ];
    schedule(
      courses: const [
        Course(
          name: '高等数学',
          room: '西楼 305',
          day: 2,
          sections: [1, 2],
          weeks: [],
        ),
        Course(name: '明日课程', day: 3, sections: [1], weeks: []),
      ],
    );
    await render(tester);
    expect(find.text('下一节课'), findsOneWidget);
    expect(find.text('高等数学'), findsWidgets);
    expect(find.text('08:20-09:55'), findsOneWidget);
    expect(find.text('西楼 305'), findsOneWidget);
    expect(find.byKey(const ValueKey('today-courses-card')), findsOneWidget);
    expect(find.text('今日课程'), findsOneWidget);
    expect(find.byKey(const ValueKey('today-course-ongoing-dot')), findsNothing);
    expect(find.textContaining('今日共'), findsNothing);
    now = DateTime(2026, 12, 22, 8, 20);
    await tester.pump(const Duration(minutes: 1));
    expect(find.text('进行中'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('today-course-ongoing-dot')),
      findsOneWidget,
    );
    now = DateTime(2026, 12, 22, 9, 55);
    await tester.pump(const Duration(minutes: 1));
    expect(find.text('今日课程已结束'), findsOneWidget);
    expect(find.byKey(const ValueKey('today-courses-card')), findsNothing);
  });

  testWidgets('nearest future exam wins without sorting the shared list', (
    tester,
  ) async {
    final records = [
      exam('稍后考试', '2026-12-25 10:00-12:00'),
      exam('过期考试', '2026-12-22 08:00-10:00'),
      exam('无效日期', '2026-11-53 08:00'),
      exam('专业英语', '2026年12月23日（星期三）09：00-11：00'),
      exam('时间未知', '待安排'),
    ];
    exams(List.unmodifiable(records));
    await render(tester);
    expect(find.text('专业英语'), findsOneWidget);
    expect(find.text('明天'), findsOneWidget);
    expect(find.text('12-23 09:00'), findsOneWidget);
    expect(find.text('东楼 201'), findsOneWidget);
    expect(state.exams, orderedEquals(records));
    now = DateTime(2026, 12, 23);
    await tester.pump(const Duration(minutes: 1));
    expect(find.text('今天'), findsOneWidget);
    now = DateTime(2026, 12, 23, 9);
    await tester.pump(const Duration(minutes: 1));
    expect(find.text('2 天后'), findsOneWidget);
    expect(find.text('稍后考试'), findsOneWidget);
  });

  testWidgets('empty, past and unparseable records have distinct fallbacks', (
    tester,
  ) async {
    schedule(notes: ['  ', '实践教学： ']);
    exams([]);
    await render(tester);
    expect(find.text('今天没有课程'), findsOneWidget);
    expect(find.text('全天自由安排'), findsOneWidget);
    expect(find.text('暂无考试安排'), findsOneWidget);
    expect(find.byKey(const ValueKey('practice-banner-toggle')), findsNothing);
    exams([exam('已结束', '2026/12/21 14:00')]);
    await tester.pump(const Duration(minutes: 1));
    expect(find.text('近期无待考'), findsOneWidget);
    expect(find.text('已结束 1 门'), findsOneWidget);
    exams([exam('待定', '2026-02-30 09:30')]);
    await tester.pump(const Duration(minutes: 1));
    expect(find.text('待定'), findsOneWidget);
    expect(find.text('2026-02-30 09:30'), findsOneWidget);
  });

  for (final time in [
    '2027-01-06(08:30-10:30)',
    '2027-01-06 08:30-10:30',
    '2027/01/06 08:30',
    '2027年1月6日 08:30',
    '2027年1月6日（08：30）',
  ]) {
    testWidgets('exam start without metadata: $time', (tester) async {
      state.exams = [exam('晚场', '2027-01-06 10:00'), exam('早场', time)];
      await render(tester);
      expect(find.text('早场'), findsOneWidget);
      expect(find.text('15 天后'), findsOneWidget);
      expect(find.text('01-06 08:30'), findsOneWidget);
    });
  }

  testWidgets('unpublished times preserve the first pending record', (
    tester,
  ) async {
    exams([exam('过去', '2026-01-01 09:00'), exam('大学英语', '另行通知')]);
    await render(tester);
    expect(find.text('大学英语'), findsOneWidget);
    expect(find.text('另行通知'), findsOneWidget);
    expect(find.text('东楼 201'), findsOneWidget);
    exams([exam('大学英语', '')]);
    await tester.pump(const Duration(minutes: 1));
    expect(find.text('东楼 201'), findsOneWidget);
    expect(find.textContaining('时间待公布'), findsNothing);
    exams([ExamRecord(name: '', courseName: '', time: '', room: '', seat: '')]);
    await tester.pump(const Duration(minutes: 1));
    expect(find.text('共 1 门考试'), findsOneWidget);
    expect(find.text('时间待公布 · 共 1 门'), findsOneWidget);
  });

  testWidgets('today hides practice notes and campus shows only term labels', (
    tester,
  ) async {
    schedule(notes: ['实践教学：金工实习']);
    exams([exam('英语', '待定')]);
    await render(tester);
    expect(find.textContaining('实践教学'), findsNothing);
    expect(state.schedule!.notes, ['实践教学：金工实习']);
    await tap(tester, find.text('校园'));
    expect(find.byType(CampusScreen), findsOneWidget);
    expect(find.text('第一学期'), findsOneWidget);
    expect(find.text(state.defaultSemester.label), findsOneWidget);
    expect(find.text('付款码'), findsOneWidget);
    expect(find.text('宿舍电费'), findsOneWidget);
    expect(find.byKey(const ValueKey('campus-water-code')), findsOneWidget);
    expect(find.byKey(const ValueKey('campus-express')), findsOneWidget);
    for (final text in ['常用服务入口', '缓存', '易校园', '只读']) {
      expect(find.textContaining(text), findsNothing);
    }
    await tap(tester, find.byKey(const ValueKey('campus-express')));
    expect(find.byKey(const ValueKey('express-panel')), findsOneWidget);
  });

  testWidgets('exam countdown uses distinct amber (>7d) and orange (<=7d) badges', (
    tester,
  ) async {
    exams([exam('英语', '2026-12-30 09:00')]);
    await render(tester);
    final distantBadge = find.text('8 天后');
    expect(distantBadge, findsOneWidget);
    expect(tester.widget<Text>(distantBadge).style?.color, const Color(0xFF8C5E2A));
    expect(
      tester.widget<Text>(distantBadge).style?.fontFeatures,
      contains(const FontFeature.tabularFigures()),
    );
    now = DateTime(2026, 12, 23);
    await tester.pump(const Duration(minutes: 1));
    final urgentBadge = find.text('7 天后');
    expect(urgentBadge, findsOneWidget);
    expect(tester.widget<Text>(urgentBadge).style?.color, WarmPaper.exam);
    final time = tester.widget<Text>(find.text('12-30 09:00'));
    expect(time.maxLines, 1);
    expect(time.overflow, TextOverflow.ellipsis);
  });

  testWidgets('empty lesson card shows next upcoming lesson hint and campus grid drops chevrons', (
    tester,
  ) async {
    state.slots = const [
      ScheduleSlot(label: '1', sections: [1], timeRange: '08:20-09:05'),
    ];
    schedule(
      courses: const [
        Course(name: '周三早课', day: 3, sections: [1], weeks: []),
      ],
    );
    await render(tester);
    expect(find.text('今天没有课程'), findsOneWidget);
    expect(find.text('下节：周三 08:20'), findsOneWidget);

    // Campus grid tiles drop redundant chevron_right_rounded icons.
    for (final key in grid.keys) {
      expect(
        find.descendant(
          of: find.byKey(ValueKey(key)),
          matching: find.byIcon(Icons.chevron_right_rounded),
        ),
        findsNothing,
      );
    }
    // Shortcuts use unified circular badges without subtitles.
    expect(find.byIcon(Icons.qr_code_rounded), findsOneWidget);
    expect(find.byIcon(Icons.bolt_rounded), findsOneWidget);
    // Content cards never wrap BackdropFilter.
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('today-timetable')),
        matching: find.byType(BackdropFilter),
      ),
      findsNothing,
    );
  });

  for (final width in [320.0, 360.0, 390.0]) {
    for (final scale in [1.0, 1.3, 1.5]) {
      testWidgets('grid fits at $width / $scale with system inset', (
        tester,
      ) async {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        tester.view.padding = const FakeViewPadding(bottom: 28);
        addTearDown(tester.view.resetPadding);
        await render(tester, width: width);
        tester.view.physicalSize = Size(width, 480);
        await tester.pumpAndSettle();
        await tester.drag(find.text('付款码'), const Offset(0, -900));
        await tester.pumpAndSettle();
        final dock = tester.getRect(find.byType(PrismLiquidDock));
        for (final item in grid.entries) {
          final tile = find.byKey(ValueKey(item.key));
          final label = find.descendant(
            of: tile,
            matching: find.text(item.value),
          );
          final paragraph = tester.renderObject<RenderParagraph>(label);
          expect(paragraph.didExceedMaxLines, isFalse);
          final bounds = tester.getRect(tile);
          final text = tester.getRect(label);
          expect(bounds.contains(text.topLeft), isTrue);
          expect(bounds.contains(text.bottomRight), isTrue);
          expect(bounds.bottom, lessThanOrEqualTo(dock.top - 11.9));
          expect(
            tile.hitTestable(at: const Alignment(-.85, -.75)),
            findsOneWidget,
          );
          expect(
            tile.hitTestable(at: const Alignment(.85, .75)),
            findsOneWidget,
          );
        }
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets(
    'drag cancels press, tap fires once and reduced motion skips scaling',
    (tester) async {
      final opened = <TodayDestination>[];
      Future<void> show(bool reduced) async {
        await tester.pumpWidget(
          WidgetsApp(
            color: const Color(0xFFFFFFFF),
            pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
              settings: settings,
              pageBuilder: (context, animation, secondaryAnimation) =>
                  builder(context),
            ),
            home: MediaQuery(
              data: MediaQueryData(disableAnimations: reduced),
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: TodayScreen(
                  state: state,
                  active: true,
                  onOpen: opened.add,
                ),
              ),
            ),
          ),
        );
      }

      await show(false);
      final tile = find.byKey(const ValueKey('today-grades'));
      await tester.ensureVisible(tile);
      final scale = find.ancestor(
        of: tile,
        matching: find.byType(AnimatedScale),
      );
      final gesture = await tester.startGesture(tester.getCenter(tile));
      await tester.pump(const Duration(milliseconds: 120));
      expect(tester.widget<AnimatedScale>(scale).scale, .97);
      await gesture.moveBy(const Offset(0, -80));
      await gesture.up();
      await tester.pumpAndSettle();
      expect(tester.widget<AnimatedScale>(scale).scale, 1);
      expect(opened, isEmpty);
      await tap(tester, tile);
      expect(opened, [TodayDestination.grades]);
      await show(true);
      expect(scale, findsNothing);
    },
  );

  testWidgets('small screens and scaled text keep long summaries scrollable', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    exams([exam('计算机科学与技术专业综合实验课程期末考试', '2026-12-22 13:30')]);
    await render(tester, width: 320);
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.byKey(const ValueKey('today-express')));
    await tester.pumpAndSettle();
    expect(find.text('快递取件').hitTestable(), findsOneWidget);
  });

  testWidgets('today refresh updates schedule then exams serially', (
    tester,
  ) async {
    final dashboard = state as _DashboardState;
    dashboard.onRefreshSchedule = () async => schedule(
      courses: const [
        Course(name: '大学物理', day: 2, sections: [1, 2], weeks: []),
      ],
    );
    dashboard.onRefreshExams = () async => exams([
      exam('线性代数', '2026-12-26 09:00'),
    ]);
    await render(tester);
    await tap(tester, find.byKey(const ValueKey('refresh-今日')));
    expect(dashboard.refreshLog, ['schedule', 'exams']);
    expect(find.text('大学物理'), findsWidgets);
    expect(find.text('线性代数'), findsOneWidget);
    expect(find.text('今日课表与考试已刷新'), findsOneWidget);
  });

  testWidgets(
    'today refresh keeps schedule update and reports error when exams fail',
    (tester) async {
      final dashboard = state as _DashboardState;
      dashboard.onRefreshSchedule = () async => schedule(
        courses: const [
          Course(name: '离散数学', day: 2, sections: [1, 2], weeks: []),
        ],
      );
      dashboard.onRefreshExams = () async {
        throw const ScheduleNetworkException('网络连接失败');
      };
      await render(tester);
      await tap(tester, find.byKey(const ValueKey('refresh-今日')));
      expect(dashboard.refreshLog, ['schedule', 'exams']);
      expect(find.text('离散数学'), findsWidgets);
      expect(find.text('课表已刷新，但考试刷新失败：网络连接失败'), findsOneWidget);
      expect(find.text('今日课表与考试已刷新'), findsNothing);
    },
  );

  testWidgets(
    'today refresh stops before exams when schedule refresh reports session expiry',
    (tester) async {
      final dashboard = state as _DashboardState;
      dashboard.onRefreshSchedule = () async {
        throw const ScheduleSessionExpiredException();
      };
      await render(tester);
      await tester.tap(find.byKey(const ValueKey('refresh-今日')));
      await tester.pumpAndSettle();
      expect(dashboard.refreshLog, ['schedule']);
      expect(dashboard.sessionExpired, isTrue);
      expect(find.text('今日课表与考试已刷新'), findsNothing);
    },
  );

  testWidgets('today courses card orders remaining lessons and opens timetable', (
    tester,
  ) async {
    schedule(
      courses: const [
        Course(name: '大学体育', room: '操场', day: 2, sections: [5, 6], weeks: []),
        Course(name: '高等数学', room: '西楼305', day: 2, sections: [1, 2], weeks: []),
      ],
    );
    await render(tester);
    final card = find.byKey(const ValueKey('today-courses-card'));
    expect(card, findsOneWidget);
    final firstY = tester
        .getTopLeft(find.descendant(of: card, matching: find.text('高等数学')))
        .dy;
    final secondY = tester
        .getTopLeft(find.descendant(of: card, matching: find.text('大学体育')))
        .dy;
    expect(firstY, lessThan(secondY));

    await tap(
      tester,
      find.descendant(of: card, matching: find.text('大学体育')),
    );
    expect(find.byType(TimetableScreen), findsOneWidget);
  });

  testWidgets('pull-to-refresh on TodayScreen triggers serial refresh', (
    tester,
  ) async {
    final dashboard = state as _DashboardState;
    dashboard.onRefreshSchedule = () async => schedule(courses: const []);
    dashboard.onRefreshExams = () async => exams(const []);
    await render(tester);

    final scrollable = find
        .descendant(
          of: find.byType(TodayScreen),
          matching: find.byType(Scrollable),
        )
        .first;
    final gesture = await tester.startGesture(tester.getCenter(scrollable));
    for (var i = 0; i < 8; i++) {
      await gesture.moveBy(const Offset(0, 35));
      await tester.pump();
    }
    expect(find.byKey(const ValueKey('pull-to-refresh-indicator')), findsOneWidget);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(dashboard.refreshLog, ['schedule', 'exams']);
    expect(find.text('今日课表与考试已刷新'), findsOneWidget);
  });
}

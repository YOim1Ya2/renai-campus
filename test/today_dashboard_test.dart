import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:renai_campus/app.dart';
import 'package:renai_campus/core/app_state.dart';
import 'package:renai_campus/core/models/course.dart';
import 'package:renai_campus/core/models/schedule_data.dart';
import 'package:renai_campus/core/semester.dart';
import 'package:renai_campus/core/ui/dot_matrix_loader.dart';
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

const topActions = {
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
    int weekCount = 18,
  }) {
    state.scheduleMeta = CacheMeta(
      termKey: '2026-2027-1',
      termLabel: '2026-2027 学年 · 第1学期',
      allTerms: false,
      notice: null,
      fetchedAt: now,
    );
    state.schedule = ScheduleData(
      semester: '2026-2027-1',
      timeModeId: 'renai',
      weekdays: ScheduleData.weekdayNames,
      slots: state.slots,
      courses: courses,
      notes: notes,
      fetchedAt: now,
      weekCount: weekCount,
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

  void grades(List<GradeRecord> items) {
    state.gradeMeta = CacheMeta(
      termKey: '2026-2027-1',
      termLabel: '2026-2027 学年 · 第1学期',
      allTerms: false,
      notice: null,
      fetchedAt: now,
    );
    state.grades = items;
  }

  ExamRecord exam(String course, String time) => ExamRecord(
    name: '期末考试',
    courseName: course,
    time: time,
    room: '东楼 201',
    seat: '',
  );

  GradeRecord grade(String course, String score, String credit, String gpa) =>
      GradeRecord(
        courseCode: 'CS101',
        courseName: course,
        credit: credit,
        score: score,
        gpa: gpa,
        nature: '必修',
        examType: '正常考试',
        teacher: '张老师',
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

  testWidgets('empty today dashboard uses clean 3-tier layout without legacy chrome', (
    tester,
  ) async {
    await render(tester);
    expect(find.byKey(const ValueKey('today-water-code')), findsOneWidget);
    expect(find.byKey(const ValueKey('today-express')), findsOneWidget);
    expect(find.byKey(const ValueKey('today-express-opacity')), findsOneWidget);
    expect(find.byKey(const ValueKey('today-exam-banner')), findsNothing);
    expect(find.byKey(const ValueKey('today-courses-card')), findsOneWidget);
    expect(find.text('今日课程'), findsOneWidget);
    expect(find.text('暂未同步课表，下拉刷新获取本学期安排'), findsOneWidget);
    expect(find.byKey(const ValueKey('today-view-timetable')), findsOneWidget);
    expect(find.text('登录教务'), findsNothing);

    // Legacy elements removed from Today screen.
    expect(find.text('校园功能'), findsNothing);
    expect(find.text('付款码'), findsNothing);
    expect(find.text('宿舍电费'), findsNothing);
    expect(find.text('易校园'), findsNothing);
    expect(find.byKey(const ValueKey('today-timetable')), findsNothing);
    expect(find.byKey(const ValueKey('today-grades')), findsNothing);
  });

  testWidgets('top ace pair aligns horizontally, opens express and timetable footer switches tabs', (
    tester,
  ) async {
    await render(tester);
    final waterPos = tester.getTopLeft(
      find.byKey(const ValueKey('today-water-code')),
    );
    final expressPos = tester.getTopLeft(
      find.byKey(const ValueKey('today-express')),
    );
    expect(waterPos.dy, expressPos.dy);
    expect(waterPos.dx, lessThan(expressPos.dx));

    // Top action tiles drop redundant chevrons and never wrap BackdropFilter.
    for (final key in topActions.keys) {
      expect(
        find.descendant(
          of: find.byKey(ValueKey(key)),
          matching: find.byIcon(Icons.chevron_right_rounded),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.byKey(ValueKey(key)),
          matching: find.byType(BackdropFilter),
        ),
        findsNothing,
      );
    }
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('today-courses-card')),
        matching: find.byType(BackdropFilter),
      ),
      findsNothing,
    );

    await tap(tester, find.byKey(const ValueKey('today-express')));
    expect(find.byKey(const ValueKey('express-panel')), findsOneWidget);
    expect(await tester.binding.handlePopRoute(), isTrue);
    await tester.pumpAndSettle();
    expect(find.byType(TodayScreen), findsOneWidget);

    await tap(tester, find.byKey(const ValueKey('today-view-timetable')));
    expect(find.byType(TimetableScreen), findsOneWidget);
    await tap(tester, find.text('今日'));
    expect(find.byType(TodayScreen), findsOneWidget);
  });

  testWidgets(
    'full today timeline tracks next/ongoing/ended and switches to tomorrow preview when done',
    (tester) async {
      state.slots = const [
        ScheduleSlot(label: '1', sections: [1], timeRange: '08:20-09:05'),
        ScheduleSlot(label: '2', sections: [2], timeRange: '09:15-09:55'),
        ScheduleSlot(label: '3', sections: [3], timeRange: '10:10-10:55'),
      ];
      schedule(
        courses: const [
          Course(
            name: '大学物理',
            room: '东楼 102',
            day: 2,
            sections: [3],
            weeks: [],
          ),
          Course(
            name: '高等数学',
            room: '西楼 305',
            teacher: '李老师',
            day: 2,
            sections: [1, 2],
            weeks: [],
          ),
          Course(
            name: '明日英语',
            room: '北楼 201',
            day: 3,
            sections: [1],
            weeks: [],
          ),
        ],
      );
      await render(tester);

      // Before first class: ordered by startSection, first class highlighted as 下一节.
      final card = find.byKey(const ValueKey('today-courses-card'));
      expect(card, findsOneWidget);
      expect(find.text('今日课程'), findsOneWidget);
      expect(find.text('剩余 2 / 共 2 门'), findsOneWidget);
      expect(find.text('下一节'), findsOneWidget);
      expect(find.text('进行中'), findsNothing);
      expect(find.text('08:20'), findsOneWidget);
      expect(find.text('09:55'), findsOneWidget);
      expect(find.text('1-2节 · 西楼 305 · 李老师'), findsOneWidget);

      final firstY = tester
          .getTopLeft(find.descendant(of: card, matching: find.text('高等数学')))
          .dy;
      final secondY = tester
          .getTopLeft(find.descendant(of: card, matching: find.text('大学物理')))
          .dy;
      expect(firstY, lessThan(secondY));

      // During first class: 正在上 -> 进行中.
      now = DateTime(2026, 12, 22, 8, 20);
      await tester.pump(const Duration(minutes: 1));
      expect(find.text('进行中'), findsOneWidget);
      expect(find.text('下一节'), findsNothing);

      // After first class ends: first class stays visible with dimmed opacity,
      // second class becomes 下一节, header shows 剩余 1 / 共 2 门.
      now = DateTime(2026, 12, 22, 9, 55);
      await tester.pump(const Duration(minutes: 1));
      expect(find.text('剩余 1 / 共 2 门'), findsOneWidget);
      expect(find.text('下一节'), findsOneWidget);
      final endedOpacity = tester.widget<Opacity>(
        find
            .ancestor(of: find.text('高等数学'), matching: find.byType(Opacity))
            .first,
      );
      expect(endedOpacity.opacity, closeTo(0.45, 0.01));

      // After all classes end: card smoothly switches to 明日课程预告.
      now = DateTime(2026, 12, 22, 10, 55);
      await tester.pump(const Duration(minutes: 1));
      expect(find.byKey(const ValueKey('today-courses-card')), findsOneWidget);
      expect(find.text('明日课程预告'), findsOneWidget);
      expect(find.text('明早 08:20'), findsOneWidget);
      expect(find.text('周三 · 共 1 门'), findsOneWidget);
      expect(find.text('今日 2 门课已全部结束'), findsOneWidget);
      expect(find.text('明日英语'), findsOneWidget);
      expect(find.text('1节 · 北楼 201'), findsOneWidget);
    },
  );

  testWidgets('sunday empty day previews next week monday lessons cleanly', (
    tester,
  ) async {
    // 2026-12-27 is Sunday (week 16 for 2026-2027-1), next day is Monday of week 17.
    now = DateTime(2026, 12, 27, 10, 0);
    state = _DashboardState(
      await SharedPreferences.getInstance(),
      clock: () => now,
    );
    final nextWeek =
        SemesterCalendar(SemesterCalendar.defaultStart('2026-2027-1'))
            .weekAt(now) +
        1;
    schedule(
      weekCount: 20,
      courses: [
        Course(
          name: '下周一算法',
          room: '信工 402',
          day: 1,
          sections: [1, 2],
          weeks: [nextWeek],
        ),
      ],
    );
    await render(tester, width: 520);
    expect(find.text('明日课程预告'), findsOneWidget);
    expect(find.text('明早 08:00'), findsOneWidget);
    expect(find.text('下周一 · 第$nextWeek周 · 1 门'), findsOneWidget);
    expect(find.text('下周一算法'), findsOneWidget);
    expect(find.text('1-2节 · 信工 402'), findsOneWidget);

    // Narrow width auto-collapses cross-week subtitle cleanly without overflow.
    tester.view.physicalSize = const Size(360, 1000);
    await tester.pumpAndSettle();
    expect(find.text('下周一 · 1 门'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'tomorrow preview shows no-early-8 pill and opens/dismisses centered morph course detail card',
    (tester) async {
      // Tuesday has no courses; Wednesday starts at section 3 (09:50).
      schedule(
        courses: const [
          Course(
            name: '数据结构与算法',
            room: '5教学楼306',
            teacher: '张慧娜',
            rawWeeks: '1-16周',
            note: '带实验手册',
            day: 3,
            sections: [3, 4],
            weeks: [],
          ),
        ],
      );
      await render(tester);

      final card = find.byKey(const ValueKey('today-courses-card'));
      expect(find.text('明日课程预告'), findsOneWidget);
      expect(find.text('无早八 · 09:50'), findsOneWidget);
      expect(find.text('周三 · 共 1 门'), findsOneWidget);
      expect(find.text('09:50'), findsOneWidget);
      expect(find.text('11:20'), findsOneWidget);
      expect(find.text('3-4节 · 5教学楼306 · 张慧娜'), findsOneWidget);

      final rowTitle = find.descendant(
        of: card,
        matching: find.text('数据结构与算法'),
      );
      expect(rowTitle, findsOneWidget);

      // Tap course row -> centered morph floating detail card appears.
      await tap(tester, rowTitle);
      final detailCard = find.byKey(const ValueKey('today-course-detail-card'));
      expect(detailCard, findsOneWidget);
      expect(
        find.descendant(of: detailCard, matching: find.text('数据结构与算法')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: detailCard,
          matching: find.text('第3-4节 · 09:50-11:20'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: detailCard, matching: find.text('5教学楼306')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: detailCard, matching: find.text('张慧娜')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: detailCard, matching: find.text('1-16周')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: detailCard, matching: find.text('带实验手册')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: detailCard,
          matching: find.byType(BackdropFilter),
        ),
        findsNothing,
      );
      expect(find.text('知道了'), findsNothing);
      expect(find.text('在课表中查看'), findsNothing);

      // Dismiss via dark backdrop tap -> card closes and source row restores opacity 1.0.
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(detailCard, findsNothing);
      final afterBackdropOpacity = tester.widget<Opacity>(
        find.ancestor(of: rowTitle, matching: find.byType(Opacity)).first,
      );
      expect(afterBackdropOpacity.opacity, 1.0);

      // Reopen and dismiss via system back -> card closes and source row restores opacity 1.0.
      await tap(tester, rowTitle);
      expect(detailCard, findsOneWidget);
      expect(await tester.binding.handlePopRoute(), isTrue);
      await tester.pumpAndSettle();
      expect(detailCard, findsNothing);
      final afterBackOpacity = tester.widget<Opacity>(
        find.ancestor(of: rowTitle, matching: find.byType(Opacity)).first,
      );
      expect(afterBackOpacity.opacity, 1.0);
    },
  );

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
    expect(find.byKey(const ValueKey('today-exam-banner')), findsOneWidget);
    expect(find.text('专业英语'), findsOneWidget);
    expect(find.text('明天'), findsOneWidget);
    expect(find.text('12-23 09:00 · 东楼 201 · 共 4 场'), findsOneWidget);
    expect(state.exams, orderedEquals(records));

    now = DateTime(2026, 12, 23);
    await tester.pump(const Duration(minutes: 1));
    expect(find.text('今天'), findsOneWidget);

    now = DateTime(2026, 12, 23, 9);
    await tester.pump(const Duration(minutes: 1));
    expect(find.text('2 天后'), findsOneWidget);
    expect(find.text('稍后考试'), findsOneWidget);
  });

  testWidgets('empty and all-ended exams hide the banner while pending stays visible', (
    tester,
  ) async {
    schedule(notes: ['  ', '实践教学： ']);
    exams([]);
    await render(tester);
    expect(find.text('明日课程预告'), findsOneWidget);
    expect(find.text('今日与明日暂无课程安排'), findsOneWidget);
    expect(find.byKey(const ValueKey('today-exam-banner')), findsNothing);
    expect(find.byKey(const ValueKey('practice-banner-toggle')), findsNothing);

    exams([exam('已结束', '2026/12/21 14:00')]);
    await tester.pump(const Duration(minutes: 1));
    expect(find.byKey(const ValueKey('today-exam-banner')), findsNothing);

    exams([exam('待定', '2026-02-30 09:30')]);
    await tester.pump(const Duration(minutes: 1));
    expect(find.byKey(const ValueKey('today-exam-banner')), findsOneWidget);
    expect(find.text('待定'), findsOneWidget);
    expect(find.text('待公布'), findsOneWidget);
    expect(find.text('2026-02-30 09:30 · 东楼 201'), findsOneWidget);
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
      expect(find.text('01-06 08:30 · 东楼 201 · 共 2 场'), findsOneWidget);
    });
  }

  testWidgets('unpublished times preserve the first pending record and open ExamScreen on tap', (
    tester,
  ) async {
    exams([exam('过去', '2026-01-01 09:00'), exam('大学英语', '另行通知')]);
    await render(tester);
    expect(find.text('大学英语'), findsOneWidget);
    expect(find.text('待公布'), findsOneWidget);
    expect(find.text('另行通知 · 东楼 201'), findsOneWidget);

    await tap(tester, find.byKey(const ValueKey('today-exam-banner')));
    expect(find.byType(ExamScreen), findsOneWidget);
  });

  testWidgets('campus screen surfaces academic previews, semester progress, and honest 易校园 row', (
    tester,
  ) async {
    final termWeek = SemesterCalendar(
      SemesterCalendar.defaultStart('2026-2027-1'),
    ).weekAt(now);
    schedule(
      weekCount: 18,
      notes: ['实践教学：金工实习'],
      courses: [
        Course(
          name: '软件工程',
          room: '中楼 201',
          day: 2,
          sections: [1, 2],
          weeks: [termWeek],
        ),
        Course(
          name: '操作系统',
          room: '中楼 305',
          day: 4,
          sections: [3, 4],
          weeks: [termWeek],
        ),
      ],
    );
    grades([
      grade('数据结构', '92', '4.0', '4.2'),
      grade('计算机网络', '85', '3.0', '3.5'),
      grade('离散数学', '88', '2.0', '3.8'),
    ]);
    exams([
      exam('已结束考试', '2026-12-20 09:00'),
      exam('数据库原理', '2026-12-24 09:00-11:00'),
    ]);
    await render(tester);
    expect(find.textContaining('实践教学'), findsNothing);

    await tap(tester, find.text('校园'));
    expect(find.byType(CampusScreen), findsOneWidget);
    expect(find.text('学业速览'), findsOneWidget);
    expect(find.text('本学期进度'), findsOneWidget);
    expect(find.text('外部校园应用'), findsOneWidget);

    // Removed duplicate Today items from Campus.
    expect(find.byKey(const ValueKey('campus-water-code')), findsNothing);
    expect(find.byKey(const ValueKey('campus-express')), findsNothing);

    // Grades preview inside open-grades block.
    expect(find.byKey(const ValueKey('open-grades')), findsOneWidget);
    expect(find.text('已出 3 门 · 9.0 学分 · 均绩 3.88'), findsOneWidget);
    expect(find.text('数据结构'), findsOneWidget);
    expect(find.text('92'), findsOneWidget);
    expect(find.text('计算机网络'), findsOneWidget);
    expect(find.text('85'), findsOneWidget);
    expect(find.text('离散数学'), findsNothing);

    // Exams preview inside open-exams block.
    expect(find.byKey(const ValueKey('open-exams')), findsOneWidget);
    expect(find.text('待考 1 · 已结束 1'), findsOneWidget);
    expect(find.text('数据库原理'), findsOneWidget);
    expect(find.text('2 天后'), findsOneWidget);
    expect(find.text('12-24 09:00 · 东楼 201'), findsOneWidget);

    // Semester progress card.
    final currentWeek = state.currentWeek;
    expect(
      find.byKey(const ValueKey('campus-semester-progress')),
      findsOneWidget,
    );
    expect(find.text('第 $currentWeek / 18 周'), findsOneWidget);
    expect(
      find.text(
        '本周共 2 节课 · 学期进度 ${((currentWeek / 18) * 100).round()}%',
      ),
      findsOneWidget,
    );

    // Honest external app row.
    expect(find.byKey(const ValueKey('campus-yixiaoyuan')), findsOneWidget);
    expect(find.text('易校园'), findsOneWidget);
    expect(find.text('用于付款码与宿舍电费'), findsOneWidget);

    // Tapping open-grades and open-exams pushes secondary screens.
    await tap(tester, find.byKey(const ValueKey('open-grades')));
    expect(find.byType(GradesScreen), findsOneWidget);
    expect(await tester.binding.handlePopRoute(), isTrue);
    await tester.pumpAndSettle();

    await tap(tester, find.byKey(const ValueKey('open-exams')));
    expect(find.byType(ExamScreen), findsOneWidget);
    expect(await tester.binding.handlePopRoute(), isTrue);
    await tester.pumpAndSettle();

    // Tapping semester progress card switches to Timetable tab.
    await tap(tester, find.byKey(const ValueKey('campus-semester-progress')));
    expect(find.byType(TimetableScreen), findsOneWidget);
  });

  testWidgets('campus screen renders clean empty states when data is unsynced', (
    tester,
  ) async {
    await render(tester);
    await tap(tester, find.text('校园'));
    expect(find.text('暂未同步成绩，点击进入查询'), findsOneWidget);
    expect(find.text('暂无考试安排，点击进入刷新'), findsOneWidget);
    expect(find.text('待同步课表'), findsOneWidget);
    expect(find.text('同步课表后显示本学期周次进度'), findsOneWidget);
  });

  for (final width in [320.0, 360.0, 390.0]) {
    for (final scale in [1.0, 1.3, 1.5]) {
      testWidgets('top ace cards fit at $width / $scale with system inset', (
        tester,
      ) async {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        tester.view.padding = const FakeViewPadding(bottom: 28);
        addTearDown(tester.view.resetPadding);
        await render(tester, width: width);
        tester.view.physicalSize = Size(width, 480);
        await tester.pumpAndSettle();
        for (final item in topActions.entries) {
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
          expect(
            tile.hitTestable(at: const Alignment(-.85, -.75)),
            findsOneWidget,
          );
          expect(
            tile.hitTestable(at: const Alignment(.85, .75)),
            findsOneWidget,
          );
        }
        await tester.drag(
          find.byKey(const ValueKey('today-courses-card')),
          const Offset(0, -400),
        );
        await tester.pumpAndSettle();
        final dock = tester.getRect(find.byType(PrismLiquidDock));
        final footer = tester.getRect(
          find.byKey(const ValueKey('today-view-timetable')),
        );
        expect(footer.bottom, lessThanOrEqualTo(dock.top - 11.9));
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
      final tile = find.byKey(const ValueKey('today-express'));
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
      expect(opened, [TodayDestination.express]);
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
    await tester.ensureVisible(
      find.byKey(const ValueKey('today-view-timetable')),
    );
    await tester.pumpAndSettle();
    expect(find.text('查看完整周课表').hitTestable(), findsOneWidget);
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
    expect(
      find.byKey(const ValueKey('pull-to-refresh-indicator')),
      findsOneWidget,
    );
    await gesture.up();
    await tester.pumpAndSettle();
    expect(dashboard.refreshLog, ['schedule', 'exams']);
    expect(find.text('今日课表与考试已刷新'), findsOneWidget);
  });
}

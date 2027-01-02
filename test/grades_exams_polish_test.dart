import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:renai_campus/core/app_state.dart';
import 'package:renai_campus/core/exam_reminders.dart';
import 'package:renai_campus/core/semester.dart';
import 'package:renai_campus/core/ui/dot_matrix_loader.dart';
import 'package:renai_campus/core/ui/portal_widgets.dart';
import 'package:renai_campus/core/ui/warm_grouped_card.dart';
import 'package:renai_campus/data/tjrac_models.dart';
import 'package:renai_campus/features/exams/exam_screen.dart';
import 'package:renai_campus/features/grades/grades_screen.dart';
import 'package:renai_campus/theme/app_theme.dart';
import 'package:renai_campus/theme/palette.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _SpyAppState extends AppState {
  _SpyAppState(super.prefs, {required super.clock});

  bool loggedIn = true;
  final List<(Semester?, bool)> gradeRefreshCalls = [];
  final List<Semester?> examRefreshCalls = [];

  @override
  bool get hasSession => loggedIn;

  void setBusy(bool value) {
    busy = value;
    notifyListeners();
  }

  void pushUpdate(void Function() fn) {
    fn();
    notifyListeners();
  }

  @override
  Future<void> refreshGrades({Semester? requested, bool allTerms = false}) async {
    gradeRefreshCalls.add((requested, allTerms));
    if (allTerms) {
      gradeMeta = CacheMeta(
        termKey: '',
        termLabel: allTermsLabel,
        allTerms: true,
        notice: null,
        fetchedAt: now(),
      );
    } else if (requested != null) {
      gradeMeta = CacheMeta(
        termKey: requested.key,
        termLabel: requested.label,
        allTerms: false,
        notice: null,
        fetchedAt: now(),
      );
    }
    notifyListeners();
  }

  @override
  Future<void> refreshExams({Semester? term}) async {
    examRefreshCalls.add(term);
    if (term != null) {
      examMeta = CacheMeta(
        termKey: term.key,
        termLabel: term.label,
        allTerms: false,
        notice: null,
        fetchedAt: now(),
      );
    }
    notifyListeners();
  }
}

GradeRecord _grade({
  required String name,
  required String score,
  String credit = '3.0',
  String gpa = '3.5',
  String nature = '必修',
  String examType = '正常考试',
  String teacher = '张老师',
}) => GradeRecord(
  courseCode: 'C1',
  courseName: name,
  credit: credit,
  score: score,
  gpa: gpa,
  nature: nature,
  examType: examType,
  teacher: teacher,
);

ExamRecord _exam({
  required String courseName,
  String name = '期末考试',
  required String time,
  String room = '东楼 201',
  String seat = '',
}) => ExamRecord(
  name: name,
  time: time,
  courseName: courseName,
  room: room,
  seat: seat,
);

void main() {
  late _SpyAppState state;
  late DateTime now;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    now = DateTime(2026, 12, 22, 9, 0);
    state = _SpyAppState(
      await SharedPreferences.getInstance(),
      clock: () => now,
    );
    addTearDown(state.dispose);
  });

  Future<void> pumpPage(
    WidgetTester tester,
    Widget child, {
    ThemeData? theme,
    bool disableAnimations = false,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 860);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: theme ?? AppTheme.light(AppPalette.warmPaper.name),
        home: MediaQuery(
          data: MediaQueryData(
            size: const Size(400, 860),
            disableAnimations: disableAnimations,
          ),
          child: child,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  group('GradeSummaryStats & gradeScoreColor', () {
    test('computes credit-weighted GPA and ignores invalid/zero credits', () {
      final stats = GradeSummaryStats.fromGrades([
        _grade(name: '高数', score: '92', credit: '4.0', gpa: '4.2'),
        _grade(name: '大英', score: '84.5', credit: '4.0', gpa: '3.4'),
        _grade(name: '体育', score: '通过', credit: '1.0', gpa: ''),
        _grade(name: '讲座', score: '合格', credit: '0', gpa: '5.0'),
      ]);
      expect(stats.gpaText, '3.80');
      expect(stats.creditText, '9.0');
      expect(stats.count, 4);

      final emptyGpa = GradeSummaryStats.fromGrades([
        _grade(name: '实践', score: '通过', credit: '0', gpa: '4.0'),
        _grade(name: '选修', score: '缓考', credit: '', gpa: ''),
      ]);
      expect(emptyGpa.gpaText, '—');
      expect(emptyGpa.creditText, '0.0');
    });

    test('semantic colors switch strictly by dark mode across all palettes', () {
      for (final palette in [AppPalette.warmPaper, AppPalette.sky, AppPalette.mono]) {
        final lightColors = AppTheme.light(palette.name).colorScheme;
        final darkColors = AppTheme.dark(palette.name).colorScheme;

        for (final score in ['95', '90', '优秀', '优', 'A', 'A+', 'A-']) {
          expect(
            gradeScoreColor(score, dark: false, colors: lightColors),
            const Color(0xFF15803D),
          );
          expect(
            gradeScoreColor(score, dark: true, colors: darkColors),
            const Color(0xFF86EFAC),
          );
        }
        for (final score in ['89.5', '70', '良好', '良', 'B', '通过', '合格', '免修']) {
          expect(
            gradeScoreColor(score, dark: false, colors: lightColors),
            lightColors.onSurface,
          );
          expect(
            gradeScoreColor(score, dark: true, colors: darkColors),
            darkColors.onSurface,
          );
        }
        for (final score in ['69', '60', '中等', '中', '及格', 'C', 'D']) {
          expect(
            gradeScoreColor(score, dark: false, colors: lightColors),
            const Color(0xFF8C5E2A),
          );
          expect(
            gradeScoreColor(score, dark: true, colors: darkColors),
            const Color(0xFFE5C494),
          );
        }
        for (final score in ['59.5', '0', '不及格', '不通过', '不合格', '缺考', '作弊', 'F']) {
          expect(
            gradeScoreColor(score, dark: false, colors: lightColors),
            const Color(0xFFA52E2A),
          );
          expect(
            gradeScoreColor(score, dark: true, colors: darkColors),
            const Color(0xFFFFB4AB),
          );
        }
        for (final score in ['缓考', '', '—']) {
          expect(
            gradeScoreColor(score, dark: false, colors: lightColors),
            lightColors.onSurfaceVariant,
          );
          expect(
            gradeScoreColor(score, dark: true, colors: darkColors),
            darkColors.onSurfaceVariant,
          );
        }
      }
    });
  });

  group('GradesScreen', () {
    testWidgets(
      'renders summary card, unified card, filters "无", and preserves term on refresh',
      (tester) async {
        const term = Semester(2025, 12);
        state.gradeMeta = CacheMeta(
          termKey: term.key,
          termLabel: term.label,
          allTerms: false,
          notice: null,
          fetchedAt: now,
        );
        state.grades = [
          _grade(
            name: '高等数学',
            score: '84.5',
            credit: '4.0',
            gpa: '3.4',
            nature: '必修',
            examType: '无',
            teacher: '李教授',
          ),
          _grade(
            name: '大学体育',
            score: '优秀',
            credit: '4.0',
            gpa: '4.0',
            nature: '无',
            examType: '无',
            teacher: '王教练',
          ),
        ];

        await pumpPage(tester, GradesScreen(state: state));

        expect(find.byKey(const ValueKey('grades-summary-card')), findsOneWidget);
        expect(find.text('3.70'), findsOneWidget);
        expect(find.text('8.0'), findsOneWidget);
        expect(find.text('2 门'), findsOneWidget);
        expect(find.byKey(const ValueKey('grades-grouped-card')), findsOneWidget);
        expect(find.byType(WarmCardDivider), findsOneWidget);

        // Literal '无' is stripped from metadata lines.
        expect(find.text('必修 · 李教授'), findsOneWidget);
        expect(find.text('王教练'), findsOneWidget);
        expect(find.textContaining('无'), findsNothing);

        // Score font sizes: numeric 25pt vs Chinese level 17pt.
        expect(tester.widget<Text>(find.text('84.5')).style?.fontSize, 25);
        expect(tester.widget<Text>(find.text('优秀')).style?.fontSize, 17);

        // Refresh button keeps 48x48 hit box, refresh-icon key, and passes current term.
        final refresh = find.byKey(const ValueKey('refresh-成绩查询'));
        expect(tester.getSize(refresh), const Size(48, 48));
        expect(find.byKey(const ValueKey('refresh-icon')), findsOneWidget);
        await tester.tap(refresh);
        await tester.pumpAndSettle();
        expect(state.gradeRefreshCalls, [(term, false)]);

        // Busy state swaps to DotMatrixLoader reactively via ListenableBuilder.
        state.setBusy(true);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 260));
        expect(find.byKey(const ValueKey('refresh-loader')), findsOneWidget);
        expect(find.byType(DotMatrixLoader), findsOneWidget);
        state.setBusy(false);
        await tester.pumpAndSettle();
      },
    );

    testWidgets(
      'wheel sheet avoids duplicate request on unchanged term and supports allTerms',
      (tester) async {
        const term = Semester(2026, 3);
        state.gradeMeta = CacheMeta(
          termKey: term.key,
          termLabel: term.label,
          allTerms: false,
          notice: null,
          fetchedAt: now,
        );
        state.grades = [_grade(name: '数据结构', score: '91')];

        await pumpPage(tester, GradesScreen(state: state));

        // Open wheel and tap Done without changing selection -> no network call.
        await tester.tap(find.byKey(const ValueKey('grades-semester-selector')));
        await tester.pumpAndSettle();
        expect(find.text('选择学期'), findsOneWidget);
        expect(find.byKey(const ValueKey('semester-year-wheel')), findsOneWidget);
        expect(find.byKey(const ValueKey('semester-term-wheel')), findsOneWidget);
        expect(find.byKey(const ValueKey('semester-wheel-all-terms')), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('semester-wheel-done')));
        await tester.pumpAndSettle();
        expect(state.gradeRefreshCalls, isEmpty);

        // Reopen and tap "查看全部学期" -> refreshes with allTerms: true.
        await tester.tap(find.byKey(const ValueKey('grades-semester-selector')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('semester-wheel-all-terms')));
        await tester.pumpAndSettle();
        expect(state.gradeRefreshCalls, [(null, true)]);
        expect(find.text(allTermsLabel), findsOneWidget);

        // Tapping top refresh while on allTerms preserves allTerms: true.
        await tester.tap(find.byKey(const ValueKey('refresh-成绩查询')));
        await tester.pumpAndSettle();
        expect(state.gradeRefreshCalls.last, (null, true));

        // Reopening wheel while on allTerms shows checkmark, tapping again skips request.
        await tester.tap(find.byKey(const ValueKey('grades-semester-selector')));
        await tester.pumpAndSettle();
        expect(find.byIcon(CupertinoIcons.checkmark), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('semester-wheel-all-terms')));
        await tester.pumpAndSettle();
        expect(state.gradeRefreshCalls, hasLength(2));

        // Dragging looping year wheel selects an adjacent academic year.
        await tester.tap(find.byKey(const ValueKey('grades-semester-selector')));
        await tester.pumpAndSettle();
        await tester.drag(
          find.byKey(const ValueKey('semester-year-wheel')),
          const Offset(0, -60),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('semester-wheel-done')));
        await tester.pumpAndSettle();
        expect(state.gradeRefreshCalls, hasLength(3));
        expect(state.gradeRefreshCalls.last.$2, isFalse);
        expect(state.gradeRefreshCalls.last.$1, isNot(term));
      },
    );

    testWidgets('empty grades hides summary card and suppresses duplicate notice', (
      tester,
    ) async {
      state.gradeMeta = CacheMeta(
        termKey: '2026-2027-1',
        termLabel: '2026-2027 学年 · 第1学期',
        allTerms: false,
        notice: '该学期暂无成绩记录',
        fetchedAt: now,
      );
      state.grades = const [];

      await pumpPage(tester, GradesScreen(state: state));

      expect(find.byKey(const ValueKey('grades-summary-card')), findsNothing);
      expect(find.byType(NoticeBanner), findsNothing);
      expect(find.byType(EmptyHint), findsOneWidget);
      expect(find.text('暂无成绩记录'), findsOneWidget);
    });
  });

  group('ExamScreen', () {
    testWidgets(
      'partitions unmodifiable exams without mutating, renders sections, pills, and location',
      (tester) async {
        // Schedule points to 2026-2027-1, examMeta points to 2025-2026-2.
        state.scheduleMeta = CacheMeta(
          termKey: '2026-2027-1',
          termLabel: '2026-2027 学年 · 第1学期',
          allTerms: false,
          notice: null,
          fetchedAt: now,
        );
        const examTerm = Semester(2025, 12);
        state.examMeta = CacheMeta(
          termKey: examTerm.key,
          termLabel: examTerm.label,
          allTerms: false,
          notice: null,
          fetchedAt: now,
        );

        final records = [
          _exam(
            courseName: '计算机网络',
            name: '期末考试',
            time: '2027-01-05 09:00-11:00',
            room: '西楼 302',
            seat: '第3考场',
          ),
          _exam(
            courseName: '操作系统',
            name: '操作系统',
            time: '2026-12-25 14:00-16:00',
            room: '东楼 105',
            seat: '',
          ),
          _exam(
            courseName: '线性代数',
            name: '期中考试',
            time: '2026-12-10 08:30-10:30',
            room: '北楼 201',
            seat: '',
          ),
          _exam(
            courseName: '软件工程',
            name: '期末考试',
            time: '待安排',
            room: '',
            seat: '',
          ),
          _exam(
            courseName: '离散数学',
            name: '期中考试',
            time: '2026-12-18 10:00-12:00',
            room: '北楼 401',
            seat: '',
          ),
        ];
        state.exams = List.unmodifiable(records);

        await pumpPage(tester, ExamScreen(state: state));

        // Unmodifiable list is untouched.
        expect(state.exams, orderedEquals(records));

        // Selected term reflects examMeta, not timetable scheduleMeta.
        expect(find.text(examTerm.label), findsOneWidget);
        expect(find.text('待考 3 场 · 已结束 2 场'), findsOneWidget);
        expect(find.text('即将考试'), findsOneWidget);
        expect(find.text('已结束'), findsWidgets);

        // Upcoming order: 操作系统 (Dec 25) < 计算机网络 (Jan 5) < 软件工程 (待安排).
        final osY = tester.getTopLeft(find.text('操作系统')).dy;
        final netY = tester.getTopLeft(find.text('计算机网络')).dy;
        final seY = tester.getTopLeft(find.text('软件工程')).dy;
        expect(osY, lessThan(netY));
        expect(netY, lessThan(seY));

        // Ended order (descending): 离散数学 (Dec 18) before 线性代数 (Dec 10).
        final discreteY = tester.getTopLeft(find.text('离散数学')).dy;
        final linearY = tester.getTopLeft(find.text('线性代数')).dy;
        expect(discreteY, lessThan(linearY));

        // Batch subtitle omitted when equal to courseName.
        expect(find.text('操作系统'), findsOneWidget);

        // Location joins room and seat with ' · ' without hardcoding '座位号'.
        expect(find.text('西楼 302 · 第3考场'), findsOneWidget);
        expect(find.textContaining('座位号'), findsNothing);

        // Contrast countdown text: <=7d warm orange, >7d soft amber.
        final urgentText =
            tester.widget<Text>(find.text('3 天后')).textSpan! as TextSpan;
        final urgentSpans = urgentText.children!.cast<TextSpan>();
        expect(urgentSpans.first.style?.color, const Color(0xFFC2410C));
        expect(urgentSpans.first.style?.fontSize, 22);
        expect(urgentSpans.last.style?.color, const Color(0xFFC2410C));
        final distantText =
            tester.widget<Text>(find.text('14 天后')).textSpan! as TextSpan;
        final distantSpans = distantText.children!.cast<TextSpan>();
        expect(distantSpans.first.style?.color, const Color(0xFF8C5E2A));
        expect(distantSpans.first.style?.fontSize, 22);
        expect(distantSpans.last.style?.color, WarmPaper.inkMuted);

        // Refresh button passes examMeta's term (2025-2026-2), not defaultSemester.
        await tester.tap(find.byKey(const ValueKey('refresh-考试安排')));
        await tester.pumpAndSettle();
        expect(state.examRefreshCalls, [examTerm]);

        // Exam wheel hides "查看全部学期".
        await tester.tap(find.byKey(const ValueKey('exams-semester-selector')));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('semester-wheel-all-terms')), findsNothing);

        // Dragging term wheel switches 第2学期 -> 第1学期 and triggers refreshExams.
        await tester.drag(
          find.byKey(const ValueKey('semester-term-wheel')),
          const Offset(0, 60),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('semester-wheel-done')));
        await tester.pumpAndSettle();
        expect(state.examRefreshCalls.last, const Semester(2025, 3));
      },
    );
  });

  group('LoginHint dark neutral themes & reduced motion', () {
    for (final palette in [AppPalette.warmPaper, AppPalette.mono]) {
      testWidgets(
        '${palette.name}.dark LoginHint avoids bright white brick and preserves key',
        (tester) async {
          await pumpPage(
            tester,
            Scaffold(body: LoginHint(state: state)),
            theme: AppTheme.dark(palette.name),
            disableAnimations: true,
          );
          final buttonFinder = find.byKey(const ValueKey('login-button'));
          expect(buttonFinder, findsOneWidget);
          final button = tester.widget<FilledButton>(buttonFinder);
          final bg = button.style?.backgroundColor?.resolve({});
          expect(bg, isNotNull);
          expect(bg!.computeLuminance(), lessThan(0.25));
        },
      );
    }
  });

  group('EDU-1 & EDU-2 regressions', () {
    test('examStart and examEnd support Chinese meridiem and ongoing status', () {
      final start = examStart('2026-06-15 下午 2:00-4:00');
      final end = examEnd('2026-06-15 下午 2:00-4:00');
      expect(start, DateTime(2026, 6, 15, 14, 0));
      expect(end, DateTime(2026, 6, 15, 16, 0));
      expect(
        isExamOngoing(start!, end, DateTime(2026, 6, 15, 14, 30)),
        isTrue,
      );
      expect(
        isExamEnded(start, end, DateTime(2026, 6, 15, 14, 30)),
        isFalse,
      );
      expect(
        isExamEnded(start, end, DateTime(2026, 6, 15, 16, 0)),
        isTrue,
      );
    });

    test('GradeSummaryStats deduplicates retakes and excludes failing credits', () {
      final stats = GradeSummaryStats.fromGrades([
        const GradeRecord(
          courseCode: 'M101',
          courseName: '高等数学',
          credit: '4.0',
          score: '52',
          gpa: '0.0',
          nature: '必修',
          examType: '正常考试',
          teacher: '李教授',
        ),
        const GradeRecord(
          courseCode: 'M101',
          courseName: '高等数学',
          credit: '4.0',
          score: '78',
          gpa: '2.8',
          nature: '必修',
          examType: '补考',
          teacher: '李教授',
        ),
        const GradeRecord(
          courseCode: 'E101',
          courseName: '大学英语',
          credit: '3.0',
          score: '不及格',
          gpa: '0.0',
          nature: '必修',
          examType: '正常考试',
          teacher: '王老师',
        ),
      ]);
      expect(stats.count, 2);
      expect(stats.creditText, '4.0');
    });

    testWidgets('ExamScreen keeps ongoing exam active and shows real seat number zwh', (tester) async {
      now = DateTime(2026, 6, 15, 14, 30);
      const term = Semester(2025, 12);
      state.examMeta = CacheMeta(
        termKey: term.key,
        termLabel: term.label,
        allTerms: false,
        notice: null,
        fetchedAt: now,
      );
      state.exams = [
        ExamRecord.fromPortal({
          'ksmc': '期末考试',
          'kcmc': '计算机网络',
          'kssj': '2026-06-15 下午 14:00-16:00',
          'cdmc': '第一教学楼101',
          'cdjc': '1-101',
          'zwh': '18',
        }),
      ];
      await pumpPage(tester, ExamScreen(state: state));
      expect(find.text('即将考试'), findsOneWidget);
      expect(find.text('已结束'), findsNothing);
      expect(find.text('进行中'), findsOneWidget);
      expect(find.text('第一教学楼101 · 1-101 · 18号座'), findsOneWidget);
    });

    testWidgets('GradesScreen groups all-terms records by academic year and semester', (tester) async {
      state.gradeMeta = CacheMeta(
        termKey: '',
        termLabel: allTermsLabel,
        allTerms: true,
        notice: null,
        fetchedAt: now,
      );
      state.grades = [
        GradeRecord.fromPortal({
          'kch': 'C1',
          'kcmc': '旧学期课程',
          'xf': '2.0',
          'cj': '88',
          'jd': '3.8',
          'xnmmc': '2024-2025',
          'xqmmc': '1',
        }),
        GradeRecord.fromPortal({
          'kch': 'C2',
          'kcmc': '新学期课程',
          'xf': '3.0',
          'cj': '93',
          'jd': '4.3',
          'xnmmc': '2025-2026',
          'xqmmc': '2',
        }),
      ];
      await pumpPage(tester, GradesScreen(state: state));
      expect(find.text('2025-2026 学年 · 第 2 学期'), findsOneWidget);
      expect(find.text('2024-2025 学年 · 第 1 学期'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('新学期课程')).dy,
        lessThan(tester.getTopLeft(find.text('旧学期课程')).dy),
      );
    });
  });
}

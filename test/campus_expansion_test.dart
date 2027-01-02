import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:renai_campus/core/app_state.dart';
import 'package:renai_campus/core/ui/reduced_glass.dart';
import 'package:renai_campus/data/academic_notice_api.dart';
import 'package:renai_campus/features/campus/academic_notices_screen.dart';
import 'package:renai_campus/features/campus/campus_external_links.dart';
import 'package:renai_campus/features/campus/campus_map_screen.dart';
import 'package:renai_campus/features/campus/campus_screen.dart';
import 'package:renai_campus/features/campus/empty_classroom_screen.dart';
import 'package:renai_campus/features/campus/school_calendar_screen.dart';
import 'package:renai_campus/features/campus/semester_fluid_card.dart';
import 'package:renai_campus/theme/app_theme.dart';
import 'package:renai_campus/theme/palette.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Future<void> renderApp(
    WidgetTester tester,
    Widget home, {
    bool dark = false,
    Size size = const Size(390, 844),
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: dark ? AppTheme.dark() : AppTheme.light(),
        home: Scaffold(body: home),
      ),
    );
  }

  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  tearDown(() {
    debugCampusUrlLauncherOverride = null;
  });

  testWidgets(
    'CampusScreen opens all 4 secondary pages and launches external links',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final state = AppState(
        await SharedPreferences.getInstance(),
        clock: () => DateTime(2026, 4, 15, 10, 0), // Term 2
      );
      addTearDown(state.dispose);

      final launchedUris = <Uri>[];
      var launchShouldSucceed = true;

      await renderApp(
        tester,
        CampusScreen(
          state: state,
          urlLauncher: (uri) async {
            launchedUris.add(uri);
            return launchShouldSucceed;
          },
        ),
      );

      expect(find.text('校园工具'), findsOneWidget);
      expect(find.text('校园直达'), findsOneWidget);
      expect(find.text('外部校园应用'), findsNothing);

      // Semester progress defaults to semester 2 in April.
      await tap(tester, find.byKey(const ValueKey('campus-semester-progress')));
      expect(find.byType(SchoolCalendarScreen), findsOneWidget);
      expect(find.byKey(const ValueKey('calendar-image-2')), findsOneWidget);
      expect(await tester.binding.handlePopRoute(), isTrue);
      await tester.pumpAndSettle();

      // Empty classrooms
      await tap(tester, find.byKey(const ValueKey('campus-empty-rooms')));
      expect(find.byType(EmptyClassroomScreen), findsOneWidget);
      expect(await tester.binding.handlePopRoute(), isTrue);
      await tester.pumpAndSettle();

      // Academic notices
      await tap(tester, find.byKey(const ValueKey('campus-notices')));
      expect(find.byType(AcademicNoticesScreen), findsOneWidget);
      expect(await tester.binding.handlePopRoute(), isTrue);
      await tester.pumpAndSettle();

      // Campus map
      await tap(tester, find.byKey(const ValueKey('campus-map')));
      expect(find.byType(CampusMapScreen), findsOneWidget);
      expect(await tester.binding.handlePopRoute(), isTrue);
      await tester.pumpAndSettle();

      // External links: 教务系统 & 学校官网
      await tap(tester, find.byKey(const ValueKey('campus-jwxt')));
      await tap(tester, find.byKey(const ValueKey('campus-website')));
      expect(launchedUris, [
        Uri.parse(campusJwxtUrl),
        Uri.parse(campusOfficialWebsiteUrl),
      ]);

      // Failure fallback snackbar
      launchShouldSucceed = false;
      await tap(tester, find.byKey(const ValueKey('campus-jwxt')));
      expect(find.text(campusExternalLinkErrorMessage), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('SchoolCalendarScreen switches semesters and zooms cleanly', (
    tester,
  ) async {
    await renderApp(
      tester,
      const SchoolCalendarScreen(initialSemester: 1),
      dark: true,
    );
    expect(find.text('学校校历'), findsOneWidget);
    expect(find.byKey(const ValueKey('calendar-image-1')), findsOneWidget);

    // Double-tap to zoom in -> reset button becomes active
    final viewer = find.byKey(const ValueKey('calendar-interactive-viewer'));
    final center = tester.getCenter(viewer);
    await tester.tapAt(center);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tapAt(center);
    await tester.pumpAndSettle();

    final interactive = tester.widget<InteractiveViewer>(viewer);
    expect(
      interactive.transformationController!.value.getMaxScaleOnAxis(),
      greaterThan(1.5),
    );

    // Tap reset zoom
    await tester.tap(find.byKey(const ValueKey('calendar-reset-zoom')));
    await tester.pumpAndSettle();
    expect(
      interactive.transformationController!.value.getMaxScaleOnAxis(),
      closeTo(1.0, 0.01),
    );

    // Switch to semester 2
    await tester.tap(find.byKey(const ValueKey('calendar-semester-2')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('calendar-image-2')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'EmptyClassroomScreen filters by day, building, period and renders empty state',
    (tester) async {
      await renderApp(tester, const EmptyClassroomScreen());
      expect(find.text('空教室查询'), findsOneWidget);
      expect(find.text('102'), findsOneWidget);

      // Filter by 6教
      await tap(tester, find.byKey(const ValueKey('empty-room-building-6教')));
      expect(find.text('408'), findsOneWidget);
      expect(find.text('410'), findsOneWidget);
      expect(find.text('412'), findsOneWidget);

      // Filter to 5教 + 晚间 on 今天 -> empty state
      await tap(tester, find.byKey(const ValueKey('empty-room-building-5教')));
      await tap(tester, find.byKey(const ValueKey('empty-room-period-晚间')));
      expect(find.byKey(const ValueKey('empty-room-empty-state')), findsOneWidget);
      expect(find.text('当前时段暂无空闲教室'), findsOneWidget);

      // Switch to 明天 -> 5教 晚间 has rooms (209, 305)
      await tap(tester, find.byKey(const ValueKey('empty-room-day-1')));
      expect(find.byKey(const ValueKey('empty-room-empty-state')), findsNothing);
      expect(find.text('209'), findsOneWidget);
      expect(find.text('305'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'AcademicNoticesScreen loads live news, renders inline image, and opens original URL',
    (tester) async {
      final launched = <Uri>[];
      final api = AcademicNoticeApi(
        client: MockClient((request) async {
          if (request.url.path.endsWith('/xykx.htm')) {
            return http.Response(
              '''
              <ul>
                <li>
                  <a href="info/1021/6809.htm" title="【喜报】我校4门课程入选天津市人工智能示范课">【喜报】我校4门课程入选天津市人工智能示范课</a>
                  2026-12-29
                </li>
              </ul>
              <span class="p_t">共2条</span>
              <span class="p_next p_fun"><a href="xykx/1.htm">下页</a></span>
              ''',
              200,
              headers: {'content-type': 'text/html; charset=utf-8'},
            );
          }
          return http.Response(
            '''
            <div class="conth1">【喜报】我校4门课程入选天津市人工智能示范课</div>
            <div class="conthsj">日期： 2026-12-29 信息来源： </div>
            <div class="v_news_content">
              <p>近日，我校4门课程入选。</p>
              <p><img src="/__local/test.jpg" alt="获奖截图"></p>
            </div>
            ''',
            200,
            headers: {'content-type': 'text/html; charset=utf-8'},
          );
        }),
      );
      addTearDown(api.close);

      await renderApp(
        tester,
        AcademicNoticesScreen(
          api: api,
          urlLauncher: (uri) async {
            launched.add(uri);
            return true;
          },
          imageBuilder: (_, url, alt) => SizedBox(
            key: ValueKey('rendered-img-$url'),
            height: 40,
            child: Text(alt),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('教务公告'), findsOneWidget);
      expect(find.text('加载更多'), findsOneWidget);
      await tap(tester, find.byKey(const ValueKey('campus-notice-1021-6809')));
      expect(find.byType(AcademicNoticeDetailScreen), findsOneWidget);
      expect(find.byType(SelectionArea), findsOneWidget);
      expect(find.text('快讯正文'), findsOneWidget);
      expect(find.text('近日，我校4门课程入选。'), findsOneWidget);
      expect(
        find.byKey(
          const ValueKey('rendered-img-https://www.tjrac.edu.cn/__local/test.jpg'),
        ),
        findsOneWidget,
      );

      await tap(
        tester,
        find.byKey(const ValueKey('notice-detail-open-external')),
      );
      expect(launched, [
        Uri.parse('https://www.tjrac.edu.cn/jwc/info/1021/6809.htm'),
      ]);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'AcademicNoticesScreen surfaces load-more errors when list is non-empty and rejects non-http external links',
    (tester) async {
      final launched = <Uri>[];
      final api = AcademicNoticeApi(
        client: MockClient((request) async {
          if (request.url.path.endsWith('/xykx.htm')) {
            return http.Response(
              '''
              <ul>
                <li>
                  <a href="info/1021/6809.htm" title="测试公告">测试公告</a>
                  2026-12-29
                </li>
              </ul>
              <span class="p_next p_fun"><a href="xykx/1.htm">下页</a></span>
              ''',
              200,
              headers: {'content-type': 'text/html; charset=utf-8'},
            );
          }
          return http.Response('fail', 503);
        }),
      );
      addTearDown(api.close);

      await renderApp(tester, AcademicNoticesScreen(api: api));
      await tester.pumpAndSettle();

      expect(find.text('测试公告'), findsOneWidget);
      await tap(tester, find.byKey(const ValueKey('notices-load-more')));
      expect(find.byKey(const ValueKey('notices-inline-error')), findsOneWidget);

      final ctx = tester.element(find.byType(AcademicNoticesScreen));
      final blocked = await openCampusExternalUrl(
        ctx,
        'javascript:alert(1)',
        launcher: (uri) async {
          launched.add(uri);
          return true;
        },
      );
      expect(blocked, isFalse);
      expect(launched, isEmpty);
    },
  );

  testWidgets('CampusMapScreen highlights places and toggles info card', (
    tester,
  ) async {
    await renderApp(tester, const CampusMapScreen());
    expect(find.text('校园地图'), findsOneWidget);
    expect(find.byKey(const ValueKey('campus-map-schematic')), findsOneWidget);

    await tap(tester, find.byKey(const ValueKey('campus-map-chip-library')));
    expect(
      find.byKey(const ValueKey('campus-map-place-library')),
      findsOneWidget,
    );
    expect(find.textContaining('中心湖西岸'), findsOneWidget);

    // Close info card
    await tap(tester, find.byKey(const ValueKey('campus-map-place-close')));
    expect(
      find.byKey(const ValueKey('campus-map-place-library')),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'SemesterFluidCard displays progress, previews week on horizontal drag, and springs back',
    (tester) async {
      var tapped = false;
      await renderApp(
        tester,
        Padding(
          padding: const EdgeInsets.all(20),
          child: SemesterFluidCard(
            key: const ValueKey('campus-semester-progress'),
            termLabel: '2026-2027 学年 · 第1学期',
            currentWeek: 18,
            totalWeeks: 19,
            inTerm: true,
            finished: false,
            palette: AppPalette.warmPaper,
            onTap: () => tapped = true,
          ),
        ),
      );

      expect(find.text('2026-2027 学年 · 第1学期'), findsOneWidget);
      expect(find.text('第 18 / 19 周'), findsOneWidget);
      expect(find.text('95%', findRichText: true), findsOneWidget);

      // Horizontal drag updates preview week & percentage, then springs back on release.
      final card = find.byKey(const ValueKey('campus-semester-progress'));
      final rect = tester.getRect(card);
      final gesture = await tester.startGesture(
        Offset(rect.right - 20, rect.center.dy),
      );
      await gesture.moveTo(Offset(rect.left + rect.width * 0.35, rect.center.dy));
      await tester.pump();
      expect(find.textContaining('预览 · 第'), findsOneWidget);
      expect(find.text('95%', findRichText: true), findsNothing);

      await gesture.up();
      await tester.pumpAndSettle();
      expect(find.text('第 18 / 19 周'), findsOneWidget);
      expect(find.text('95%', findRichText: true), findsOneWidget);

      // Tap invokes callback.
      await tester.tap(card);
      await tester.pumpAndSettle();
      expect(tapped, isTrue);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'SemesterFluidCard handles reduced motion, reduced glass, and empty state safely',
    (tester) async {
      await renderApp(
        tester,
        MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: const ReducedGlassScope(
            reduced: true,
            child: Padding(
              padding: EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SemesterFluidCard(
                    termLabel: '2026-2027 学年 · 第1学期',
                    currentWeek: 1,
                    totalWeeks: 0,
                    inTerm: false,
                    finished: false,
                    palette: AppPalette.mono,
                    reducedEffects: true,
                  ),
                  SizedBox(height: 16),
                  SemesterFluidCard(
                    termLabel: '2026-2027 学年 · 第2学期',
                    currentWeek: 10,
                    totalWeeks: 18,
                    inTerm: true,
                    finished: false,
                    palette: AppPalette.sky,
                    reducedEffects: true,
                  ),
                ],
              ),
            ),
          ),
        ),
        dark: true,
      );

      expect(find.text('待同步课表'), findsOneWidget);
      expect(find.text('--'), findsOneWidget);
      expect(find.text('第 10 / 18 周'), findsOneWidget);
      expect(find.text('56%', findRichText: true), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}

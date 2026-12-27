import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:renai_campus/app.dart';
import 'package:renai_campus/core/app_state.dart';
import 'package:renai_campus/core/models/course.dart';
import 'package:renai_campus/core/models/schedule_data.dart';
import 'package:renai_campus/core/ui/ascii_dither_header.dart';
import 'package:renai_campus/core/ui/dot_matrix_loader.dart';
import 'package:renai_campus/core/ui/prism_liquid_dock.dart';
import 'package:renai_campus/core/ui/warm_glass_sheet.dart';
import 'package:renai_campus/features/auth/tjrac_login_screen.dart';
import 'package:renai_campus/features/campus/campus_screen.dart';
import 'package:renai_campus/features/schedule/timetable_screen.dart';
import 'package:renai_campus/features/schedule/today_screen.dart';
import 'package:renai_campus/features/settings/settings_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';

// Exercise the real widget and route lifetimes without a native browser,
// network requests, credentials or persistent storage.
class _State extends AppState {
  _State(super.prefs);
  bool signedIn = false;
  int refreshes = 0;
  Completer<void>? refreshGate;

  @override
  bool get hasSession => signedIn;
  @override
  Future<bool> saveSessionCookies(String _) async {
    signedIn = true;
    notifyListeners();
    return true;
  }

  @override
  Future<void> refreshAll() async {
    refreshes++;
    if (refreshGate != null) {
      await refreshGate!.future;
    }
  }

  @override
  Future<void> clearSession({bool clearCache = false}) async {
    signedIn = false;
    notifyListeners();
  }
}

class _WebPlatform extends WebViewPlatform {
  late _Delegate delegate;
  late _Controller controller;

  @override
  PlatformWebViewController createPlatformWebViewController(
    PlatformWebViewControllerCreationParams params,
  ) => controller = _Controller(params);

  @override
  PlatformNavigationDelegate createPlatformNavigationDelegate(
    PlatformNavigationDelegateCreationParams params,
  ) => delegate = _Delegate(params);

  @override
  PlatformWebViewWidget createPlatformWebViewWidget(
    PlatformWebViewWidgetCreationParams params,
  ) => _Portal(params);
}

class _Controller extends PlatformWebViewController {
  _Controller(super.params) : super.implementation();
  final styled = Completer<void>();
  Color? background;
  final executedScripts = <String>[];
  List<Object> scriptResults = const [];
  int _resultIndex = 0;
  @override
  Future<void> setJavaScriptMode(JavaScriptMode mode) async {}
  @override
  Future<void> setBackgroundColor(Color color) async {
    background = color;
  }

  @override
  Future<void> setPlatformNavigationDelegate(
    PlatformNavigationDelegate handler,
  ) async {}
  @override
  Future<void> loadRequest(LoadRequestParams params) async {}
  @override
  Future<void> runJavaScript(String javaScript) async {
    executedScripts.add(javaScript);
  }

  @override
  Future<Object> runJavaScriptReturningResult(String script) async {
    if (scriptResults.isNotEmpty) {
      final idx = _resultIndex < scriptResults.length
          ? _resultIndex++
          : scriptResults.length - 1;
      return scriptResults[idx];
    }
    await styled.future;
    return 1;
  }
}

class _Delegate extends PlatformNavigationDelegate {
  _Delegate(super.params) : super.implementation();
  late PageEventCallback start;
  late PageEventCallback finish;
  @override
  Future<void> setOnPageStarted(PageEventCallback callback) async {
    start = callback;
  }

  @override
  Future<void> setOnPageFinished(PageEventCallback callback) async {
    finish = callback;
  }

  @override
  Future<void> setOnWebResourceError(WebResourceErrorCallback callback) async {}
}

class _Portal extends PlatformWebViewWidget {
  _Portal(super.params) : super.implementation();
  @override
  Widget build(BuildContext context) => Focus(
    child: Builder(
      builder: (context) => GestureDetector(
        key: const ValueKey('official-portal'),
        behavior: HitTestBehavior.opaque,
        onTap: () => Focus.of(context).requestFocus(),
        child: const SizedBox.expand(),
      ),
    ),
  );
}

void main() {
  late _WebPlatform web;
  late _State state;
  const channel = MethodChannel('newclass/native');

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    state = _State(await SharedPreferences.getInstance());
    web = _WebPlatform();
    WebViewPlatform.instance = web;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (_) async => null);
  });

  Future<void> launch(WidgetTester t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(390, 844);
    addTearDown(t.view.reset);
    await t.pumpWidget(RenaiApp(state: state));
    await t.pump();
  }

  testWidgets(
    'first startup shows welcome, preheats portal, runs sync transition and centered overview card',
    (t) async {
      await launch(t);
      expect(find.byType(PrismLiquidDock), findsNothing);
      expect(t.widget<LoginView>(find.byType(LoginView)).showBack, isFalse);
      expect(t.widget<LoginView>(find.byType(LoginView)).showWelcome, isTrue);
      expect(t.state<NavigatorState>(find.byType(Navigator)).canPop(), isFalse);
      expect(find.byType(EditableText), findsNothing);
      expect(find.text('使用教务账号登录'), findsOneWidget);
      expect(find.text('课表 · 成绩 · 校园生活，一处轻览'), findsOneWidget);
      expect(find.textContaining('先逛逛'), findsNothing);
      expect(find.textContaining('Cookie'), findsNothing);
      expect(web.controller.background, const Color(0xFFF6F5F0));

      // WebView preheats silently while user is still on the welcome screen.
      const url = 'https://jwgl.tjrac.edu.cn/xtgl/login_slogin.html';
      web.delegate.start(url);
      web.delegate.finish(url);
      await t.pump();
      expect(t.widget<LoginView>(find.byType(LoginView)).loading, isTrue);
      web.controller.styled.complete();
      await t.pump();
      await t.pump(const Duration(milliseconds: 300));
      expect(t.widget<LoginView>(find.byType(LoginView)).loading, isFalse);

      // Tap CTA to smoothly reveal the pre-warmed login form.
      await t.tap(find.byKey(const ValueKey('welcome-login-button')));
      await t.pump();
      await t.pump(const Duration(milliseconds: 450));
      expect(find.textContaining('天津仁爱学院'), findsOneWidget);
      expect(find.textContaining('已切换到原网页'), findsNothing);

      await t.tap(find.byKey(const ValueKey('manual_login_sync')));
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
      await t.pump(const Duration(milliseconds: 450));
      expect(state.refreshes, 1);
      expect(find.byType(TjracLoginScreen, skipOffstage: false), findsNothing);
      expect(find.byType(TodayScreen), findsOneWidget);

      // Centered floating glass card opens once ~350ms after landing on HomeShell.
      final cardFinder = find.byKey(const ValueKey('onboarding-overview-card'));
      expect(cardFinder, findsOneWidget);
      expect(find.byType(WarmGlassSheet), findsNothing);
      expect(find.byType(WarmGlassDragHandle), findsNothing);
      final cardRect = t.getRect(cardFinder);
      expect(cardRect.left, greaterThanOrEqualTo(20));
      expect(cardRect.right, lessThanOrEqualTo(370));
      expect(cardRect.center.dy, closeTo(422, 80));

      expect(find.text('欢迎来到仁爱校园'), findsOneWidget);
      expect(find.text('液态底栏与 7 套外观'), findsOneWidget);
      expect(
        find.text('按住底栏可左右拖动折射切换，支持 7 套主题、三档深浅与光学冲击波。'),
        findsOneWidget,
      );
      expect(find.text('课表直觉操作'), findsOneWidget);
      expect(find.text('校园生活直达'), findsOneWidget);

      await t.tap(find.byKey(const ValueKey('onboarding-overview-start')));
      await t.pumpAndSettle();
      expect(find.text('欢迎来到仁爱校园'), findsNothing);
      expect(state.onboardingOverviewSeen, isTrue);
      expect(
        state.prefs.getBool(AppState.onboardingOverviewSeenKey),
        isTrue,
      );

      expect(t.state<NavigatorState>(find.byType(Navigator)).canPop(), isFalse);
      final dock = find.byType(PrismLiquidDock);
      expect(t.widget<PrismLiquidDock>(dock).items.map((item) => item.label), [
        '今日',
        '课表',
        '校园',
        '设置',
      ]);
      expect(find.byType(TodayScreen), findsOneWidget);
      expect(
        find.byKey(const ValueKey('today-water-code')).hitTestable(),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('today-express')).hitTestable(),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('today-courses-card')),
        findsOneWidget,
      );
      for (final tab in {
        '课表': TimetableScreen,
        '校园': CampusScreen,
        '设置': SettingsScreen,
        '今日': TodayScreen,
      }.entries) {
        await t.tap(find.descendant(of: dock, matching: find.text(tab.key)));
        await t.pumpAndSettle();
        expect(find.byType(tab.value), findsOneWidget);
      }
    },
  );

  testWidgets(
    'transient hidden-body code -10 retries automatically and enters compact mode',
    (t) async {
      await launch(t);
      // Simulate Zhengfang <body style="display:none"> on first attempt (-10),
      // followed by Android WebView returning quoted '"2"' once body shows.
      web.controller.scriptResults = [-10, '"2"'];
      const url = 'http://jwgl.tjrac.edu.cn/xtgl/login_slogin.html;jsessionid=XYZ';
      web.delegate.start(url);
      web.delegate.finish(url);
      await t.pump();
      // Still busy waiting for the 160ms DOM-ready retry (not prematurely fallen back).
      expect(t.widget<LoginView>(find.byType(LoginView)).loading, isTrue);
      await t.pump(const Duration(milliseconds: 220));

      final view = t.widget<LoginView>(find.byType(LoginView));
      expect(view.loading, isFalse);
      expect(view.original, isFalse);
      expect(view.canSwitch, isTrue);

      await t.tap(find.byKey(const ValueKey('welcome-login-button')));
      await t.pump(const Duration(milliseconds: 450));
      expect(find.textContaining('已切换到原网页'), findsNothing);
    },
  );

  testWidgets(
    'centered overview card dismisses on backdrop tap and skips BackdropFilter in reduced-glass mode',
    (t) async {
      state.reduceGlass = true;
      await launch(t);
      await t.tap(find.byKey(const ValueKey('welcome-login-button')));
      await t.pump(const Duration(milliseconds: 450));
      await t.tap(find.byKey(const ValueKey('manual_login_sync')));
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
      await t.pump(const Duration(milliseconds: 450));

      expect(
        find.byKey(const ValueKey('onboarding-overview-card')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('onboarding-overview-card')),
          matching: find.byType(BackdropFilter),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('onboarding-overview-backdrop')),
          matching: find.byType(BackdropFilter),
        ),
        findsNothing,
      );

      // Tap outside the centered card on the backdrop to dismiss & persist.
      await t.tapAt(const Offset(10, 10));
      await t.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('onboarding-overview-card')),
        findsNothing,
      );
      expect(state.onboardingOverviewSeen, isTrue);
    },
  );

  testWidgets('first-login sync screen fades to home when refresh completes', (
    t,
  ) async {
    state.refreshGate = Completer<void>();
    await launch(t);
    await t.tap(find.byKey(const ValueKey('welcome-login-button')));
    await t.pump(const Duration(milliseconds: 450));

    await t.tap(find.byKey(const ValueKey('manual_login_sync')));
    await t.pump();
    await t.pump(const Duration(milliseconds: 200));

    expect(
      find.byKey(const ValueKey('first-sync-transition')),
      findsOneWidget,
    );
    expect(find.text('正在同步课表、成绩与考试…'), findsOneWidget);
    expect(find.byType(DotMatrixLoader), findsWidgets);

    state.refreshGate!.complete();
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    expect(find.byType(TodayScreen), findsOneWidget);
    expect(
      find.byKey(const ValueKey('first-sync-transition')),
      findsNothing,
    );

    // Flush the 350ms onboarding timer and dismiss cleanly.
    await t.pump(const Duration(milliseconds: 450));
    expect(find.text('欢迎来到仁爱校园'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('onboarding-overview-start')));
    await t.pumpAndSettle();
  });

  testWidgets('first-login sync screen releases into home after 5s soft timeout', (
    t,
  ) async {
    state.refreshGate = Completer<void>();
    await launch(t);
    await t.tap(find.byKey(const ValueKey('welcome-login-button')));
    await t.pump(const Duration(milliseconds: 450));

    await t.tap(find.byKey(const ValueKey('manual_login_sync')));
    await t.pump();
    await t.pump(const Duration(seconds: 4));
    expect(
      find.byKey(const ValueKey('first-sync-transition')),
      findsOneWidget,
    );
    expect(find.byType(TodayScreen), findsNothing);

    // Crossing the 5-second soft timeout releases the user into HomeShell.
    await t.pump(const Duration(seconds: 1));
    await t.pump(const Duration(milliseconds: 400));
    expect(find.byType(TodayScreen), findsOneWidget);

    // Background sync finishing afterwards must not throw.
    state.refreshGate!.complete();
    await t.pump(const Duration(milliseconds: 450));
    expect(t.takeException(), isNull);
    if (find.byKey(const ValueKey('onboarding-overview-start')).evaluate().isNotEmpty) {
      await t.tap(find.byKey(const ValueKey('onboarding-overview-start')));
      await t.pumpAndSettle();
    }
  });

  testWidgets('onboarding overview never reappears once already seen', (t) async {
    state.onboardingOverviewSeen = true;
    await launch(t);
    await t.tap(find.byKey(const ValueKey('welcome-login-button')));
    await t.pump(const Duration(milliseconds: 450));
    await t.tap(find.byKey(const ValueKey('manual_login_sync')));
    await t.pump();
    await t.pump(const Duration(milliseconds: 900));
    expect(find.byType(TodayScreen), findsOneWidget);
    expect(find.text('欢迎来到仁爱校园'), findsNothing);
  });

  testWidgets('expired session opens login directly without welcome screen', (
    t,
  ) async {
    state.signedIn = true;
    state.sessionExpired = true;
    await launch(t);
    expect(find.byType(PrismLiquidDock), findsNothing);
    expect(t.widget<LoginView>(find.byType(LoginView)).showBack, isFalse);
    expect(t.widget<LoginView>(find.byType(LoginView)).showWelcome, isFalse);
    expect(find.byKey(const ValueKey('welcome-login-button')), findsNothing);
    expect(t.state<NavigatorState>(find.byType(Navigator)).canPop(), isFalse);
  });

  testWidgets(
    'a full day of classes can scroll clear of the dock on small screens',
    (t) async {
      state.signedIn = true;
      state.schedule = ScheduleData(
        semester: '测试学期',
        timeModeId: '',
        weekdays: ScheduleData.weekdayNames,
        slots: const [],
        notes: const [],
        fetchedAt: state.now(),
        courses: [
          for (int i = 1; i <= 6; i++)
            Course(
              name: '课程$i',
              day: 1,
              sections: [2 * i - 1, 2 * i],
              weeks: [1],
              room: '教学楼',
            ),
        ],
      );
      await launch(t);
      t.view.physicalSize = const Size(360, 600);
      t.view.padding = FakeViewPadding(bottom: 24);
      await t.pump();
      final dock = find.byType(PrismLiquidDock);
      await t.tap(find.descendant(of: dock, matching: find.text('课表')));
      await t.pumpAndSettle();
      await t.ensureVisible(find.text('课程6'));
      await t.pumpAndSettle();
      expect(
        t.getBottomLeft(find.text('课程6')).dy,
        lessThan(t.getTopLeft(dock).dy),
      );
      expect(find.text('课程6').hitTestable(), findsOneWidget);
    },
  );

  testWidgets(
    'saved session skips login, skips onboarding sheet, and account switch returns to settings',
    (t) async {
      state.signedIn = true;
      await launch(t);
      await t.pump(const Duration(milliseconds: 500));
      expect(find.byType(PrismLiquidDock), findsOneWidget);
      expect(find.byType(TjracLoginScreen), findsNothing);
      expect(find.text('欢迎来到仁爱校园'), findsNothing);
      await t.tap(
        find.descendant(
          of: find.byType(PrismLiquidDock),
          matching: find.text('设置'),
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('settings-login')));
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
      expect(
        find.byType(TjracLoginScreen, skipOffstage: false),
        findsOneWidget,
      );
      expect(t.widget<LoginView>(find.byType(LoginView)).showBack, isTrue);
      expect(t.widget<LoginView>(find.byType(LoginView)).showWelcome, isFalse);
      await t.tapAt(const Offset(30, 24));
      await t.pumpAndSettle();
      expect(find.byType(SettingsScreen), findsOneWidget);
      expect(state.refreshes, 0);
    },
  );

  testWidgets('keyboard collapses artwork without losing portal focus', (
    t,
  ) async {
    await launch(t);
    const url = 'https://jwgl.tjrac.edu.cn/xtgl/login_slogin.html';
    web.delegate.start(url);
    web.delegate.finish(url);
    web.controller.styled.complete();
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));
    await t.tap(find.byKey(const ValueKey('welcome-login-button')));
    await t.pump();
    await t.pump(const Duration(milliseconds: 450));

    final portal = find.byKey(const ValueKey('official-portal'));
    final original = t.element(portal);
    await t.tap(portal);
    await t.pump();
    final focus = Focus.of(original);
    expect(focus.hasPrimaryFocus, isTrue);
    expect(find.byType(AsciiDitherHeader), findsOneWidget);
    final initialPortalHeight = t.getSize(portal).height;
    expect(initialPortalHeight, greaterThanOrEqualTo(260));
    t.view.viewInsets = FakeViewPadding(bottom: 340);
    await t.pump();
    await t.pump(const Duration(milliseconds: 240));
    expect(t.getTopLeft(portal).dy, 48);
    expect(t.getSize(portal).height, initialPortalHeight);
    expect(t.element(portal), same(original));
    expect(focus.hasPrimaryFocus, isTrue);
    expect(portal.hitTestable(), findsOneWidget);
    expect(t.getBottomLeft(portal).dy, lessThanOrEqualTo(844 - 340));
    t.view.resetViewInsets();
    await t.pump(const Duration(milliseconds: 240));
    for (final size in [const Size(320, 560), const Size(640, 320)]) {
      t.view.physicalSize = size;
      await t.pump();
      expect(t.element(portal), same(original));
      expect(focus.hasPrimaryFocus, isTrue);
      expect(t.takeException(), isNull);
    }
  });

  testWidgets('reduced motion keeps the landscape static', (t) async {
    await t.pumpWidget(
      const MediaQuery(
        data: MediaQueryData(disableAnimations: true),
        child: AsciiDitherHeader(),
      ),
    );
    await t.pump(const Duration(seconds: 1));
    expect(t.binding.hasScheduledFrame, isFalse);
  });
}

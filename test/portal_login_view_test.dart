import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:renai_campus/app.dart';
import 'package:renai_campus/core/app_state.dart';
import 'package:renai_campus/core/models/course.dart';
import 'package:renai_campus/core/models/schedule_data.dart';
import 'package:renai_campus/core/ui/ascii_dither_header.dart';
import 'package:renai_campus/core/ui/prism_liquid_dock.dart';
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
  Future<Object> runJavaScriptReturningResult(String script) async {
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
    'startup waits for styles and replaces login with the four live tabs',
    (t) async {
      await launch(t);
      expect(find.byType(PrismLiquidDock), findsNothing);
      expect(
        t.widget<LoginView>(find.byType(LoginView)).showBack,
        isFalse,
      );
      expect(t.state<NavigatorState>(find.byType(Navigator)).canPop(), isFalse);
      expect(find.byType(EditableText), findsNothing);
      expect(find.textContaining('天津仁爱学院'), findsOneWidget);
      expect(find.textContaining('Cookie'), findsNothing);
      expect(find.byType(SingleChildScrollView), findsNothing);
      expect(web.controller.background, const Color(0xFFF6F5F0));
      const url = 'https://jwgl.tjrac.edu.cn/xtgl/login_slogin.html';
      web.delegate.start(url);
      web.delegate.finish(url);
      await t.pump();
      expect(
        t.widget<LoginView>(find.byType(LoginView)).loading,
        isTrue,
      );
      web.controller.styled.complete();
      await t.pump();
      await t.pump(const Duration(milliseconds: 300));
      expect(
        t.widget<LoginView>(find.byType(LoginView)).loading,
        isFalse,
      );

      await t.tap(find.byKey(const ValueKey('manual_login_sync')));
      await t.pumpAndSettle();
      expect(state.refreshes, 1);
      expect(find.byType(TjracLoginScreen, skipOffstage: false), findsNothing);
      expect(t.state<NavigatorState>(find.byType(Navigator)).canPop(), isFalse);
      final dock = find.byType(PrismLiquidDock);
      expect(t.widget<PrismLiquidDock>(dock).items.map((item) => item.label), [
        '今日',
        '课表',
        '校园',
        '设置',
      ]);
      expect(find.byType(TodayScreen), findsOneWidget);
      expect(find.text('校园功能'), findsOneWidget);
      expect(find.text('用水码 / 付款码').hitTestable(), findsOneWidget);
      expect(find.text('宿舍电费').hitTestable(), findsOneWidget);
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

  testWidgets('expired session opens login at the root', (t) async {
    state.signedIn = true;
    state.sessionExpired = true;
    await launch(t);
    expect(find.byType(PrismLiquidDock), findsNothing);
    expect(
      t.widget<LoginView>(find.byType(LoginView)).showBack,
      isFalse,
    );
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
    'saved session skips login and account switch can return to settings',
    (t) async {
      state.signedIn = true;
      await launch(t);
      expect(find.byType(PrismLiquidDock), findsOneWidget);
      expect(find.byType(TjracLoginScreen), findsNothing);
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
      expect(
        t.widget<LoginView>(find.byType(LoginView)).showBack,
        isTrue,
      );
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
    final portal = find.byKey(const ValueKey('official-portal'));
    final original = t.element(portal);
    await t.tap(portal);
    await t.pump();
    final focus = Focus.of(original);
    expect(focus.hasPrimaryFocus, isTrue);
    expect(find.byType(AsciiDitherHeader), findsOneWidget);
    expect(t.getSize(portal).height, greaterThanOrEqualTo(260));
    t.view.viewInsets = FakeViewPadding(bottom: 340);
    await t.pump();
    await t.pump(const Duration(milliseconds: 240));
    expect(t.getTopLeft(portal).dy, 48);
    expect(t.element(portal), same(original));
    expect(focus.hasPrimaryFocus, isTrue);
    expect(portal.hitTestable(), findsOneWidget);
    expect(t.getBottomLeft(portal).dy, lessThanOrEqualTo(844 - 340));
    t.view.resetViewInsets();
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

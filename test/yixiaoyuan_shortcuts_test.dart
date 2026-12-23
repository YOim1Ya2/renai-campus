import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:renai_campus/core/app_state.dart';
import 'package:renai_campus/core/platform/external_app_launcher.dart';
import 'package:renai_campus/features/campus/campus_screen.dart';
import 'package:renai_campus/features/campus/yixiaoyuan_shortcuts.dart';
import 'package:renai_campus/features/schedule/today_screen.dart';
import 'package:renai_campus/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Launcher implements ExternalAppLauncher {
  final launches = <String>[];
  final markets = <String>[];
  Future<LaunchResult> result = Future.value(LaunchResult.notInstalled);
  bool marketAvailable = true;

  @override
  Future<LaunchResult> launchPackage(String packageName) {
    launches.add(packageName);
    return result;
  }

  @override
  Future<bool> openAppMarket(String packageName) async {
    markets.add(packageName);
    return marketAvailable;
  }
}

void main() {
  const codes = '用水码 / 付款码';
  const power = '宿舍电费';
  const install = '前往应用商店下载';
  const manual = '请手动在应用商店搜索“易校园”下载';

  Future<void> render(WidgetTester tester, Widget child) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(body: child),
      ),
    );
  }

  Future<void> tap(WidgetTester tester, String text) async {
    final target = find.text(text);
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  for (final today in [true, false]) {
    testWidgets(
      '${today ? "Today" : "Campus"} launches both shortcuts without a portal session',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(390, 844);
        addTearDown(tester.view.reset);
        SharedPreferences.setMockInitialValues({});
        final state = AppState(await SharedPreferences.getInstance());
        addTearDown(state.dispose);
        final calls = <MethodCall>[];
        final feedback = <Object?>[];
        final messenger = tester.binding.defaultBinaryMessenger;
        messenger.setMockMethodCallHandler(
          const MethodChannel('renai_campus/external_app_launcher'),
          (call) async {
            calls.add(call);
            return 'launched';
          },
        );
        messenger.setMockMethodCallHandler(SystemChannels.platform, (
          call,
        ) async {
          if (call.method == 'HapticFeedback.vibrate') {
            feedback.add(call.arguments);
          }
          return null;
        });

        await render(
          tester,
          today ? TodayScreen(state: state, active: true, onOpen: (_) {}) : CampusScreen(state: state),
        );
        for (final label in [codes, power]) {
          await tap(tester, label);
          expect(calls.last.method, 'launchPackage');
          expect(calls.last.arguments, {'packageName': yixiaoyuanPackageName});
          expect(find.byType(BottomSheet), findsNothing);
          expect(find.byType(SnackBar), findsNothing);
        }
        expect(calls, hasLength(2));
        expect(feedback, List.filled(2, 'HapticFeedbackType.lightImpact'));
      },
    );
  }

  testWidgets('stacked shortcuts leave login reachable on a small phone', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 480);
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final state = AppState(await SharedPreferences.getInstance());
    addTearDown(state.dispose);
    await render(tester, TodayScreen(state: state, active: true, onOpen: (_) {}));
    expect(
      tester.getTopLeft(find.text(power)).dy,
      greaterThan(tester.getTopLeft(find.text(codes)).dy),
    );
    final login = find.byKey(const ValueKey('login-button'));
    await tester.ensureVisible(login);
    await tester.pumpAndSettle();
    expect(login.hitTestable(), findsOneWidget);
  });

  for (final available in [true, false]) {
    testWidgets('install sheet handles market availability $available', (
      tester,
    ) async {
      final launcher = _Launcher()..marketAvailable = available;
      await render(tester, YixiaoyuanShortcuts(launcher: launcher));
      await tap(tester, codes);
      final sheet = tester.widget<BottomSheet>(find.byType(BottomSheet));
      expect(sheet.backgroundColor, const Color(0xFFFCFBF8));
      final border = sheet.shape! as RoundedRectangleBorder;
      expect(border.side, const BorderSide(color: Color(0xFFE5E2D9)));
      expect(
        border.borderRadius,
        const BorderRadius.vertical(top: Radius.circular(20)),
      );
      expect(find.text('未检测到易校园'), findsOneWidget);
      expect(find.text('用水码与宿舍电费需通过易校园使用'), findsOneWidget);
      expect(launcher.markets, isEmpty);
      await tap(tester, install);
      expect(launcher.markets, [yixiaoyuanPackageName]);
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.text(manual), available ? findsNothing : findsOneWidget);
    });
  }

  testWidgets(
    'cancel closes the sheet without opening the market on a small screen',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 480);
      addTearDown(tester.view.reset);
      final launcher = _Launcher();
      await render(
        tester,
        SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: YixiaoyuanShortcuts(launcher: launcher),
        ),
      );
      await tap(tester, power);
      await tap(tester, '暂不安装');
      expect(find.byType(BottomSheet), findsNothing);
      expect(launcher.markets, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('a failed launch shows a retry message only', (tester) async {
    final launcher = _Launcher()..result = Future.value(LaunchResult.failed);
    await render(tester, YixiaoyuanShortcuts(launcher: launcher));
    await tap(tester, power);
    expect(find.text('暂时无法打开易校园，请稍后重试'), findsOneWidget);
    expect(find.byType(BottomSheet), findsNothing);
    expect(launcher.markets, isEmpty);
  });

  testWidgets('coalesces taps and ignores late results after disposal', (
    tester,
  ) async {
    final pending = Completer<LaunchResult>();
    final launcher = _Launcher()..result = pending.future;
    await render(tester, YixiaoyuanShortcuts(launcher: launcher));
    await tester.tap(find.text(codes));
    await tester.tap(find.text(power));
    expect(launcher.launches, [yixiaoyuanPackageName]);
    await tester.pumpWidget(const SizedBox.shrink());
    pending.complete(LaunchResult.notInstalled);
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}

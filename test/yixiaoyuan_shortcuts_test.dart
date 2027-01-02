import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:renai_campus/core/app_state.dart';
import 'package:renai_campus/core/platform/external_app_launcher.dart';
import 'package:renai_campus/core/ui/warm_glass_sheet.dart';
import 'package:renai_campus/core/ui/warm_grouped_card.dart';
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
  const rowTitle = '易校园';
  const rowSubtitle = '付款码 · 宿舍电费';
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

  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  testWidgets('Campus launches 易校园 external row without a portal session', (
    tester,
  ) async {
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
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'HapticFeedback.vibrate') {
        feedback.add(call.arguments);
      }
      return null;
    });

    await render(tester, CampusScreen(state: state));
    expect(find.text(rowTitle), findsOneWidget);
    expect(find.text(rowSubtitle), findsNothing);
    expect(find.byIcon(CupertinoIcons.qrcode), findsOneWidget);
    final arrow = tester.widget<Icon>(
      find.descendant(
        of: find.byKey(const ValueKey('campus-yixiaoyuan')),
        matching: find.byIcon(CupertinoIcons.arrow_up_right),
      ),
    );
    expect(arrow.size, 15);
    await tap(tester, find.byKey(const ValueKey('campus-yixiaoyuan')));
    expect(calls, hasLength(1));
    expect(calls.last.method, 'launchPackage');
    expect(calls.last.arguments, {'packageName': yixiaoyuanPackageName});
    expect(find.byType(WarmGlassSheet), findsNothing);
    expect(find.byType(SnackBar), findsNothing);
    expect(feedback, ['HapticFeedbackType.selectionClick']);
  });

  testWidgets('small phone today layout keeps login reachable without overflow', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 480);
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final state = AppState(await SharedPreferences.getInstance());
    addTearDown(state.dispose);
    await render(
      tester,
      TodayScreen(state: state, active: true, onOpen: (_) {}),
    );
    final login = find.byKey(const ValueKey('login-button'));
    await tester.ensureVisible(login);
    await tester.pumpAndSettle();
    expect(login.hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final available in [true, false]) {
    testWidgets('install sheet handles market availability $available', (
      tester,
    ) async {
      final launcher = _Launcher()..marketAvailable = available;
      await render(
        tester,
        WarmGroupedCard(child: YixiaoyuanExternalRow(launcher: launcher)),
      );
      await tap(tester, find.byKey(const ValueKey('campus-yixiaoyuan')));
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.byType(WarmGlassSheet), findsOneWidget);
      expect(find.byType(WarmGlassDragHandle), findsOneWidget);
      expect(find.text('未检测到易校园'), findsOneWidget);
      expect(find.text('付款码与宿舍电费需通过易校园使用'), findsOneWidget);
      expect(launcher.markets, isEmpty);
      await tap(tester, find.text(install));
      expect(launcher.markets, [yixiaoyuanPackageName]);
      expect(find.byType(WarmGlassSheet), findsNothing);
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
          child: WarmGroupedCard(
            child: YixiaoyuanExternalRow(launcher: launcher),
          ),
        ),
      );
      await tap(tester, find.byKey(const ValueKey('campus-yixiaoyuan')));
      await tap(tester, find.text('暂不安装'));
      expect(find.byType(WarmGlassSheet), findsNothing);
      expect(launcher.markets, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('a failed launch shows a retry message only', (tester) async {
    final launcher = _Launcher()..result = Future.value(LaunchResult.failed);
    await render(
      tester,
      WarmGroupedCard(child: YixiaoyuanExternalRow(launcher: launcher)),
    );
    await tap(tester, find.byKey(const ValueKey('campus-yixiaoyuan')));
    expect(find.text('暂时无法打开易校园，请稍后重试'), findsOneWidget);
    expect(find.byType(WarmGlassSheet), findsNothing);
    expect(launcher.markets, isEmpty);
  });

  testWidgets('coalesces taps and ignores late results after disposal', (
    tester,
  ) async {
    final pending = Completer<LaunchResult>();
    final launcher = _Launcher()..result = pending.future;
    await render(
      tester,
      WarmGroupedCard(child: YixiaoyuanExternalRow(launcher: launcher)),
    );
    final row = find.byKey(const ValueKey('campus-yixiaoyuan'));
    await tester.tap(row);
    await tester.tap(row);
    expect(launcher.launches, [yixiaoyuanPackageName]);
    await tester.pumpWidget(const SizedBox.shrink());
    pending.complete(LaunchResult.notInstalled);
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}

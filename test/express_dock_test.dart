import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:renai_campus/core/app_state.dart';
import 'package:renai_campus/core/platform/express_module_bridge.dart';
import 'package:renai_campus/core/ui/prism_liquid_dock.dart';
import 'package:renai_campus/features/express/express_dock.dart';
import 'package:renai_campus/features/shell/home_shell.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Bridge implements ExpressModuleBridge {
  final calls = <(int, String?)>[];
  Completer<bool>? deferred;
  bool success = true;

  @override
  Future<bool> openExpress({required int tab, String? platform}) {
    calls.add((tab, platform));
    return deferred?.future ?? Future.value(success);
  }
}

void main() {
  const entries = [
    ('拼多多身份码', 0, 'pdd'),
    ('拼多多待取', 1, 'pdd'),
    ('淘宝身份码', 0, 'taobao'),
    ('淘宝待取', 1, 'taobao'),
    ('全部快递', 1, null),
    ('账号设置', 2, null),
  ];
  final handle = find.byKey(const ValueKey('express-handle'));
  final panel = find.byKey(const ValueKey('express-panel'));
  final drag = find.byKey(const ValueKey('express-drag'));
  final dock = find.byType(PrismLiquidDock);
  final error = find.text('快递模块暂不可用');
  late _Bridge bridge;
  late StateSetter update;
  late int selected;
  late int haptics;
  late bool visible;
  late double above;
  late double scale;
  late bool disabled;

  setUp(() {
    bridge = _Bridge();
    selected = 0;
    haptics = 0;
    visible = true;
    above = 0;
    scale = 1;
    disabled = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'HapticFeedback.vibrate' &&
              call.arguments == 'HapticFeedbackType.lightImpact') {
            haptics++;
          }
          return null;
        });
  });

  Future<void> render(
    WidgetTester t, {
    Size size = const Size(390, 844),
  }) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = size;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(scale),
            disableAnimations: disabled,
          ),
          child: child!,
        ),
        home: StatefulBuilder(
          builder: (context, setState) {
            update = setState;
            return Scaffold(
              extendBody: true,
              body: ListView.builder(
                itemCount: 60,
                itemBuilder: (_, i) => SizedBox(height: 60, child: Text('行$i')),
              ),
              bottomNavigationBar: visible
                  ? Padding(
                      padding: EdgeInsets.only(bottom: above),
                      child: ExpressDock(
                        bridge: bridge,
                        dock: PrismLiquidDock(
                          index: selected,
                          onChanged: (value) =>
                              setState(() => selected = value),
                          items: const [
                            (icon: Icons.today_outlined, label: '今日'),
                            (icon: Icons.grid_view_outlined, label: '课表'),
                            (icon: Icons.account_balance_outlined, label: '校园'),
                            (icon: Icons.settings_outlined, label: '设置'),
                          ],
                        ),
                      ),
                    )
                  : null,
            );
          },
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  Future<void> open(WidgetTester t) async {
    await t.tap(handle);
    await t.pumpAndSettle();
    expect(panel, findsOneWidget);
  }

  void checkAnchor(WidgetTester t) {
    expect(
      t.getTopLeft(dock).dy - t.getBottomLeft(panel).dy,
      closeTo(12, 0.01),
    );
  }

  testWidgets(
    'two by two, one glass layer, focus, single haptic and no tap-through',
    (t) async {
      await render(t);
      final dockTop = t.getTopLeft(dock);
      expect(t.getSize(handle), const Size(56, 48));
      expect(t.getBottomLeft(handle).dy, dockTop.dy);
      expect(find.bySemanticsLabel('打开取件工具'), findsOneWidget);
      final spot = t.getCenter(handle);
      await t.tapAt(spot);
      await t.tapAt(spot);
      await t.pumpAndSettle();
      expect(haptics, 1);
      expect(handle, findsNothing);
      expect(panel, findsOneWidget);
      expect(t.getTopLeft(dock), dockTop);
      checkAnchor(t);
      expect(
        find.descendant(of: panel, matching: find.byType(BackdropFilter)),
        findsOneWidget,
      );
      expect(find.text('取件时出示'), findsNWidgets(2));
      expect(find.text('查看待取件'), findsNWidgets(2));
      expect(find.text('快捷取件工具'), findsNothing);
      expect(find.textContaining('顺丰'), findsNothing);
      for (final (title, _, _) in entries) {
        expect(find.text(title).hitTestable(), findsOneWidget);
      }
      expect(
        t.getTopLeft(find.text('拼多多身份码')).dy,
        t.getTopLeft(find.text('拼多多待取')).dy,
      );
      expect(
        t.getTopLeft(find.text('拼多多身份码')).dx,
        t.getTopLeft(find.text('淘宝身份码')).dx,
      );
      expect(
        Focus.of(t.element(find.byIcon(Icons.close_rounded))).hasFocus,
        isTrue,
      );
      await t.tapAt(t.getCenter(find.text('校园')));
      await t.pumpAndSettle();
      expect(panel, findsNothing);
      expect(selected, 0);
      expect(t.widget<InkWell>(handle).focusNode!.hasFocus, isTrue);
    },
  );

  testWidgets(
    'directional thresholds, backdrop, back, close button and dock drags',
    (t) async {
      await render(t);
      await t.dragFrom(t.getCenter(find.text('今日')), const Offset(176, 0));
      await t.pumpAndSettle();
      expect(selected, 2);
      expect(panel, findsNothing);
      await t.timedDrag(
        handle,
        const Offset(0, -22),
        const Duration(milliseconds: 600),
      );
      await t.pumpAndSettle();
      expect(panel, findsNothing);
      await t.timedDrag(
        handle,
        const Offset(0, -30),
        const Duration(milliseconds: 600),
      );
      await t.pumpAndSettle();
      expect(panel, findsOneWidget);
      await t.timedDrag(
        drag,
        const Offset(0, 38),
        const Duration(milliseconds: 600),
      );
      await t.pumpAndSettle();
      expect(panel, findsOneWidget);
      await t.drag(drag, const Offset(0, 70));
      await t.pumpAndSettle();
      expect(panel, findsNothing);
      await open(t);
      await t.tapAt(const Offset(35, 60));
      await t.pumpAndSettle();
      await open(t);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      await open(t);
      await t.tap(find.byTooltip('关闭取件工具'));
      await t.pumpAndSettle();
      expect(panel, findsNothing);
      expect(haptics, 4);
      expect(selected, 2);
    },
  );

  testWidgets(
    'each destination opens exactly once without changing the tab or list offset',
    (t) async {
      await render(t);
      await t.tap(find.text('设置'));
      await t.pumpAndSettle();
      await t.drag(find.byType(ListView), const Offset(0, -270));
      await t.pumpAndSettle();
      final position = t
          .state<ScrollableState>(find.byType(Scrollable))
          .position;
      final offset = position.pixels;
      expect(offset, greaterThan(0));
      for (final (title, tab, platform) in entries) {
        await open(t);
        await t.tap(find.text(title));
        await t.pumpAndSettle();
        expect(bridge.calls.single, (tab, platform));
        bridge.calls.clear();
        expect(panel, findsNothing);
        expect(selected, 3);
        expect(position.pixels, offset);
      }
    },
  );

  testWidgets(
    'pending launch blocks all actions synchronously and failure permits a retry',
    (t) async {
      await render(t);
      await open(t);
      bridge.deferred = Completer<bool>();
      await t.tap(find.text('拼多多身份码'));
      await t.tap(find.text('淘宝待取'));
      await t.pump();
      expect(bridge.calls, [(0, 'pdd')]);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      for (final target in t.widgetList<InkWell>(
        find.descendant(of: panel, matching: find.byType(InkWell)),
      )) {
        if (target.key != null) expect(target.onTap, isNull);
      }
      await t.tap(find.text('全部快递'));
      expect(bridge.calls, hasLength(1));
      bridge.deferred!.complete(false);
      await t.pumpAndSettle();
      expect(panel, findsOneWidget);
      expect(error.hitTestable(), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      bridge.deferred = null;
      await t.tap(find.text('全部快递'));
      await t.pumpAndSettle();
      expect(bridge.calls, [(0, 'pdd'), (1, null)]);
      expect(panel, findsNothing);
      expect(error, findsNothing);
    },
  );

  for (final answer in [true, false]) {
    testWidgets(
      'pending launch survives a new panel and ignores stale result $answer',
      (t) async {
        await render(t);
        await open(t);
        bridge.deferred = Completer<bool>();
        await t.tap(find.text('账号设置'));
        await t.pump();
        await t.binding.handlePopRoute();
        await t.pumpAndSettle();
        expect(handle, findsOneWidget);
        await t.tap(handle);
        await t.pump();
        await t.pump(const Duration(milliseconds: 300));
        expect(panel, findsOneWidget);
        expect(find.byType(CircularProgressIndicator), findsOneWidget);
        await t.tap(find.text('淘宝待取'));
        expect(bridge.calls, [(2, null)]);
        bridge.deferred!.complete(answer);
        await t.pumpAndSettle();
        expect(panel, findsOneWidget);
        expect(error, findsNothing);
        bridge.deferred = null;
        await t.tap(find.text('淘宝待取'));
        await t.pumpAndSettle();
        expect(bridge.calls, [(2, null), (1, 'taobao')]);
        expect(panel, findsNothing);
        expect(dock, findsOneWidget);
      },
    );
  }

  testWidgets(
    'removing the anchor dismisses only its own popup and ignores late callbacks',
    (t) async {
      await render(t);
      await open(t);
      bridge.deferred = Completer<bool>();
      await t.tap(find.text('淘宝身份码'));
      await t.pump();
      update(() => visible = false);
      await t.pumpAndSettle();
      expect(panel, findsNothing);
      bridge.deferred!.complete(true);
      await t.pumpAndSettle();
      expect(find.byType(ListView), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'anchor and safe margins follow rotation, split screen and dock movement',
    (t) async {
      t.view.padding = const FakeViewPadding(
        left: 12,
        top: 26,
        right: 8,
        bottom: 32,
      );
      await render(t);
      await open(t);
      checkAnchor(t);
      expect(t.getTopLeft(panel).dx, 28);
      expect(t.getTopRight(panel).dx, 390 - 24);
      t.view.physicalSize = const Size(740, 330);
      t.view.padding = const FakeViewPadding(
        left: 40,
        top: 12,
        right: 18,
        bottom: 10,
      );
      await t.pumpAndSettle();
      checkAnchor(t);
      expect(t.getTopLeft(panel).dy, greaterThanOrEqualTo(28));
      expect(t.getTopLeft(panel).dx, 56);
      expect(t.getTopRight(panel).dx, 740 - 34);
      update(() => above = 35);
      await t.pumpAndSettle();
      checkAnchor(t);
      expect(t.getSize(drag).height, 48);
      final pos = t.getTopLeft(drag);
      await t.drag(
        find.descendant(
          of: panel,
          matching: find.byType(SingleChildScrollView),
        ),
        const Offset(0, -400),
      );
      await t.pumpAndSettle();
      expect(t.getTopLeft(drag), pos);
      expect(find.text('账号设置').hitTestable(), findsOneWidget);
      await t.drag(
        find.descendant(
          of: panel,
          matching: find.byType(SingleChildScrollView),
        ),
        const Offset(0, 280),
      );
      await t.pumpAndSettle();
      expect(panel, findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'narrow display and double font size expose each action without clipping',
    (t) async {
      scale = 2;
      await render(t, size: const Size(290, 620));
      await open(t);
      checkAnchor(t);
      expect(
        t.getTopLeft(find.text('拼多多待取')).dy,
        greaterThan(t.getBottomLeft(find.text('拼多多身份码')).dy),
      );
      for (final (title, _, _) in entries) {
        final label = find.text(title);
        await t.ensureVisible(label);
        await t.pumpAndSettle();
        expect(label.hitTestable(), findsOneWidget);
        expect(MediaQuery.textScalerOf(t.element(label)).scale(16), 32);
        expect(t.widget<Text>(label).maxLines, isNull);
      }
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('reduced motion uses final position and static press feedback', (
    t,
  ) async {
    disabled = true;
    await render(t);
    await t.tap(handle);
    await t.pump();
    await t.pump();
    checkAnchor(t);
    expect(
      find.descendant(of: panel, matching: find.byType(AnimatedScale)),
      findsNothing,
    );
    expect(
      find.ancestor(of: panel, matching: find.byType(SlideTransition)),
      findsNothing,
    );
    expect(
      find.ancestor(of: panel, matching: find.byType(ScaleTransition)),
      findsNothing,
    );
    final action = find.text('拼多多待取');
    final material = find
        .ancestor(of: action, matching: find.byType(Material))
        .first;
    final before = t.widget<Material>(material).color;
    final gesture = await t.startGesture(t.getCenter(action));
    await t.pump(const Duration(milliseconds: 150));
    expect(t.widget<Material>(material).color, isNot(before));
    await gesture.cancel();
    await t.pump();
    expect(t.widget<Material>(material).color, before);
    expect(bridge.calls, isEmpty);
    await t.binding.handlePopRoute();
    await t.pump();
    await t.pump();
    expect(panel, findsNothing);
  });

  testWidgets('non Android keeps the original layout and no trigger', (
    t,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    try {
      await render(t);
      expect(handle, findsNothing);
      expect(
        t.getTopLeft(dock).dy - t.getTopLeft(find.byType(ExpressDock)).dy,
        24,
      );
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
  testWidgets(
    'short slow motion is not a tap, a fast flick can clear either threshold',
    (t) async {
      await render(t);
      await t.timedDrag(
        handle,
        const Offset(0, -14),
        const Duration(milliseconds: 450),
      );
      await t.pumpAndSettle();
      expect(panel, findsNothing);
      await t.fling(handle, const Offset(0, -22), 900);
      await t.pumpAndSettle();
      expect(panel, findsOneWidget);
      await t.fling(drag, const Offset(0, 35), 1000);
      await t.pumpAndSettle();
      expect(panel, findsNothing);
      expect(haptics, 1);
    },
  );

  testWidgets(
    'the app shell reaches the Android channel, retry works after an exception',
    (t) async {
      SharedPreferences.setMockInitialValues({});
      final state = AppState(await SharedPreferences.getInstance());
      addTearDown(state.dispose);
      const channel = MethodChannel('renai_campus/express_module');
      final calls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            calls.add(call);
            if (calls.length == 1) throw PlatformException(code: 'unavailable');
            return true;
          });
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(390, 844);
      addTearDown(t.view.reset);
      await t.pumpWidget(MaterialApp(home: HomeShell(state: state)));
      await t.pumpAndSettle();
      await open(t);
      checkAnchor(t);
      await t.tap(find.text('淘宝待取'));
      await t.pumpAndSettle();
      expect(error, findsOneWidget);
      await t.tap(find.text('全部快递'));
      await t.pumpAndSettle();
      expect(calls.map((call) => call.arguments), [
        {'tab': 1, 'platform': 'taobao'},
        {'tab': 1, 'platform': null},
      ]);
      expect(panel, findsNothing);
      expect(find.byType(HomeShell), findsOneWidget);
      expect(t.widget<PrismLiquidDock>(dock).index, 0);
    },
  );
  testWidgets('a collapsed split window never overflows the fixed drag area', (
    t,
  ) async {
    await render(t);
    await open(t);
    t.view.padding = const FakeViewPadding(top: 24, bottom: 24);
    t.view.physicalSize = const Size(640, 185);
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(panel, findsNothing);
    t.view.physicalSize = const Size(390, 800);
    await t.pumpAndSettle();
    await open(t);
    checkAnchor(t);
  });
}

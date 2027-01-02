import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:renai_campus/core/app_state.dart';
import 'package:renai_campus/core/platform/express_module_bridge.dart';
import 'package:renai_campus/core/ui/dot_matrix_loader.dart';
import 'package:renai_campus/core/ui/paper_haptics.dart';
import 'package:renai_campus/core/ui/prism_liquid_dock.dart';
import 'package:renai_campus/core/ui/warm_glass_sheet.dart';
import 'package:renai_campus/features/express/express_dock.dart';
import 'package:renai_campus/features/shell/home_shell.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Bridge implements ExpressModuleBridge {
  final calls = <(int, String?)>[];
  Completer<bool>? deferred;
  bool success = true;

  @override
  Future<bool> openExpress({
    required int tab,
    String? platform,
    bool? isDark,
  }) {
    calls.add((tab, platform));
    return deferred?.future ?? Future.value(success);
  }
}

void main() {
  const entries = [
    ('拼多多身份码', 'express-pddCode', 0, 'pdd'),
    ('拼多多待取', 'express-pddPickup', 1, 'pdd'),
    ('淘宝身份码', 'express-taobaoCode', 0, 'taobao'),
    ('淘宝待取', 'express-taobaoPickup', 1, 'taobao'),
    ('全部快递', 'express-all', 1, null),
    ('账号设置', 'express-settings', 2, null),
  ];
  final trigger = find.byKey(const ValueKey('today-express'));
  final anchor = GlobalKey<ExpressDockState>();
  final panel = find.byKey(const ValueKey('express-panel'));
  final dock = find.byType(PrismLiquidDock);
  final error = find.text('快递模块暂不可用');
  late _Bridge bridge;
  late StateSetter update;
  late int selected;
  late int haptics;
  late int tickHaptics;
  late bool visible;
  late double above;
  late double scale;
  late bool disabled;

  setUp(() {
    bridge = _Bridge();
    selected = 0;
    haptics = 0;
    tickHaptics = 0;
    visible = true;
    above = 0;
    scale = 1;
    disabled = false;
    PaperHaptics.setStrength(HapticStrength.strong);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'HapticFeedback.vibrate') {
            if (call.arguments == 'HapticFeedbackType.lightImpact') {
              haptics++;
            } else if (call.arguments == 'HapticFeedbackType.selectionClick') {
              tickHaptics++;
            }
          }
          return null;
        });
  });

  tearDown(() {
    PaperHaptics.setStrength(HapticStrength.medium);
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
              body: Column(
                children: [
                  ExpressAction(
                    onOpen: (source) =>
                        anchor.currentState?.open(source: source) ??
                        Future<void>.value(),
                    builder: (express) => Opacity(
                      key: const ValueKey('today-express-opacity'),
                      opacity: express.isMorphing ? 0.0 : 1.0,
                      child: KeyedSubtree(
                        key: express.sourceKey,
                        child: TextButton(
                          key: const ValueKey('today-express'),
                          onPressed: () => express.launch(),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SizedBox.square(
                                key: express.iconKey,
                                dimension: 22,
                                child: const Icon(
                                  CupertinoIcons.cube_box,
                                  size: 20,
                                  color: Color(0xFF435B73),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text('快递取件', key: express.titleKey),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: ListView.builder(
                      itemCount: 60,
                      itemBuilder: (_, i) =>
                          SizedBox(height: 60, child: Text('行$i')),
                    ),
                  ),
                ],
              ),
              bottomNavigationBar: visible
                  ? Padding(
                      padding: EdgeInsets.only(bottom: above),
                      child: ExpressDock(
                        key: anchor,
                        bridge: bridge,
                        dock: PrismLiquidDock(
                          index: selected,
                          onChanged: (value) =>
                              setState(() => selected = value),
                          items: const [
                            (
                              icon: Icons.wb_sunny_outlined,
                              activeIcon: Icons.wb_sunny_rounded,
                              label: '今日',
                            ),
                            (
                              icon: Icons.calendar_month_outlined,
                              activeIcon: Icons.calendar_month_rounded,
                              label: '课表',
                            ),
                            (
                              icon: Icons.account_balance_outlined,
                              activeIcon: Icons.account_balance_rounded,
                              label: '校园',
                            ),
                            (
                              icon: Icons.settings_outlined,
                              activeIcon: Icons.settings_rounded,
                              label: '设置',
                            ),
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
    await t.tap(trigger);
    await t.pumpAndSettle();
    expect(panel, findsOneWidget);
  }

  void checkCentered(WidgetTester t) {
    final screen = t.view.physicalSize / t.view.devicePixelRatio;
    final rect = t.getRect(panel);
    expect(rect.center.dx, closeTo(screen.width / 2, 1.0));
    expect(rect.left, greaterThanOrEqualTo(19.5));
    expect(rect.right, lessThanOrEqualTo(screen.width - 19.5));
    expect(rect.width, lessThanOrEqualTo(400.5));
    expect(rect.top, greaterThanOrEqualTo(0));
    expect(rect.bottom, lessThanOrEqualTo(screen.height));
  }

  testWidgets(
    'centered morph card, pure header, 2x2+2 keys, single haptic and no tap-through',
    (t) async {
      await render(t);
      final dockTop = t.getTopLeft(dock);
      expect(find.byKey(const ValueKey('express-handle')), findsNothing);
      expect(find.byKey(const ValueKey('express-drag')), findsNothing);
      expect(t.getTopLeft(find.byType(ExpressDock)), dockTop);
      final spot = t.getCenter(trigger);
      await t.tapAt(spot);
      await t.tapAt(spot);
      await t.pumpAndSettle();
      expect(haptics, 1);
      expect(trigger.hitTestable(), findsNothing);
      expect(panel, findsOneWidget);
      expect(
        t
            .widget<Opacity>(
              find.byKey(const ValueKey('today-express-opacity')),
            )
            .opacity,
        0.0,
      );
      expect(t.getTopLeft(dock), dockTop);
      checkCentered(t);
      // WarmMorphCardDialog uses skipBlur: true backdrop and a pure no-close header.
      expect(
        find.descendant(of: panel, matching: find.byType(BackdropFilter)),
        findsNothing,
      );
      expect(find.byType(WarmGlassDragHandle), findsNothing);
      expect(find.byKey(const ValueKey('express-drag')), findsNothing);
      expect(find.byIcon(CupertinoIcons.xmark), findsNothing);
      expect(find.byType(WarmGlassBackdrop), findsOneWidget);
      expect(
        find.descendant(of: panel, matching: find.text('快递取件')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: panel,
          matching: find.byIcon(CupertinoIcons.cube_box),
        ),
        findsNWidgets(3),
      );
      expect(
        find.descendant(
          of: panel,
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is SizedBox && widget.width == 24 && widget.height == 24,
          ),
        ),
        findsNWidgets(5),
      );
      expect(
        find.descendant(
          of: panel,
          matching: find.byIcon(CupertinoIcons.qrcode),
        ),
        findsNWidgets(2),
      );
      expect(
        find.descendant(
          of: panel,
          matching: find.byIcon(CupertinoIcons.cube_box),
        ),
        findsNWidgets(3),
      );
      for (final (_, keyName, tab, _) in entries.take(4)) {
        final shortcut = find.byKey(ValueKey(keyName));
        expect(
          find.descendant(
            of: shortcut,
            matching: find.byIcon(
              tab == 0 ? CupertinoIcons.qrcode : CupertinoIcons.cube_box,
            ),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(of: shortcut, matching: find.byType(DecoratedBox)),
          findsNothing,
        );
      }
      expect(find.text('快捷取件工具'), findsNothing);
      expect(find.textContaining('顺丰'), findsNothing);
      for (final (title, keyName, _, _) in entries) {
        expect(find.byKey(ValueKey(keyName)), findsOneWidget);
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
      // Tapping underlying dock tab dismisses via backdrop without switching tabs.
      await t.tapAt(t.getCenter(find.text('校园')));
      await t.pumpAndSettle();
      expect(panel, findsNothing);
      expect(selected, 0);
      expect(trigger.hitTestable(), findsOneWidget);
      expect(
        t
            .widget<Opacity>(
              find.byKey(const ValueKey('today-express-opacity')),
            )
            .opacity,
        1.0,
      );
    },
  );

  testWidgets(
    'shared express header morphs 22px icon into 24px header and restores source',
    (t) async {
      await render(t);
      final sourceCube = find.descendant(
        of: trigger,
        matching: find.byIcon(CupertinoIcons.cube_box),
      );
      expect(sourceCube, findsOneWidget);
      expect(t.widget<Icon>(sourceCube).size, 20);
      expect(t.widget<Icon>(sourceCube).color, const Color(0xFF435B73));
      expect(
        find.ancestor(
          of: sourceCube,
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is SizedBox && widget.width == 22 && widget.height == 22,
          ),
        ),
        findsOneWidget,
      );

      await t.tap(trigger);
      await t.pump();
      await t.pump(const Duration(milliseconds: 100));
      final sharedIcon = find.byKey(const ValueKey('warm-morph-shared-icon'));
      expect(sharedIcon, findsOneWidget);
      expect(t.getSize(sharedIcon), const Size(22, 22));
      final scale = t.widget<Transform>(sharedIcon).transform.entry(0, 0);
      expect(scale, inInclusiveRange(1.0, 24 / 22));
      expect(
        t
            .widget<Opacity>(
              find.byKey(const ValueKey('today-express-opacity')),
            )
            .opacity,
        0.0,
      );

      await t.pumpAndSettle();
      expect(sharedIcon, findsNothing);
      expect(
        find.descendant(
          of: panel,
          matching: find.byIcon(CupertinoIcons.cube_box),
        ),
        findsNWidgets(3),
      );
      expect(
        find.descendant(
          of: panel,
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is SizedBox && widget.width == 24 && widget.height == 24,
          ),
        ),
        findsNWidgets(5),
      );
      expect(
        t
            .widget<Opacity>(
              find.byKey(const ValueKey('today-express-opacity')),
            )
            .opacity,
        0.0,
      );

      await t.tapAt(const Offset(12, 12));
      await t.pump();
      await t.pump(const Duration(milliseconds: 100));
      expect(sharedIcon, findsOneWidget);
      expect(
        t
            .widget<Opacity>(
              find.byKey(const ValueKey('today-express-opacity')),
            )
            .opacity,
        0.0,
      );
      await t.pumpAndSettle();
      expect(sharedIcon, findsNothing);
      expect(
        t
            .widget<Opacity>(
              find.byKey(const ValueKey('today-express-opacity')),
            )
            .opacity,
        1.0,
      );
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'backdrop tap, system back and dock drags behave without interference',
    (t) async {
      await render(t);
      await t.dragFrom(t.getCenter(find.text('今日')), const Offset(176, 0));
      await t.pumpAndSettle();
      expect(selected, 2);
      expect(panel, findsNothing);
      await open(t);
      await t.tapAt(const Offset(12, 12));
      await t.pumpAndSettle();
      expect(panel, findsNothing);
      await open(t);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(panel, findsNothing);
      expect(haptics, 2);
      expect(selected, 2);
      expect(
        t
            .widget<Opacity>(
              find.byKey(const ValueKey('today-express-opacity')),
            )
            .opacity,
        1.0,
      );
    },
  );

  testWidgets(
    'native launch immediately removes card and restores source tile visibility without reverse animation',
    (t) async {
      await render(t);
      await open(t);
      expect(
        t
            .widget<Opacity>(
              find.byKey(const ValueKey('today-express-opacity')),
            )
            .opacity,
        0.0,
      );
      await t.tap(find.byKey(const ValueKey('express-pddCode')));
      // Single pump (no 270ms reverse transition): card is already gone and
      // source tile is immediately restored to opacity 1.0 before onPause.
      await t.pump();
      expect(bridge.calls.single, (0, 'pdd'));
      expect(panel, findsNothing);
      expect(ExpressDockState.hasActivePanel, isFalse);
      expect(
        t
            .widget<Opacity>(
              find.byKey(const ValueKey('today-express-opacity')),
            )
            .opacity,
        1.0,
      );
      expect(trigger.hitTestable(), findsOneWidget);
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
      for (final (title, keyName, tab, platform) in entries) {
        await open(t);
        expect(find.byKey(ValueKey(keyName)), findsOneWidget);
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
      expect(find.byType(DotMatrixLoader), findsOneWidget);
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
      expect(find.byType(DotMatrixLoader), findsNothing);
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
        expect(trigger, findsOneWidget);
        await t.tap(trigger);
        await t.pump();
        await t.pump(const Duration(milliseconds: 350));
        expect(panel, findsOneWidget);
        expect(find.byType(DotMatrixLoader), findsOneWidget);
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
    'centered card and safe margins follow rotation, split screen and dock movement',
    (t) async {
      t.view.padding = const FakeViewPadding(
        left: 12,
        top: 26,
        right: 8,
        bottom: 32,
      );
      await render(t);
      await open(t);
      checkCentered(t);
      t.view.physicalSize = const Size(740, 330);
      t.view.padding = const FakeViewPadding(
        left: 40,
        top: 12,
        right: 18,
        bottom: 10,
      );
      await t.pumpAndSettle();
      checkCentered(t);
      expect(t.getTopLeft(panel).dy, greaterThanOrEqualTo(12));
      update(() => above = 35);
      await t.pumpAndSettle();
      checkCentered(t);
      await t.drag(
        find.descendant(
          of: panel,
          matching: find.byType(SingleChildScrollView),
        ),
        const Offset(0, -400),
      );
      await t.pumpAndSettle();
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
      checkCentered(t);
      expect(
        t.getTopLeft(find.text('拼多多待取')).dy,
        greaterThan(t.getBottomLeft(find.text('拼多多身份码')).dy),
      );
      for (final (title, _, _, _) in entries) {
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
    await t.tap(trigger);
    await t.pump();
    await t.pump();
    checkCentered(t);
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

  testWidgets('non Android has no reserved dock gap', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    try {
      await render(t);
      expect(find.byKey(const ValueKey('express-handle')), findsNothing);
      expect(
        t.getTopLeft(dock).dy - t.getTopLeft(find.byType(ExpressDock)).dy,
        0,
      );
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets(
    'the app shell hides Today source while morphing, removes Campus duplicate, reaches Android channel, retries on error, and restores tile on launch',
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
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null),
      );
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(390, 844);
      addTearDown(t.view.reset);
      await t.pumpWidget(MaterialApp(home: HomeShell(state: state)));
      await t.pumpAndSettle();
      PaperHaptics.setStrength(HapticStrength.strong);
      haptics = 0;
      tickHaptics = 0;

      // Open from Today tile: Today tile hides while morphing, Campus no longer duplicates express.
      await open(t);
      expect(haptics, 1);
      expect(tickHaptics, 0);
      checkCentered(t);
      final todayOpacity = t.widget<Opacity>(
        find.byKey(const ValueKey('today-express-opacity')),
      );
      expect(todayOpacity.opacity, 0.0);
      expect(
        find.byKey(const ValueKey('campus-express'), skipOffstage: false),
        findsNothing,
      );

      // Failure keeps card open with floating error message; retry launches & detaches immediately.
      await t.tap(find.text('淘宝待取'));
      await t.pumpAndSettle();
      expect(error.hitTestable(), findsOneWidget);
      await t.tap(find.text('全部快递'));
      await t.pump();
      expect(calls.map((call) => call.arguments), [
        {'tab': 1, 'platform': 'taobao', 'isDark': false},
        {'tab': 1, 'platform': null, 'isDark': false},
      ]);
      expect(panel, findsNothing);
      final restoredTodayOpacity = t.widget<Opacity>(
        find.byKey(const ValueKey('today-express-opacity')),
      );
      expect(restoredTodayOpacity.opacity, 1.0);
      expect(find.byType(HomeShell), findsOneWidget);
      expect(t.widget<PrismLiquidDock>(dock).index, 0);
    },
  );

  testWidgets('a collapsed split window never overflows the floating card', (
    t,
  ) async {
    await render(t);
    await open(t);
    t.view.padding = const FakeViewPadding(top: 24, bottom: 24);
    t.view.physicalSize = const Size(640, 185);
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(panel, findsOneWidget);
    t.view.physicalSize = const Size(390, 800);
    await t.pumpAndSettle();
    checkCentered(t);
  });
}

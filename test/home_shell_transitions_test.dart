import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:renai_campus/app.dart';
import 'package:renai_campus/core/app_state.dart';
import 'package:renai_campus/core/ui/fade_indexed_stack.dart';
import 'package:renai_campus/core/ui/prism_liquid_dock.dart';
import 'package:renai_campus/features/settings/settings_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _SignedInState extends AppState {
  _SignedInState(super.prefs);

  @override
  bool get hasSession => true;
}

void main() {
  testWidgets(
    'reduced motion applies to the dock and active page immediately',
    (t) async {
      SharedPreferences.setMockInitialValues({});
      final state = _SignedInState(await SharedPreferences.getInstance());
      addTearDown(state.dispose);
      await t.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: RenaiApp(state: state),
        ),
      );
      await t.pumpAndSettle();
      final dock = find.byType(PrismLiquidDock);
      await t.tap(find.descendant(of: dock, matching: find.text('设置')));
      await t.pump();
      expect(find.byType(SettingsScreen), findsOneWidget);
      final fade = find
          .descendant(
            of: find.byType(FadeIndexedStack),
            matching: find.byType(FadeTransition),
          )
          .first;
      expect(t.widget<FadeTransition>(fade).opacity.value, 1);
      final labels = find.descendant(
        of: dock,
        matching: find.byType(AnimatedOpacity),
      );
      expect(
        t.widgetList<AnimatedOpacity>(labels).map((label) => label.duration),
        everyElement(Duration.zero),
      );
      // Let the focus change rebuild the layout without advancing the clock.
      await t.pump();
      expect(t.binding.transientCallbackCount, 0);
    },
  );

  testWidgets('both headers and actions fade with their pages under one dock', (
    t,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final state = _SignedInState(await SharedPreferences.getInstance());
    addTearDown(state.dispose);
    await t.pumpWidget(RenaiApp(state: state));
    final dock = find.byType(PrismLiquidDock);
    final original = t.widget<PrismLiquidDock>(dock);
    final stack = find.byType(FadeIndexedStack);
    Finder tab(String label) =>
        find.descendant(of: dock, matching: find.text(label));
    FadeTransition fadeOf(Finder child) =>
        t.element(child).findAncestorWidgetOfExactType<FadeTransition>()!;

    await t.tap(tab('课表'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 80));
    final today = find.descendant(of: stack, matching: find.text('今日'));
    final picker = find.byKey(const ValueKey('schedule-week-picker'));
    final outgoing = fadeOf(today);
    final incoming = fadeOf(picker);
    expect(fadeOf(find.byKey(const ValueKey('refresh-今日'))), same(outgoing));
    expect(fadeOf(find.byKey(const ValueKey('refresh-课表'))), same(incoming));
    expect(outgoing.opacity.value, inExclusiveRange(0, 1));
    expect(incoming.opacity.value, inExclusiveRange(0, 1));

    for (final label in ['校园', '今日', '设置']) {
      await t.tap(tab(label));
      await t.pump();
      await t.pump(const Duration(milliseconds: 30));
      expect(t.widget<PrismLiquidDock>(dock), same(original));
    }
    await t.pumpAndSettle();
    expect(t.widget<PrismLiquidDock>(dock).index, 3);
    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(today, findsNothing);
    expect(picker, findsNothing);
  });

  testWidgets(
    'the live dock keeps the settings scroll position across a drag and tap',
    (t) async {
      SharedPreferences.setMockInitialValues({});
      final state = _SignedInState(await SharedPreferences.getInstance());
      addTearDown(state.dispose);
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(390, 720);
      addTearDown(t.view.reset);

      await t.pumpWidget(RenaiApp(state: state));
      final dock = find.byType(PrismLiquidDock);
      final originalDock = t.widget<PrismLiquidDock>(dock);
      Finder tab(String label) =>
          find.descendant(of: dock, matching: find.text(label));
      final items = t.widget<PrismLiquidDock>(dock).items;
      expect(items.map((item) => item.label), ['今日', '课表', '校园', '设置']);
      expect(items.map((item) => item.icon), [
        CupertinoIcons.sun_max,
        CupertinoIcons.calendar,
        CupertinoIcons.compass,
        CupertinoIcons.gear_alt,
      ]);
      expect(items.map((item) => item.activeIcon), [
        CupertinoIcons.sun_max_fill,
        CupertinoIcons.calendar_today,
        CupertinoIcons.compass_fill,
        CupertinoIcons.gear_alt_fill,
      ]);
      await t.tap(tab('设置'));
      await t.pumpAndSettle();
      final scroll = find
          .descendant(
            of: find.byType(SettingsScreen),
            matching: find.byType(Scrollable),
          )
          .first;
      await t.drag(scroll, const Offset(0, -200));
      await t.pumpAndSettle();
      final position = t.state<ScrollableState>(scroll).position;
      final saved = position.pixels;
      expect(saved, greaterThan(0));

      final gesture = await t.startGesture(t.getCenter(tab('设置')));
      await gesture.moveTo(t.getCenter(tab('校园')));
      await gesture.up();
      await t.pump();
      expect(t.widget<PrismLiquidDock>(dock), same(originalDock));
      final stack = find.byType(FadeIndexedStack);
      expect(t.widget<FadeIndexedStack>(stack).index, 2);
      final fade = find
          .descendant(of: stack, matching: find.byType(FadeTransition))
          .first;
      await t.pump(const Duration(milliseconds: 60));
      expect(
        t.widget<FadeTransition>(fade).opacity.value,
        inExclusiveRange(0, 1),
      );
      await t.tap(tab('设置'));
      await t.pumpAndSettle();
      expect(t.state<ScrollableState>(scroll).position, same(position));
      expect(position.pixels, saved);
    },
  );
}

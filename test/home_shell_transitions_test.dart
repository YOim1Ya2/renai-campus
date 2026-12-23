import 'package:flutter/widgets.dart';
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
      Finder tab(String label) =>
          find.descendant(of: dock, matching: find.text(label));
      expect(t.widget<PrismLiquidDock>(dock).items.map((item) => item.label), [
        '今日',
        '课表',
        '校园',
        '设置',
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

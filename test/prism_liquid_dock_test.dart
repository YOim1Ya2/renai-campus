import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:renai_campus/core/ui/prism_liquid_dock.dart';

void main() {
  testWidgets(
    'Prism dock keeps WCAG AA contrast, guards tap stretch and breaks out on drag',
    (tester) async {
      final changes = <int>[];
      var index = 0;
      const icon = IconData(0x2600);
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: MediaQuery(
            data: const MediaQueryData(padding: EdgeInsets.only(bottom: 24)),
            child: Align(
              alignment: Alignment.bottomCenter,
              child: SizedBox(
                width: 360,
                child: StatefulBuilder(
                  builder: (context, setState) => PrismLiquidDock(
                    index: index,
                    items: const [
                      (icon: icon, label: '今日'),
                      (icon: icon, label: '课表'),
                      (icon: icon, label: '校园'),
                      (icon: icon, label: '设置'),
                    ],
                    onChanged: (value) {
                      changes.add(value);
                      setState(() => index = value);
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      expect(tester.getSize(find.byType(PrismLiquidDock)).height, 64 + 12 + 24);
      final lens = find.byKey(const ValueKey('dock-lens'));
      final breakout = find.byKey(const ValueKey('dock-breakout-lens'));
      double scale(int axis) =>
          tester.widget<Transform>(lens).transform.entry(axis, axis);
      Color labelColor(String label) =>
          tester.widget<Text>(find.text(label)).style!.color!;

      // Unselected ink (#6E6C66) maintains >= 4.5:1 contrast on light glass dock.
      final muted = labelColor('课表');
      expect(muted, const Color(0xFF6E6C66));
      final glass =
          (tester
                      .widget<DecoratedBox>(
                        find.descendant(
                          of: find.byType(BackdropFilter).first,
                          matching: find.byType(DecoratedBox),
                        ),
                      )
                      .decoration
                  as BoxDecoration)
              .gradient!
              .colors
              .last;
      final surface = Color.alphaBlend(glass, const Color(0xFFF6F5F0));
      expect(
        (surface.computeLuminance() + .05) / (muted.computeLuminance() + .05),
        greaterThanOrEqualTo(4.5),
      );

      // Selected ink layer uses crisp #181816 clipped to the capsule.
      final selectedIcons = tester
          .widgetList<Icon>(find.byType(Icon))
          .where((w) => w.color == const Color(0xFF181816));
      expect(selectedIcons, hasLength(4));

      // Resting state has no breakout crystal lens active.
      expect(breakout, findsNothing);

      // Quick tap must not stretch horizontally (_held guard preserved).
      await tester.tap(find.text('课表'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 52));
      expect(scale(0), 1);
      expect(scale(1), 1);
      await tester.pumpAndSettle();
      expect(scale(0), 1);
      expect(scale(1), 1);
      for (final label in ['校园', '设置', '今日']) {
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
      }
      expect(changes, [1, 2, 3, 0]);

      // Hold & drag activates breakout crystal lens larger than dock frame.
      final start = tester.getCenter(find.text('今日'));
      final end = tester.getCenter(find.text('校园'));
      final drag = await tester.startGesture(start);
      await tester.pumpAndSettle();
      expect(scale(0), closeTo(1.035, .001));
      expect(breakout, findsOneWidget);
      expect(tester.getSize(breakout).height, greaterThan(64));
      await drag.moveTo(end + const Offset(22, 0));
      await tester.pumpAndSettle();
      expect(changes.last, 0);
      await drag.up();
      await tester.pumpAndSettle();
      expect(changes, [1, 2, 3, 0, 2]);
      expect(breakout, findsNothing);

      // Cancelling a drag reverts cleanly without committing selection.
      final cancelled = await tester.startGesture(end);
      await cancelled.moveTo(start);
      await tester.pumpAndSettle();
      await cancelled.cancel();
      await tester.pumpAndSettle();
      expect(changes, [1, 2, 3, 0, 2]);
      expect(breakout, findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}

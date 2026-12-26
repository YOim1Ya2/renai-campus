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

      // Hold & drag activates compact squircle breakout crystal lens (+3px Y, +3px X per side).
      final start = tester.getCenter(find.text('今日'));
      final end = tester.getCenter(find.text('校园'));
      final drag = await tester.startGesture(start);
      await tester.pumpAndSettle();
      expect(scale(0), closeTo(1.035, .001));
      expect(scale(1), closeTo(1.035, .001));
      expect(breakout, findsOneWidget);
      final breakoutSize = tester.getSize(breakout);
      expect(breakoutSize.height, closeTo(64 + 6, .01));
      // 360px total - 40px margins - 8px track inset = 312px / 4 = 78px slot (+6px = 84px).
      expect(breakoutSize.width, closeTo(78 + 6, .01));

      // Verify squircle corner radii (19px drag lens, 17px resting inner capsule).
      final restingDecoration =
          tester
                  .widget<DecoratedBox>(
                    find.descendant(
                      of: lens,
                      matching: find.byType(DecoratedBox),
                    ),
                  )
                  .decoration
              as BoxDecoration;
      expect(
        restingDecoration.borderRadius,
        const BorderRadius.all(Radius.circular(17)),
      );
      final breakoutClip = tester.widget<ClipRRect>(
        find.descendant(of: breakout, matching: find.byType(ClipRRect)),
      );
      expect(
        (breakoutClip.borderRadius as BorderRadius).topLeft.x,
        closeTo(19.0, 0.01),
      );

      // Fast horizontal drag triggers volume-conserving jelly stretch (X up, Y down).
      final step = (end - start) / 4;
      for (var i = 1; i <= 4; i++) {
        await drag.moveTo(
          start + step * i.toDouble(),
          timeStamp: Duration(milliseconds: 16 * i),
        );
        await tester.pump(const Duration(milliseconds: 16));
      }
      final dragScaleX = scale(0);
      final dragScaleY = scale(1);
      expect(dragScaleX, greaterThan(1.035));
      expect(dragScaleX, lessThanOrEqualTo(1.11));
      expect(dragScaleY, lessThan(1.035));
      expect(dragScaleY, greaterThanOrEqualTo(0.94));

      // Wait briefly for drag-idle spring rebound: X/Y oscillate anti-phase and settle.
      await tester.pump(const Duration(milliseconds: 150));
      expect(scale(0), inInclusiveRange(0.95, 1.11));
      expect(scale(1), inInclusiveRange(0.94, 1.08));
      await tester.pumpAndSettle();
      expect(scale(0), closeTo(1.035, .002));
      expect(scale(1), closeTo(1.035, .002));

      await drag.moveTo(end + const Offset(22, 0));
      await tester.pumpAndSettle();
      expect(changes.last, 0);
      await drag.up();
      await tester.pumpAndSettle();
      expect(changes, [1, 2, 3, 0, 2]);
      expect(breakout, findsNothing);
      expect(scale(0), closeTo(1.0, .002));
      expect(scale(1), closeTo(1.0, .002));
      expect(tester.binding.transientCallbackCount, 0);

      // Cancelling a drag reverts cleanly without committing selection.
      final cancelled = await tester.startGesture(end);
      await cancelled.moveTo(start);
      await tester.pumpAndSettle();
      await cancelled.cancel();
      await tester.pumpAndSettle();
      expect(changes, [1, 2, 3, 0, 2]);
      expect(breakout, findsNothing);
      expect(tester.binding.transientCallbackCount, 0);
      expect(tester.takeException(), isNull);
    },
  );
}

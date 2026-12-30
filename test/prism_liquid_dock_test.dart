import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:renai_campus/core/ui/prism_liquid_dock.dart';
import 'package:renai_campus/core/ui/reduced_glass.dart';
import 'package:renai_campus/theme/app_theme.dart';

void main() {
  testWidgets(
    'Prism dock keeps WCAG AA contrast, guards tap stretch and breaks out on drag',
    (tester) async {
      final changes = <int>[];
      var index = 0;
      const icon = IconData(0x2600);
      const activeIcon = IconData(0x2605);
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: MediaQuery(
            data: const MediaQueryData(
              padding: EdgeInsets.only(bottom: 24),
              viewPadding: EdgeInsets.only(bottom: 24),
            ),
            child: Align(
              alignment: Alignment.bottomCenter,
              child: SizedBox(
                width: 360,
                child: StatefulBuilder(
                  builder: (context, setState) => PrismLiquidDock(
                    index: index,
                    items: const [
                      (icon: icon, activeIcon: activeIcon, label: '今日'),
                      (icon: icon, activeIcon: activeIcon, label: '课表'),
                      (icon: icon, activeIcon: activeIcon, label: '校园'),
                      (icon: icon, activeIcon: activeIcon, label: '设置'),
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

      // Unselected ink (#64615A) maintains >= 5:1 contrast on light glass dock.
      final muted = labelColor('课表');
      expect(muted, const Color(0xFF64615A));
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
      final surface = Color.alphaBlend(glass, const Color(0xFFF2F0EA));
      expect(
        (surface.computeLuminance() + .05) / (muted.computeLuminance() + .05),
        greaterThanOrEqualTo(5.0),
      );

      // Unselected layer uses muted icon ink #64615A; selected clipped
      // layer uses activeIcon in crisp #181816.
      final unselectedIcons = tester
          .widgetList<Icon>(find.byType(Icon))
          .where((w) => w.color == const Color(0xFF64615A));
      expect(unselectedIcons, hasLength(4));
      expect(unselectedIcons.map((w) => w.icon), everyElement(icon));
      final selectedIcons = tester
          .widgetList<Icon>(find.byType(Icon))
          .where((w) => w.color == const Color(0xFF181816));
      expect(selectedIcons, hasLength(4));
      expect(selectedIcons.map((w) => w.icon), everyElement(activeIcon));

      // Outer shadow is isolated outside the BackdropFilter sampling region.
      expect(find.byKey(const ValueKey('dock-outer-shadow')), findsOneWidget);

      // Resting state has no breakout crystal lens active and stays strictly
      // concentric (4px uniform inset, radius 28px, no harsh dark border).
      expect(breakout, findsNothing);
      final dockRectRest = tester.getRect(
        find.byWidgetPredicate((w) => w is SizedBox && w.height == 64.0),
      );
      final lensRectRest = tester.getRect(lens);
      expect(lensRectRest.left - dockRectRest.left, closeTo(4.0, 0.01));
      expect(lensRectRest.top - dockRectRest.top, closeTo(4.0, 0.01));
      expect(dockRectRest.bottom - lensRectRest.bottom, closeTo(4.0, 0.01));
      expect(lensRectRest.width, closeTo((dockRectRest.width - 8.0) / 4, 0.01));

      // Quick tap must not stretch horizontally (_held guard preserved), and
      // triggers a restrained outer dock breathing pulse (1.0 -> 1.018 -> 1.0).
      final dockTransformFinder = find
          .ancestor(
            of: find.byKey(const ValueKey('dock-outer-shadow')),
            matching: find.byType(Transform),
          )
          .first;
      double dockScale() =>
          tester.widget<Transform>(dockTransformFinder).transform.entry(0, 0);
      double dockDriftX() =>
          tester.widget<Transform>(dockTransformFinder).transform.entry(0, 3);

      expect(dockScale(), closeTo(1.0, 0.001));
      expect(dockDriftX(), closeTo(0.0, 0.001));
      await tester.tap(find.text('课表'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 52));
      expect(scale(0), 1);
      expect(scale(1), 1);
      expect(dockScale(), inExclusiveRange(1.005, 1.02));
      await tester.pumpAndSettle();
      expect(scale(0), 1);
      expect(scale(1), 1);
      expect(dockScale(), closeTo(1.0, 0.001));
      expect(dockDriftX(), closeTo(0.0, 0.001));
      for (final label in ['校园', '设置', '今日']) {
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
      }
      expect(changes, [1, 2, 3, 0]);

      // Hold & drag activates elongated iOS 26 full-pill breakout crystal lens
      // AND scales the entire outer dock to 1.04x with subtle elastic drift.
      final start = tester.getCenter(find.text('今日'));
      final end = tester.getCenter(find.text('校园'));
      final drag = await tester.startGesture(start);
      await tester.pumpAndSettle();
      expect(scale(0), closeTo(1.035, .001));
      expect(scale(1), closeTo(1.035, .001));
      expect(dockScale(), closeTo(1.04, 0.002));
      expect(dockDriftX().abs(), lessThanOrEqualTo(3.0));
      expect(breakout, findsOneWidget);

      // All tab labels must remain fully visible during hold & drag.
      final labelOpacities = tester.widgetList<AnimatedOpacity>(
        find.descendant(
          of: find.byType(PrismLiquidDock),
          matching: find.byType(AnimatedOpacity),
        ),
      );
      expect(labelOpacities, hasLength(4));
      expect(labelOpacities.map((w) => w.opacity), everyElement(1.0));
      expect(find.text('今日'), findsOneWidget);
      expect(find.text('课表'), findsOneWidget);
      expect(find.text('校园'), findsOneWidget);
      expect(find.text('设置'), findsOneWidget);

      // Elongated pill proportions: vertical breakout converges gently (~11%
      // on-screen / ~14.6% local vs the previous 6.38px) to hug the 1.04x dock,
      // while strictly keeping full-pill ratio 1.60 ~ 1.75.
      final rawDockBox = tester.getRect(dockTransformFinder);
      final currentDockScale = dockScale();
      final dockBox = Rect.fromCenter(
        center: Offset(
          rawDockBox.center.dx + dockDriftX(),
          rawDockBox.center.dy,
        ),
        width: rawDockBox.width * currentDockScale,
        height: rawDockBox.height * currentDockScale,
      );
      final breakoutRect = tester.getRect(breakout);
      final breakoutSize = breakoutRect.size;
      expect(breakoutSize.height - dockBox.height, inInclusiveRange(5.0, 6.1));
      expect(breakoutSize.width, greaterThan(breakoutSize.height));
      expect(
        breakoutSize.width / breakoutSize.height,
        inInclusiveRange(1.60, 1.75),
      );
      // Edge clamping keeps leftmost pill gracefully bounded near outer dock rim.
      expect(dockBox.left - breakoutRect.left, lessThanOrEqualTo(4.5));

      // Strict full-pill radii: radius == height / 2 for both resting (28px)
      // and breakout drag lens.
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
        const BorderRadius.all(Radius.circular(28)),
      );
      expect(restingDecoration.border, isNull);
      final breakoutClip = tester.widget<ClipRRect>(
        find.descendant(of: breakout, matching: find.byType(ClipRRect)),
      );
      expect(
        (breakoutClip.borderRadius as BorderRadius).topLeft.x,
        closeTo(breakoutSize.height / (2 * currentDockScale), 0.01),
      );

      // Fast horizontal drag triggers restrained volume-conserving jelly stretch.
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
      expect(dragScaleX, lessThanOrEqualTo(1.095));
      expect(dragScaleY, lessThan(1.035));
      expect(dragScaleY, greaterThanOrEqualTo(0.95));

      // While stretched during drag, labels stay visible and pill stays height/2.
      expect(
        tester
            .widgetList<AnimatedOpacity>(
              find.descendant(
                of: find.byType(PrismLiquidDock),
                matching: find.byType(AnimatedOpacity),
              ),
            )
            .map((w) => w.opacity),
        everyElement(1.0),
      );
      final stretchedSize = tester.getSize(breakout);
      final stretchedClip = tester.widget<ClipRRect>(
        find.descendant(of: breakout, matching: find.byType(ClipRRect)),
      );
      expect(
        (stretchedClip.borderRadius as BorderRadius).topLeft.x,
        closeTo(stretchedSize.height / 2, 0.01),
      );

      // Wait briefly for drag-idle spring rebound: X/Y oscillate anti-phase and settle.
      await tester.pump(const Duration(milliseconds: 150));
      expect(scale(0), inInclusiveRange(0.96, 1.095));
      expect(scale(1), inInclusiveRange(0.95, 1.065));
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
      expect(dockScale(), closeTo(1.0, 0.001));
      expect(dockDriftX(), closeTo(0.0, 0.001));
      expect(tester.binding.transientCallbackCount, 0);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'outer dock breathing works in reduced glass and skips under reduced motion',
    (tester) async {
      var index = 0;
      const icon = IconData(0x2600);
      const activeIcon = IconData(0x2605);
      Widget buildDock({
        required bool reducedGlass,
        required bool reducedMotion,
      }) => Directionality(
            textDirection: TextDirection.ltr,
            child: MediaQuery(
              data: MediaQueryData(
                padding: const EdgeInsets.only(bottom: 24),
                disableAnimations: reducedMotion,
              ),
              child: ReducedGlassScope(
                reduced: reducedGlass,
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: SizedBox(
                    width: 360,
                    child: StatefulBuilder(
                      builder: (context, setState) => PrismLiquidDock(
                        index: index,
                        items: const [
                          (icon: icon, activeIcon: activeIcon, label: '今日'),
                          (icon: icon, activeIcon: activeIcon, label: '课表'),
                          (icon: icon, activeIcon: activeIcon, label: '校园'),
                          (icon: icon, activeIcon: activeIcon, label: '设置'),
                        ],
                        onChanged: (value) => setState(() => index = value),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );

      final dockTransform = find
          .ancestor(
            of: find.byKey(const ValueKey('dock-outer-shadow')),
            matching: find.byType(Transform),
          )
          .first;
      double dockScale() =>
          tester.widget<Transform>(dockTransform).transform.entry(0, 0);
      double dockDriftX() =>
          tester.widget<Transform>(dockTransform).transform.entry(0, 3);

      // Reduced glass keeps full 1.04x hold scale and tap breathing pulse.
      await tester.pumpWidget(
        buildDock(reducedGlass: true, reducedMotion: false),
      );
      await tester.tap(find.text('课表'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 52));
      expect(dockScale(), inExclusiveRange(1.005, 1.02));
      // Interrupt tap pulse by switching into hold & drag.
      final hold = await tester.startGesture(tester.getCenter(find.text('课表')));
      await tester.pumpAndSettle();
      expect(dockScale(), closeTo(1.04, 0.002));
      await hold.moveTo(tester.getCenter(find.text('设置')));
      await tester.pump(const Duration(milliseconds: 80));
      expect(dockDriftX(), greaterThan(0.5));
      expect(dockDriftX(), lessThanOrEqualTo(3.0));
      await hold.up();
      await tester.pumpAndSettle();
      expect(dockScale(), closeTo(1.0, 0.001));
      expect(dockDriftX(), closeTo(0.0, 0.001));

      // Reduced motion disables all dock breathing scale and horizontal drift.
      await tester.pumpWidget(
        buildDock(reducedGlass: false, reducedMotion: true),
      );
      await tester.tap(find.text('校园'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 52));
      expect(dockScale(), 1.0);
      expect(dockDriftX(), 0.0);
      final holdDisabled = await tester.startGesture(
        tester.getCenter(find.text('校园')),
      );
      await tester.pump(const Duration(milliseconds: 80));
      expect(dockScale(), 1.0);
      expect(dockDriftX(), 0.0);
      await holdDisabled.up();
      await tester.pumpAndSettle();
      expect(tester.binding.transientCallbackCount, 0);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Prism dock stays locked at viewPadding.bottom across IME padding changes',
    (tester) async {
      const icon = IconData(0x2600);
      const activeIcon = IconData(0x2605);
      Widget buildAt({
        required double paddingBottom,
        required double viewInsetsBottom,
      }) => Directionality(
            textDirection: TextDirection.ltr,
            child: MediaQuery(
              data: MediaQueryData(
                size: const Size(360, 800),
                padding: EdgeInsets.only(bottom: paddingBottom),
                viewPadding: const EdgeInsets.only(bottom: 24),
                viewInsets: EdgeInsets.only(bottom: viewInsetsBottom),
              ),
              child: Align(
                alignment: Alignment.bottomCenter,
                child: SizedBox(
                  width: 360,
                  child: PrismLiquidDock(
                    index: 0,
                    items: const [
                      (icon: icon, activeIcon: activeIcon, label: '今日'),
                      (icon: icon, activeIcon: activeIcon, label: '课表'),
                      (icon: icon, activeIcon: activeIcon, label: '校园'),
                      (icon: icon, activeIcon: activeIcon, label: '设置'),
                    ],
                    onChanged: (_) {},
                  ),
                ),
              ),
            ),
          );

      await tester.pumpWidget(buildAt(paddingBottom: 24, viewInsetsBottom: 0));
      final initialRect = tester.getRect(find.byType(PrismLiquidDock));
      expect(initialRect.height, 64 + 12 + 24);

      for (final (pad, inset) in const [
        (12.0, 12.0),
        (0.0, 120.0),
        (0.0, 308.0),
        (24.0, 0.0),
      ]) {
        await tester.pumpWidget(
          buildAt(paddingBottom: pad, viewInsetsBottom: inset),
        );
        final rect = tester.getRect(find.byType(PrismLiquidDock));
        expect(rect.top, closeTo(initialRect.top, 0.01));
        expect(rect.bottom, closeTo(initialRect.bottom, 0.01));
        expect(rect.height, closeTo(initialRect.height, 0.01));
      }
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Prism dock shader rect tracks parallax route push and restores after pop',
    (tester) async {
      const icon = IconData(0x2600);
      const activeIcon = IconData(0x2605);
      Rect? lastResolvedRectPx;
      PrismLiquidDock.debugOnShaderRectResolved = (rect) {
        lastResolvedRectPx = rect;
      };
      addTearDown(() => PrismLiquidDock.debugOnShaderRectResolved = null);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.of(context).push<void>(
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            const Scaffold(body: Center(child: Text('detail'))),
                      ),
                    );
                  },
                  child: const Text('open'),
                ),
              ),
              bottomNavigationBar: PrismLiquidDock(
                index: 3,
                items: const [
                  (icon: icon, activeIcon: activeIcon, label: '今日'),
                  (icon: icon, activeIcon: activeIcon, label: '课表'),
                  (icon: icon, activeIcon: activeIcon, label: '校园'),
                  (icon: icon, activeIcon: activeIcon, label: '设置'),
                ],
                onChanged: (_) {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final restingRect = lastResolvedRectPx;
      expect(restingRect, isNotNull);

      // Push a secondary route: underlying route shifts left by parallax.
      await tester.tap(find.text('open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 170));
      expect(lastResolvedRectPx, isNotNull);
      expect(lastResolvedRectPx!.left, lessThan(restingRect!.left - 20.0));

      // Finish push, then pop back and settle.
      await tester.pumpAndSettle();
      expect(find.text('detail'), findsOneWidget);

      Navigator.of(tester.element(find.text('detail'))).pop();
      await tester.pumpAndSettle();

      // Shader rect must return cleanly to the resting dock bounds (no stuck offset).
      expect(lastResolvedRectPx, isNotNull);
      expect(lastResolvedRectPx!.left, closeTo(restingRect.left, 0.5));
      expect(lastResolvedRectPx!.top, closeTo(restingRect.top, 0.5));
      expect(lastResolvedRectPx!.width, closeTo(restingRect.width, 0.5));
      expect(lastResolvedRectPx!.height, closeTo(restingRect.height, 0.5));
      expect(tester.takeException(), isNull);
    },
  );
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:renai_campus/theme/app_theme.dart';
import 'package:renai_campus/theme/warm_page_transitions.dart';

void main() {
  test('all platforms use warm slide transitions in both themes', () {
    for (final theme in [AppTheme.light(), AppTheme.dark()]) {
      for (final platform in TargetPlatform.values) {
        expect(
          theme.pageTransitionsTheme.builders[platform],
          isA<WarmSlidePageTransitionsBuilder>(),
        );
      }
    }
  });

  Future<MaterialPageRoute<void>> pushRoute(
    WidgetTester t, {
    bool disabled = false,
    bool dark = false,
    bool fullscreenDialog = false,
    Widget? firstPage,
  }) async {
    await t.pumpWidget(
      MaterialApp(
        theme: dark
            ? AppTheme.dark(null, disabled)
            : AppTheme.light(null, disabled),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: disabled),
          child: child!,
        ),
        home: firstPage ?? const Scaffold(body: Center(child: Text('first'))),
      ),
    );
    final route = MaterialPageRoute<void>(
      fullscreenDialog: fullscreenDialog,
      builder: (_) => const Scaffold(body: Center(child: Text('second'))),
    );
    Navigator.of(t.element(find.text('first'))).push(route);
    await t.pump();
    await t.pump();
    return route;
  }

  List<SlideTransition> slideTransitionsFor(WidgetTester t, Finder target) {
    final finder = find.ancestor(
      of: target,
      matching: find.byType(SlideTransition),
    );
    return t.widgetList<SlideTransition>(finder).toList();
  }

  CustomPaint customPaintFor(WidgetTester t, Finder target) {
    final transitionFinder = find.ancestor(
      of: target,
      matching: find.byType(WarmSlideTransition),
    );
    final paintFinder = find.descendant(
      of: transitionFinder,
      matching: find.byType(CustomPaint),
    );
    return t.widget<CustomPaint>(paintFinder.first);
  }

  testWidgets(
    'push and pop slide horizontally with underlying parallax, shadow, and scrim',
    (t) async {
      final route = await pushRoute(t);
      final first = find.text('first');
      final second = find.text('second');

      expect(route.transitionDuration, const Duration(milliseconds: 340));
      expect(
        route.reverseTransitionDuration,
        const Duration(milliseconds: 270),
      );

      // No translucent fade or scale ghosting on the incoming route.
      expect(
        find.ancestor(of: second, matching: find.byType(FadeTransition)),
        findsNothing,
      );
      expect(
        find.ancestor(of: second, matching: find.byType(ScaleTransition)),
        findsNothing,
      );

      // At t = 0: incoming route starts at trailing edge, underlying at rest.
      final secondSlidesStart = slideTransitionsFor(t, second);
      final firstSlidesStart = slideTransitionsFor(t, first);
      expect(secondSlidesStart.first.position.value, const Offset(1.0, 0.0));
      expect(firstSlidesStart.last.position.value, Offset.zero);
      expect(customPaintFor(t, second).painter, isNull);
      expect(customPaintFor(t, first).foregroundPainter, isNull);

      // Mid-push: follows enterCurve with parallax shift, edge shadow, and scrim.
      await t.pump(route.transitionDuration ~/ 2);
      final midPush = WarmSlidePageTransitionsBuilder.enterCurve.transform(0.5);
      final secondMidOffset = slideTransitionsFor(
        t,
        second,
      ).first.position.value;
      final firstMidOffset = slideTransitionsFor(t, first).last.position.value;

      expect(secondMidOffset.dx, closeTo(1.0 - midPush, 0.001));
      expect(secondMidOffset.dy, 0.0);
      expect(
        firstMidOffset.dx,
        closeTo(
          WarmSlidePageTransitionsBuilder.parallaxOffsetFraction * midPush,
          0.001,
        ),
      );
      expect(firstMidOffset.dy, 0.0);
      expect(customPaintFor(t, second).painter, isNotNull);
      expect(customPaintFor(t, first).foregroundPainter, isNotNull);

      // Settled: incoming at origin with no edge shadow; first off-stage.
      await t.pumpAndSettle();
      expect(slideTransitionsFor(t, second).first.position.value, Offset.zero);
      expect(customPaintFor(t, second).painter, isNull);

      // Mid-pop: reverses in exitDuration using exitCurve.
      Navigator.of(t.element(second)).pop();
      await t.pump();
      await t.pump(route.reverseTransitionDuration ~/ 2);
      final midPop = WarmSlidePageTransitionsBuilder.exitCurve.transform(0.5);
      final secondPopOffset = slideTransitionsFor(
        t,
        second,
      ).first.position.value;
      final firstPopOffset = slideTransitionsFor(t, first).last.position.value;

      expect(secondPopOffset.dx, closeTo(1.0 - midPop, 0.001));
      expect(
        firstPopOffset.dx,
        closeTo(
          WarmSlidePageTransitionsBuilder.parallaxOffsetFraction * midPop,
          0.001,
        ),
      );
      expect(customPaintFor(t, second).painter, isNotNull);
      expect(customPaintFor(t, first).foregroundPainter, isNotNull);

      // After pop settles: second is gone, first is back at origin with no scrim.
      await t.pumpAndSettle();
      expect(second, findsNothing);
      expect(first.hitTestable(), findsOneWidget);
      expect(slideTransitionsFor(t, first).last.position.value, Offset.zero);
      expect(customPaintFor(t, first).foregroundPainter, isNull);
    },
  );

  testWidgets('dark theme paints edge shadow and scrim during push', (t) async {
    final route = await pushRoute(t, dark: true);
    await t.pump(route.transitionDuration ~/ 2);

    expect(customPaintFor(t, find.text('second')).painter, isNotNull);
    expect(customPaintFor(t, find.text('first')).foregroundPainter, isNotNull);

    await t.pumpAndSettle();
    expect(customPaintFor(t, find.text('second')).painter, isNull);
  });

  testWidgets('fullscreenDialog rises vertically without horizontal edge shadow',
      (t) async {
    final route = await pushRoute(t, fullscreenDialog: true);
    final second = find.text('second');

    expect(
      slideTransitionsFor(t, second).first.position.value,
      const Offset(0.0, 1.0),
    );

    await t.pump(route.transitionDuration ~/ 2);
    final midPush = WarmSlidePageTransitionsBuilder.enterCurve.transform(0.5);
    final offset = slideTransitionsFor(t, second).first.position.value;
    expect(offset.dx, 0.0);
    expect(offset.dy, closeTo(1.0 - midPush, 0.001));
    expect(customPaintFor(t, second).painter, isNull);

    await t.pumpAndSettle();
    expect(slideTransitionsFor(t, second).first.position.value, Offset.zero);
  });

  testWidgets('preserves underlying route state across push and pop', (
    t,
  ) async {
    var initCount = 0;
    await pushRoute(
      t,
      firstPage: _StatefulCounterPage(onInit: () => initCount++),
    );
    expect(initCount, 1);

    await t.pumpAndSettle();
    Navigator.of(t.element(find.text('second'))).pop();
    await t.pumpAndSettle();

    expect(initCount, 1);
    expect(find.text('first'), findsOneWidget);
  });

  testWidgets('linearTransition tracks animation linearly for interactive pop',
      (t) async {
    final controller = AnimationController(
      vsync: const TestVSync(),
      duration: const Duration(milliseconds: 200),
      value: 0.5,
    );
    addTearDown(controller.dispose);

    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: WarmSlideTransition(
          animation: controller,
          secondaryAnimation: kAlwaysDismissedAnimation,
          linearTransition: true,
          child: const Text('dragged'),
        ),
      ),
    );

    final slides = slideTransitionsFor(t, find.text('dragged'));
    expect(slides.first.position.value.dx, closeTo(0.5, 0.001));
  });

  testWidgets('reduced motion bypasses slide transition and uses zero duration',
      (t) async {
    final route = await pushRoute(t, disabled: true);
    expect(route.transitionDuration, Duration.zero);
    expect(route.reverseTransitionDuration, Duration.zero);
    expect(find.byType(WarmSlideTransition), findsNothing);
    expect(find.text('second').hitTestable(), findsOneWidget);
    expect(route.animation!.isCompleted, isTrue);

    Navigator.of(t.element(find.text('second'))).pop();
    await t.pump();
    expect(find.byType(WarmSlideTransition), findsNothing);
    await t.pump();
    expect(find.text('second'), findsNothing);
    expect(find.text('first').hitTestable(), findsOneWidget);
  });
}

class _StatefulCounterPage extends StatefulWidget {
  const _StatefulCounterPage({required this.onInit});

  final VoidCallback onInit;

  @override
  State<_StatefulCounterPage> createState() => _StatefulCounterPageState();
}

class _StatefulCounterPageState extends State<_StatefulCounterPage> {
  @override
  void initState() {
    super.initState();
    widget.onInit();
  }

  @override
  Widget build(BuildContext context) =>
      const Scaffold(body: Center(child: Text('first')));
}

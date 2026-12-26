import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:renai_campus/theme/app_theme.dart';
import 'package:renai_campus/theme/warm_fade_page_transitions.dart';

void main() {
  test('all platforms use warm transitions in both themes', () {
    for (final theme in [AppTheme.light(), AppTheme.dark()]) {
      for (final platform in TargetPlatform.values) {
        expect(
          theme.pageTransitionsTheme.builders[platform],
          isA<WarmFadePageTransitionsBuilder>(),
        );
      }
    }
  });

  Future<MaterialPageRoute<void>> push(
    WidgetTester t, {
    bool disabled = false,
  }) async {
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(null, disabled),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: disabled),
          child: child!,
        ),
        home: const Center(child: Text('first')),
      ),
    );
    final route = MaterialPageRoute<void>(
      builder: (_) => const Center(child: Text('second')),
    );
    Navigator.of(t.element(find.text('first'))).push(route);
    await t.pump();
    await t.pump();
    return route;
  }

  testWidgets('push and pop follow warm-paper fade with 10px lift', (t) async {
    final route = await push(t);
    final second = find.text('second');
    Finder wrapping(Type type) =>
        find.ancestor(of: second, matching: find.byType(type));
    double translateY() => t
        .widgetList<Transform>(wrapping(Transform))
        .first
        .transform
        .getTranslation()
        .y;
    void check(double value) {
      final fade = t.widget<FadeTransition>(wrapping(FadeTransition));
      expect(wrapping(ScaleTransition), findsNothing);
      expect(wrapping(SlideTransition), findsNothing);
      expect(fade.opacity.value, closeTo(value, 0.001));
      expect(translateY(), closeTo(10.0 * (1.0 - value), 0.01));
    }

    expect(route.transitionDuration, const Duration(milliseconds: 220));
    expect(route.reverseTransitionDuration, const Duration(milliseconds: 170));
    check(0);
    await t.pump(route.transitionDuration ~/ 2);
    check(const Cubic(0.22, 1.0, 0.36, 1.0).transform(0.5));
    await t.pumpAndSettle();
    check(1);
    Navigator.of(t.element(second)).pop();
    await t.pump();
    await t.pump(route.reverseTransitionDuration ~/ 2);
    check(Curves.easeInCubic.transform(0.5));
    await t.pumpAndSettle();
    expect(second, findsNothing);
    expect(find.text('first').hitTestable(), findsOneWidget);
  });

  testWidgets('reduced motion bypasses both route effects', (t) async {
    final route = await push(t, disabled: true);
    expect(find.byType(WarmFadeTransition), findsNothing);
    expect(find.text('second').hitTestable(), findsOneWidget);
    expect(route.animation!.isCompleted, isTrue);
    Navigator.of(t.element(find.text('second'))).pop();
    await t.pump();
    expect(find.byType(WarmFadeTransition), findsNothing);
    await t.pump();
    expect(find.text('second'), findsNothing);
    expect(find.text('first').hitTestable(), findsOneWidget);
  });
}

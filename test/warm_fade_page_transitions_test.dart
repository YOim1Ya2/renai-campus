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

  testWidgets('push and pop follow route timing, easing and scale', (t) async {
    final route = await push(t);
    final second = find.text('second');
    Finder wrapping(Type type) =>
        find.ancestor(of: second, matching: find.byType(type));
    void check(double value) {
      final fade = t.widget<FadeTransition>(wrapping(FadeTransition));
      final scale = t.widget<ScaleTransition>(wrapping(ScaleTransition));
      expect(fade.opacity.value, closeTo(value, 0.001));
      expect(scale.scale.value, closeTo(0.985 + 0.015 * value, 0.0001));
    }

    check(0);
    await t.pump(route.transitionDuration ~/ 2);
    check(Curves.easeOutCubic.transform(0.5));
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
